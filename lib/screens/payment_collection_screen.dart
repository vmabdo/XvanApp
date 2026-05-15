import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';

class PaymentCollectionScreen extends StatefulWidget {
  const PaymentCollectionScreen({super.key});

  @override
  State<PaymentCollectionScreen> createState() =>
      _PaymentCollectionScreenState();
}

class _PaymentCollectionScreenState extends State<PaymentCollectionScreen> {
  // ── Vanguard Field palette ───────────────────────────────────────────
  static const Color _teal    = Color(0xFF00796B);
  static const Color _bg      = Color(0xFFF4F4F9);
  static const Color _fieldBg = Color(0xFFE4E4E4);
  static const Color _hint    = Color(0xFFADB5BD);
  static const Color _label   = Color(0xFF374151);

  // ── Controllers & State ──────────────────────────────────────────────
  final _amountController = TextEditingController();
  final _notesController  = TextEditingController();

  List<Map<String, dynamic>> _customers = [];

  /// CRITICAL: We use the primitive int ID as the DropdownButton value,
  /// NOT the entire Map, to prevent the 'exactly one item' assertion error.
  int? _selectedCustomerId;

  bool _isLoading  = true;
  bool _isSaving   = false;
  double _routeBalance = 0.0; // sum of today's collected payments

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([_loadCustomers(), _loadRouteBalance()]);
  }

  /// Loads all active customers for the dropdown.
  Future<void> _loadCustomers() async {
    final db = await DatabaseHelper().database;
    final results = await db.query('res_partner', orderBy: 'name ASC');
    if (mounted) {
      setState(() {
        _customers = results;
        _isLoading = false;
      });
    }
  }

  /// Sums all payments recorded today to display the Route Balance.
  Future<void> _loadRouteBalance() async {
    try {
      final db    = await DatabaseHelper().database;
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day)
          .toIso8601String();
      final end   = DateTime(today.year, today.month, today.day, 23, 59, 59)
          .toIso8601String();

      final result = await db.rawQuery(
        "SELECT SUM(amount) FROM account_payment "
        "WHERE payment_date >= ? AND payment_date <= ?",
        [start, end],
      );
      final sum = result.first.values.first;
      if (mounted) {
        setState(() {
          _routeBalance = (sum is num ? sum.toDouble() : 0.0);
        });
      }
    } catch (_) {}
  }

  // ── Save logic ───────────────────────────────────────────────────────
  Future<void> _savePayment() async {
    // 1. Validate customer
    if (_selectedCustomerId == null) {
      _showSnackBar('Please select a customer.', isError: true);
      return;
    }

    // 2. Validate amount
    final amountText = _amountController.text.trim();
    final amount     = double.tryParse(amountText) ?? 0.0;
    if (amount <= 0) {
      _showSnackBar('Please enter a valid amount greater than 0.', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final db          = await DatabaseHelper().database;
      final partnerId   = _selectedCustomerId!;
      final customer    = _customers.firstWhere((c) => c['id'] == partnerId);
      final customerName = customer['name'] as String? ?? 'Unknown Customer';
      final notes       = _notesController.text.trim();
      final paymentDate = DateTime.now().toIso8601String();
      final uuid        = 'PAY-${DateTime.now().millisecondsSinceEpoch}';

      // 3. Insert with sync_status = 'pending'
      await db.insert('account_payment', {
        'mobile_uuid':   uuid,
        'partner_id':    partnerId,
        'amount':        amount,
        'payment_date':  paymentDate,
        'notes':         notes,
        'sync_status':   'pending',
      });

      // 4. Retain existing Bluetooth printer logic
      try {
        await PrinterService().printPaymentReceipt(customerName, amount, uuid);
      } catch (e) {
        debugPrint('Printer error (non-fatal): $e');
      }

      // 5. Refresh balance display
      await _loadRouteBalance();

      if (mounted) {
        _showSnackBar('Payment collected successfully!');
        Navigator.pop(context);
      }
    } catch (e) {
      debugPrint('Save payment error: $e');
      if (mounted) {
        _showSnackBar('Database error: Could not save payment.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : _teal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildBalanceCard(),
                        const SizedBox(height: 28),
                        _buildFieldLabel('Customer'),
                        const SizedBox(height: 8),
                        _buildCustomerDropdown(),
                        const SizedBox(height: 24),
                        _buildFieldLabel('Amount Paid'),
                        const SizedBox(height: 8),
                        _buildAmountField(),
                        const SizedBox(height: 24),
                        _buildFieldLabel('Notes/Reference'),
                        const SizedBox(height: 8),
                        _buildNotesField(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                _buildSaveButton(),
              ],
            ),
    );
  }

  // ── AppBar ───────────────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Color(0xFF374151)),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          // "FA" avatar badge matching design
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Text(
              'FA',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Collect Payment',
            style: TextStyle(
              color: _teal,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ],
      ),
      actions: [
        // Sync indicator icon (top-right)
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Icon(Icons.sync, color: Colors.grey.shade400, size: 22),
        ),
      ],
    );
  }

  // ── Balance Card ─────────────────────────────────────────────────────
  Widget _buildBalanceCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CURRENT ROUTE BALANCE',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _hint,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '\$${_routeBalance.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  // ── Customer Dropdown ────────────────────────────────────────────────
  /// Uses int _selectedCustomerId (primitive) as value — NOT the Map object —
  /// to prevent the Flutter 'exactly one item with value' assertion error.
  Widget _buildCustomerDropdown() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          value: _selectedCustomerId,
          hint: const Text(
            'Select Customer',
            style: TextStyle(color: _hint, fontSize: 15),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: _hint,
            size: 28,
          ),
          style: const TextStyle(
            color: Color(0xFF111827),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          // ✅ value = customer['id'] as int — safe primitive
          items: _customers.map((customer) {
            return DropdownMenuItem<int>(
              value: customer['id'] as int,
              child: Text(customer['name']?.toString() ?? 'Unknown'),
            );
          }).toList(),
          onChanged: (val) => setState(() => _selectedCustomerId = val),
        ),
      ),
    );
  }

  // ── Amount Field ─────────────────────────────────────────────────────
  Widget _buildAmountField() {
    return Container(
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          // Currency prefix
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              '\$',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: Color(0xFF374151),
              ),
              decoration: const InputDecoration(
                hintText: '0.00',
                hintStyle: TextStyle(
                  color: _hint,
                  fontSize: 22,
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Notes Field ──────────────────────────────────────────────────────
  Widget _buildNotesField() {
    return TextField(
      controller: _notesController,
      maxLines: 4,
      style: const TextStyle(
        fontSize: 15,
        color: Color(0xFF111827),
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: _fieldBg,
        hintText: 'Invoice #, Check #, or special\ninstructions...',
        hintStyle: const TextStyle(
          color: _hint,
          fontSize: 15,
          height: 1.5,
        ),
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
        contentPadding: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Save Button (sticky footer) ──────────────────────────────────────
  Widget _buildSaveButton() {
    return Container(
      color: _bg,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton.icon(
          onPressed: _isSaving ? null : _savePayment,
          icon: _isSaving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : const Icon(Icons.payment_outlined, size: 22),
          label: Text(
            _isSaving ? 'Processing...' : 'Save Payment',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _teal,
            foregroundColor: Colors.white,
            disabledBackgroundColor: _teal.withValues(alpha: 0.6),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  // ── Section label helper ─────────────────────────────────────────────
  Widget _buildFieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _label,
      ),
    );
  }
}
