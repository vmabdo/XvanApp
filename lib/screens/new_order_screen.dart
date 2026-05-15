import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:van_sales_app/models/res_partner.dart';
import 'package:van_sales_app/models/sale_order.dart';
import 'package:van_sales_app/models/product_template.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';
import 'package:geolocator/geolocator.dart';

class NewOrderScreen extends StatefulWidget {
  final int?    partnerId;
  final String? customerName;

  const NewOrderScreen({
    super.key,
    this.partnerId,
    this.customerName,
  });

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  // ── Vanguard Field palette ─────────────────────────────────────────────
  static const Color _teal  = Color(0xFF00796B);
  static const Color _amber = Color(0xFFFFAB40);
  static const Color _bg    = Color(0xFFF4F4F9);

  // ── Controllers ────────────────────────────────────────────────────────
  final TextEditingController _searchController = TextEditingController();

  // ── Data ───────────────────────────────────────────────────────────────
  List<ResPartner>     _customers        = [];
  ResPartner?          _selectedCustomer;
  List<ProductTemplate> _allProducts     = [];
  List<ProductTemplate> _filteredProducts = [];
  Map<int, double>     _stockQtyMap      = {}; // productId → qty on hand

  // ── Cart state ─────────────────────────────────────────────────────────
  final Map<int, int> _cart = {}; // productId → qty selected

  // ── Order options ──────────────────────────────────────────────────────
  String _saleType    = 'cash';
  String _invoiceType = 'normal';

  // ── UI flags ───────────────────────────────────────────────────────────
  bool _isLoading  = true;
  bool _isSaving   = false;
  bool _showConfig = false; // toggle customer / order-type config panel

  final NumberFormat _currency = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

  // ── Computed ───────────────────────────────────────────────────────────
  double get _totalPrice {
    double total = 0;
    for (final p in _allProducts) {
      if (p.id != null) total += (p.listPrice ?? 0.0) * (_cart[p.id] ?? 0);
    }
    return total;
  }

  int get _totalItems {
    int count = 0;
    for (final q in _cart.values) { count += q; }
    return count;
  }

  bool get _cartIsEmpty => _totalItems == 0;

