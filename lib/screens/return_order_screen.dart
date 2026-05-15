import 'package:flutter/material.dart';
import 'package:van_sales_app/models/res_partner.dart';
import 'package:van_sales_app/models/product_template.dart';
import 'package:van_sales_app/models/sale_order.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';

// ---------------------------------------------------------------------------
// Vanguard Field colour tokens (mirrors AppTheme)
// ---------------------------------------------------------------------------
const _kTeal = Color(0xFF00796B);
const _kBg = Color(0xFFF4F4F9);
const _kFieldFill = Color(0xFFEEEEEE);
const _kLabelStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w700,
  letterSpacing: 1.2,
  color: _kTeal,
);
const _kValueStyle = TextStyle(fontSize: 15, color: Color(0xFF212121));
const _kHintStyle = TextStyle(fontSize: 15, color: Color(0xFF9E9E9E));

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------
class ReturnOrderScreen extends StatefulWidget {
  const ReturnOrderScreen({super.key});

  @override
  State<ReturnOrderScreen> createState() => _ReturnOrderScreenState();
}

class _ReturnOrderScreenState extends State<ReturnOrderScreen> {
  // ── data ──────────────────────────────────────────────────────────────────
  List<ResPartner> _customers = [];
  List<ProductTemplate> _products = [];

  // Use primitive IDs as dropdown values to avoid object-equality bugs
  int? _selectedCustomerId;
  int? _selectedProductId;

  final _qtyController = TextEditingController(text: '0');
  final _notesController = TextEditingController();

  String _selectedReason = 'Damaged';
  final List<String> _reasons = ['Damaged', 'Expired', 'Wrong Item', 'Other'];

  bool _isLoading = true;
  bool _isProcessing = false;

  // ── lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ── data fetching ─────────────────────────────────────────────────────────
  Future<void> _fetchData() async {
    final db = await DatabaseHelper().database;

    // Customers
    final customerMaps = await db.query('res_partner');

    // Products – prefer product_product, fall back to product_template
    List<Map<String, dynamic>> productMaps = [];
    try {
      productMaps = await db.query('product_product');
    } catch (_) {}
    if (productMaps.isEmpty) {
      try {
        productMaps = await db.query('product_template');
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _customers = customerMaps.map((m) => ResPartner.fromMap(m)).toList();
        _products = productMaps.map((m) => ProductTemplate.fromMap(m)).toList();
        _isLoading = false;
      });
    }
  }

  // ── helpers ───────────────────────────────────────────────────────────────
  ResPartner? get _selectedCustomer =>
      _customers.cast<ResPartner?>().firstWhere(
        (c) => c?.id == _selectedCustomerId,
        orElse: () => null,
      );

  ProductTemplate? get _selectedProduct =>
      _products.cast<ProductTemplate?>().firstWhere(
        (p) => p?.id == _selectedProductId,
        orElse: () => null,
      );

  // ── process return ────────────────────────────────────────────────────────
  Future<void> _processReturn() async {
    // Validation
    if (_selectedCustomerId == null) {
      _showSnack('Please select a customer.', isError: true);
      return;
    }
    if (_selectedProductId == null) {
      _showSnack('Please select a product.', isError: true);
      return;
    }
    final int qty = int.tryParse(_qtyController.text.trim()) ?? 0;
    if (qty <= 0) {
      _showSnack('Return quantity must be greater than 0.', isError: true);
      return;
    }

    setState(() => _isProcessing = true);

    final db = await DatabaseHelper().database;
    final uuid = DateTime.now().millisecondsSinceEpoch.toString();
    final double priceUnit = _selectedProduct?.listPrice ?? 0.0;
    final double totalAmount = qty * priceUnit;
    final double dbAmount = -totalAmount; // negative = return

    final returnOrder = SaleOrder(
      mobileUuid: uuid,
      partnerId: _selectedCustomerId,
      amountTotal: dbAmount,
      saleType: 'cash',
      invoiceType: 'return',
      state: 'draft',
      syncStatus: 'pending',
      offlineCreated: true,
      dateOrder: DateTime.now(),
      returnReason: _selectedReason,
    );

    try {
      await db.transaction((txn) async {
        // 1. Insert return order header
        await txn.insert('sale_order', returnOrder.toMap());

        // 2. Insert return order line (negative qty)
        await txn.insert('sale_order_line', {
          'order_mobile_uuid': uuid,
          'product_id': _selectedProductId,
          'quantity': -qty,
          'price_unit': priceUnit,
          'price_subtotal': dbAmount,
          'sync_status': 'pending',
        });

        // 3. INCREMENT stock in product_product by returned qty
        final stockRows = await txn.query(
          'product_product',
          where: 'id = ?',
          whereArgs: [_selectedProductId],
        );
        if (stockRows.isNotEmpty) {
          final double currentQty =
              (stockRows.first['qty_available'] as num?)?.toDouble() ?? 0.0;
          await txn.update(
            'product_product',
            {
              'qty_available': currentQty + qty,
              'sync_status': 'pending',
            },
            where: 'id = ?',
            whereArgs: [_selectedProductId],
          );
        }
      });

      // 4. Optional thermal print (best-effort)
      try {
        final bool? connected = await PrinterService().isConnected();
        if (connected == true) {
          await PrinterService().printReturnReceipt(
            _selectedCustomer?.name ?? 'Unknown Customer',
            _selectedReason,
            [
              {
                'name': _selectedProduct?.name ??
                    _selectedProduct?.defaultCode ??
                    'Unknown',
                'qty': qty,
                'price': priceUnit,
                'subtotal': totalAmount,
              }
            ],
            totalAmount,
          );
        }
      } catch (_) {
        // Printer failure should not block the return
      }

      if (mounted) {
        _showSnack('Return processed successfully. Stock updated.');
        // Reset form
        _qtyController.text = '0';
        _notesController.clear();
        setState(() {
          _selectedCustomerId = null;
          _selectedProductId = null;
          _selectedReason = 'Damaged';
          _isProcessing = false;
        });
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showSnack('Failed to process return: $e', isError: true);
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : _kTeal,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── shared field decorator ────────────────────────────────────────────────
  /// Gray-filled, borderless container with an uppercased label on top.
  Widget _fieldContainer({required String label, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: _kFieldFill,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: _kLabelStyle),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }

  // ── card header ───────────────────────────────────────────────────────────
  Widget _cardHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, color: _kTeal, size: 22),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Color(0xFF212121),
          ),
        ),
      ],
    );
  }

  // ── card wrapper ──────────────────────────────────────────────────────────
  Widget _card({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }

  // ── build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _kTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Return Item',
          style: TextStyle(
            color: _kTeal,
            fontWeight: FontWeight.w600,
            fontSize: 17,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kTeal))
          : Column(
              children: [
                // ── scrollable form ──
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Page title
                        const Text(
                          'Process Return',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1A1A2E),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Record returned merchandise from the field.',
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF757575),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // ── Card 1: Customer Selection ──
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _cardHeader(
                                  Icons.people_alt, 'Customer Selection'),
                              const SizedBox(height: 16),
                              _fieldContainer(
                                label: 'Select Customer',
                                child: DropdownButton<int>(
                                  value: _selectedCustomerId,
                                  hint: const Text(
                                    'Choose a customer...',
                                    style: _kHintStyle,
                                  ),
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  style: _kValueStyle,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Color(0xFF757575)),
                                  items: _customers
                                      .where((c) => c.id != null)
                                      .map(
                                        (c) => DropdownMenuItem<int>(
                                          value: c.id,
                                          child: Text(
                                            c.name ?? 'Unknown',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) =>
                                      setState(() => _selectedCustomerId = val),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // ── Card 2: Product Details ──
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _cardHeader(
                                  Icons.inventory_2, 'Product Details'),
                              const SizedBox(height: 16),

                              // Product dropdown
                              _fieldContainer(
                                label: 'Select Product',
                                child: DropdownButton<int>(
                                  value: _selectedProductId,
                                  hint: const Text(
                                    'Choose a product to return...',
                                    style: _kHintStyle,
                                  ),
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  style: _kValueStyle,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Color(0xFF757575)),
                                  items: _products
                                      .where((p) => p.id != null)
                                      .map(
                                        (p) => DropdownMenuItem<int>(
                                          value: p.id,
                                          child: Text(
                                            p.name ??
                                                p.defaultCode ??
                                                'Unknown',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) =>
                                      setState(() => _selectedProductId = val),
                                ),
                              ),

                              const SizedBox(height: 12),

                              // Return Quantity
                              _fieldContainer(
                                label: 'Return Quantity',
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _qtyController,
                                        keyboardType: TextInputType.number,
                                        style: _kValueStyle,
                                        decoration: const InputDecoration(
                                          border: InputBorder.none,
                                          isDense: true,
                                          contentPadding: EdgeInsets.zero,
                                          filled: false,
                                        ),
                                      ),
                                    ),
                                    const Text(
                                      'Units',
                                      style: TextStyle(
                                        color: Color(0xFF9E9E9E),
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 12),

                              // Reason dropdown
                              _fieldContainer(
                                label: 'Reason',
                                child: DropdownButton<String>(
                                  value: _selectedReason,
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  style: _kValueStyle,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Color(0xFF757575)),
                                  items: _reasons
                                      .map(
                                        (r) => DropdownMenuItem<String>(
                                          value: r,
                                          child: Text(r),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) =>
                                      setState(() => _selectedReason = val!),
                                ),
                              ),

                              const SizedBox(height: 12),

                              // Additional Notes
                              _fieldContainer(
                                label: 'Additional Notes (Optional)',
                                child: TextField(
                                  controller: _notesController,
                                  maxLines: 3,
                                  style: _kValueStyle,
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                    filled: false,
                                    hintText: 'Add any relevant details...',
                                    hintStyle: _kHintStyle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── sticky action button ──
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _processReturn,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.assignment_return_outlined),
                      label: Text(
                        _isProcessing ? 'Processing...' : 'Process Return',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kTeal,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