  @override
  void initState() {
    super.initState();
    _fetchData();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Search filter ──────────────────────────────────────────────────────
  void _onSearchChanged() {
    final q = _searchController.text.toLowerCase().trim();
    setState(() {
      _filteredProducts = q.isEmpty
          ? List.from(_allProducts)
          : _allProducts.where((p) {
              final name = (p.name ?? '').toLowerCase();
              final sku  = (p.defaultCode ?? '').toLowerCase();
              return name.contains(q) || sku.contains(q);
            }).toList();
    });
  }

  // ── Data load ──────────────────────────────────────────────────────────
  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper().database;

      // Customers
      final customerMaps = await db.query('res_partner');
      final customers    = customerMaps.map((m) => ResPartner.fromMap(m)).toList();

      // Products — prefer product_product, fallback to product_template
      List<Map<String, dynamic>> productMaps = [];
      try {
        productMaps = await db.query('product_product');
      } catch (_) {}
      if (productMaps.isEmpty) {
        try {
          productMaps = await db.query('product_template');
        } catch (_) {}
      }
      final products = productMaps.map((m) => ProductTemplate.fromMap(m)).toList();

      // Stock quantities from stock_quant — SUM per product_id
      final stockRows = await db.rawQuery(
        'SELECT product_id, SUM(quantity) as total FROM stock_quant GROUP BY product_id',
      );
      final Map<int, double> stockMap = {};
      for (final row in stockRows) {
        final pid = row['product_id'] as int?;
        final qty = (row['total'] as num?)?.toDouble() ?? 0.0;
        if (pid != null) stockMap[pid] = qty;
      }

      ResPartner? preselected;
      if (widget.partnerId != null) {
        try {
          preselected = customers.firstWhere(
            (c) => c.odooId == widget.partnerId || c.id == widget.partnerId,
          );
        } catch (_) {}
      }

      setState(() {
        _customers         = customers;
        _selectedCustomer  = preselected;
        _allProducts       = products;
        _filteredProducts  = List.from(products);
        _stockQtyMap       = stockMap;
        _isLoading         = false;
        // Auto-open config if no customer pre-selected
        _showConfig        = widget.partnerId == null;
      });
    } catch (e) {
      debugPrint('NewOrderScreen fetchData error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Save order (logic fully preserved from original) ───────────────────
  Future<void> _saveOrder() async {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer first.', isError: true);
      setState(() => _showConfig = true);
      return;
    }

    final double amount = _totalPrice;
    if (amount <= 0.0) {
      _showSnack('Cart is empty. Add items before saving.', isError: true);
      return;
    }

    // New customer + credit guard
    if ((_selectedCustomer!.odooId == null || _selectedCustomer!.offlineCreated) &&
        _saleType == 'credit') {
      _showSnack('New customers must pay in Cash only!', isError: true);
      return;
    }

    // Credit limit guard
    if (_saleType == 'credit') {
      final double limit = _selectedCustomer!.creditLimit ?? 0.0;
      if (amount > limit) {
        if (mounted) {
          showDialog(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Credit Limit Exceeded'),
              content: Text(
                'Order amount (${_currency.format(amount)}) exceeds credit limit '
                '(${_currency.format(limit)}). Collect payment first.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }
    }

    setState(() => _isSaving = true);

    // GPS
    double lat = 0.0, lng = 0.0;
    bool hasLocation = false;
    try {
      bool svcEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (svcEnabled &&
          (perm == LocationPermission.whileInUse ||
              perm == LocationPermission.always)) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
        );
        lat = pos.latitude;
        lng = pos.longitude;
        hasLocation = true;
      }
    } catch (e) {
      debugPrint('GPS error: $e');
    }

    // Persist to DB
    final db   = await DatabaseHelper().database;
    final uuid = DateTime.now().millisecondsSinceEpoch.toString();

    final newOrder = SaleOrder(
      mobileUuid:     uuid,
      partnerId:      _selectedCustomer!.id,
      amountTotal:    amount,
      saleType:       _saleType,
      invoiceType:    _invoiceType,
      state:          'draft',
      syncStatus:     'pending',
      offlineCreated: true,
      dateOrder:      DateTime.now(),
      latitude:       lat,
      longitude:      lng,
    );

    await db.transaction((txn) async {
      await txn.insert('sale_order', newOrder.toMap());
      for (final entry in _cart.entries) {
        if (entry.value > 0) {
          final product = _allProducts.firstWhere((p) => p.id == entry.key);
          await txn.insert('sale_order_line', {
            'order_mobile_uuid': uuid,
            'product_id':        entry.key,
            'quantity':          entry.value,
            'price_unit':        product.listPrice,
            'price_subtotal':    entry.value * (product.listPrice ?? 0.0),
            'sync_status':       'pending',
          });
          // Deduct local stock
          final currentQty = _stockQtyMap[entry.key] ?? 0.0;
          _stockQtyMap[entry.key] = (currentQty - entry.value).clamp(0, double.infinity);
          await txn.rawUpdate(
            'UPDATE stock_quant SET quantity = quantity - ? WHERE product_id = ?',
            [entry.value, entry.key],
          );
        }
      }
    });

    // Print
    try {
      final connected = await PrinterService().isConnected();
      if (connected == true) {
        final cartData = _cart.entries.where((e) => e.value > 0).map((e) {
          final p = _allProducts.firstWhere((x) => x.id == e.key);
          return {
            'name':     p.name ?? p.defaultCode ?? 'Unknown',
            'qty':      e.value,
            'price':    p.listPrice ?? 0.0,
            'subtotal': e.value * (p.listPrice ?? 0.0),
          };
        }).toList();
        await PrinterService().printInvoice(
          _selectedCustomer!.name ?? 'Unknown Customer',
          _saleType,
          _invoiceType,
          amount,
          cartData,
        );
      } else {
        _showSnack('Order saved. Printer not connected.', isError: false, isWarning: true);
      }
    } catch (e) {
      _showSnack('Printing failed: $e', isError: true);
    }

    if (!mounted) return;

    _showSnack(
      hasLocation
          ? 'Order saved successfully!'
          : 'Order saved — GPS unavailable. Enable location for full tracking.',
      isError: false,
      isWarning: !hasLocation,
    );

    setState(() {
      _isSaving = false;
      _cart.clear();
    });

    Navigator.pop(context);
  }

  void _showSnack(String msg, {bool isError = false, bool isWarning = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w500)),
      backgroundColor: isError
          ? const Color(0xFFB71C1C)
          : isWarning
              ? const Color(0xFFE65100)
              : _teal,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ── Build ──────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : Column(
              children: [
                // Config panel (customer / sale-type pickers)
                if (_showConfig) _buildConfigPanel(),

                // Search bar
                _buildSearchBar(),

                // Product list
                Expanded(child: _buildProductList()),

                // Cart summary strip
                _buildCartSummary(),
              ],
            ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF111827), size: 20),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'New Order',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
            ),
          ),
          if (_selectedCustomer != null)
            Text(
              _selectedCustomer!.name ?? '',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
        ],
      ),
      titleSpacing: 0,
      actions: [
        // Toggle config panel
        IconButton(
          tooltip: 'Order settings',
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(
              _showConfig ? Icons.expand_less : Icons.tune_rounded,
              key: ValueKey(_showConfig),
              color: _showConfig ? _teal : const Color(0xFF374151),
            ),
          ),
          onPressed: () => setState(() => _showConfig = !_showConfig),
        ),
      ],
    );
  }

  // ── Config Panel (customer picker + order options) ─────────────────────
  Widget _buildConfigPanel() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          // Customer Banner if pre-selected
          if (widget.customerName != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              margin: const EdgeInsets.only(bottom: 12, top: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F2F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_rounded, color: _teal, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Customer: ${widget.customerName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _teal,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (_selectedCustomer?.offlineCreated == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'NEW',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFE65100),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // Customer dropdown (only when not pre-selected)
          if (widget.customerName == null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<ResPartner>(
              decoration: _dropdownDecoration('Customer', Icons.person_outline_rounded),
              initialValue: _selectedCustomer,
              hint: const Text('Select customer'),
              items: _customers.map((c) {
                return DropdownMenuItem(
                  value: c,
                  child: Text(c.name ?? 'Unknown'),
                );
              }).toList(),
              onChanged: (v) => setState(() => _selectedCustomer = v),
            ),
            if (_selectedCustomer != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  'Credit Limit: ${_currency.format(_selectedCustomer!.creditLimit ?? 0)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),
            const SizedBox(height: 12),
          ],

          // Sale Type + Invoice Type
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  decoration: _dropdownDecoration('Sale Type', Icons.payments_outlined),
                  initialValue: _saleType,
                  items: const [
                    DropdownMenuItem(value: 'cash',   child: Text('Cash')),
                    DropdownMenuItem(value: 'credit', child: Text('Credit')),
                  ],
                  onChanged: (v) => setState(() => _saleType = v!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  decoration: _dropdownDecoration('Invoice', Icons.receipt_outlined),
                  initialValue: _invoiceType,
                  items: const [
                    DropdownMenuItem(value: 'normal', child: Text('Normal')),
                    DropdownMenuItem(value: 'tax',    child: Text('Tax Invoice')),
                  ],
                  onChanged: (v) => setState(() => _invoiceType = v!),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _dropdownDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 18, color: Colors.grey.shade400),
      filled: true,
      fillColor: const Color(0xFFF3F4F6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _teal, width: 1.5)),
    );
  }

  // ── Search Bar ─────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 14, color: Color(0xFF111827)),
              decoration: InputDecoration(
                hintText: 'Search catalog by product name',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                prefixIcon: Icon(Icons.search_rounded, color: Colors.grey.shade400, size: 20),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _teal, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Filter icon button
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(Icons.tune_rounded, color: Colors.grey.shade500, size: 20),
          ),
        ],
      ),
    );
  }

  // ── Product List ───────────────────────────────────────────────────────
  Widget _buildProductList() {
    if (_filteredProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              _allProducts.isEmpty
                  ? 'No products found.\nSync master data first.'
                  : 'No products match your search.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade500,
                height: 1.6,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: _filteredProducts.length,
      itemBuilder: (context, index) =>
          _buildProductCard(_filteredProducts[index]),
    );
  }

  Widget _buildProductCard(ProductTemplate product) {
    final int   pid      = product.id ?? 0;
    final int   qty      = _cart[pid] ?? 0;
    final double stockQty = _stockQtyMap[pid] ?? 0.0;
    final int   stock    = stockQty.floor();
    final bool  inCart   = qty > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: inCart
            ? Border.all(color: _teal.withValues(alpha: 0.35), width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: inCart ? 0.07 : 0.04),
            blurRadius: inCart ? 14 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Product image placeholder ────────────────────────────
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 36,
                  color: Colors.grey.shade300,
                ),
              ),
            ),
            const SizedBox(width: 14),

            // ── Product details ──────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name + stock badge row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          product.name ?? product.defaultCode ?? 'Unknown Product',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111827),
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildStockBadge(stock),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // SKU
                  if (product.defaultCode != null)
                    Text(
                      'SKU: ${product.defaultCode}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  const SizedBox(height: 12),

                  // Price + stepper row
                  Row(
                    children: [
                      Text(
                        _currency.format(product.listPrice ?? 0.0),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _teal,
                        ),
                      ),
                      const Spacer(),
                      _buildStepper(pid, qty, stock),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Stock Badge ────────────────────────────────────────────────────────
  Widget _buildStockBadge(int stock) {
    if (stock <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEBEE),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Text(
          'OUT OF STOCK',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: Color(0xFFB71C1C),
            letterSpacing: 0.3,
          ),
        ),
      );
    }

    final bool isLow     = stock <= 20;
    final Color dotColor = isLow ? _amber : const Color(0xFF388E3C);
    final Color bgColor  = isLow ? const Color(0xFFFFF8E1) : const Color(0xFFE8F5E9);
    final Color txtColor = isLow ? const Color(0xFFE65100) : const Color(0xFF2E7D32);
    final String label   = isLow ? ' LOW STOCK' : ' IN STOCK';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          Text(
            '$stock$label',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: txtColor,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  // ── Qty Stepper ────────────────────────────────────────────────────────
  Widget _buildStepper(int pid, int qty, int stock) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Minus
          _StepperButton(
            icon: Icons.remove,
            color: qty > 0 ? const Color(0xFF374151) : Colors.grey.shade300,
            onTap: qty > 0
                ? () => setState(() => _cart[pid] = qty - 1)
                : null,
          ),
          // Counter
          SizedBox(
            width: 34,
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: qty > 0 ? const Color(0xFF111827) : Colors.grey.shade400,
              ),
            ),
          ),
          // Plus
          _StepperButton(
            icon: Icons.add,
            color: stock > qty ? const Color(0xFF374151) : Colors.grey.shade300,
            onTap: stock > qty
                ? () => setState(() => _cart[pid] = qty + 1)
                : null,
          ),
        ],
      ),
    );
  }

  // ── Cart Summary ───────────────────────────────────────────────────────
  Widget _buildCartSummary() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
          child: Row(
            children: [
              // Order info
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CURRENT ORDER',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade400,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _currency.format(_totalPrice),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111827),
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 1),
                        child: Text(
                          '/ $_totalItems item${_totalItems == 1 ? '' : 's'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(width: 16),

              // Review button
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: (_cartIsEmpty || _isSaving) ? null : _saveOrder,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      disabledBackgroundColor: Colors.grey.shade200,
                      foregroundColor: Colors.white,
                      disabledForegroundColor: Colors.grey.shade400,
                      elevation: _cartIsEmpty ? 0 : 3,
                      shadowColor: _teal.withValues(alpha: 0.35),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Review Order',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Stepper Button ──────────────────────────────────────────────────────────
class _StepperButton extends StatelessWidget {
  final IconData icon;
  final Color    color;
  final VoidCallback? onTap;

  const _StepperButton({
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}
