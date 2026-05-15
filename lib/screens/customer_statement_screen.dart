import 'package:flutter/material.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';

class CustomerStatementScreen extends StatefulWidget {
  final int? preSelectedCustomerId;
  const CustomerStatementScreen({super.key, this.preSelectedCustomerId});

  @override
  State<CustomerStatementScreen> createState() =>
      _CustomerStatementScreenState();
}

class _CustomerStatementScreenState extends State<CustomerStatementScreen> {
  // ── Vanguard Field palette ───────────────────────────────────────────
  static const Color _teal    = Color(0xFF00796B);
  static const Color _amber   = Color(0xFFFFAB40);
  static const Color _bg      = Color(0xFFF4F4F9);
  static const Color _fieldBg = Color(0xFFE4E4E4);
  static const Color _hint    = Color(0xFFADB5BD);
  static const Color _label   = Color(0xFF374151);

  // ── State ────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _customers    = [];
  List<Map<String, dynamic>> _ledgerRecords = [];

  /// CRITICAL: We use int (primitive) as the dropdown value, NOT the full Map,
  /// to avoid the 'exactly one item with value' assertion error.
  int? _selectedCustomerId;

  bool _isLoadingCustomers = true;
  bool _isLoadingLedger    = false;
  bool _isPrinting         = false;

  // Derived from selected customer's res_partner row
  double _creditBalance = 0.0;
  String _customerName  = '';

  @override
  void initState() {
    super.initState();
    if (widget.preSelectedCustomerId != null) {
      _selectedCustomerId = widget.preSelectedCustomerId;
      _onCustomerSelected(_selectedCustomerId);
    }
    _loadCustomers();
  }

  // ── Data loading ─────────────────────────────────────────────────────

  Future<void> _loadCustomers() async {
    final db      = await DatabaseHelper().database;
    final results = await db.query('res_partner', orderBy: 'name ASC');
    if (mounted) {
      setState(() {
        _customers = results;
        _isLoadingCustomers = false;
      });
    }
  }

  Future<void> _onCustomerSelected(int? id) async {
    if (id == null) return;
    setState(() {
      _selectedCustomerId = id;
      _isLoadingLedger    = true;
      _ledgerRecords      = [];
      _creditBalance      = 0.0;
      _customerName       = '';
    });

    final db       = await DatabaseHelper().database;
    final custRows = await db.query('res_partner', where: 'id = ?', whereArgs: [id]);

    if (custRows.isNotEmpty) {
      _customerName  = custRows.first['name']?.toString() ?? 'Unknown';
      _creditBalance = (custRows.first['credit_balance'] as num?)?.toDouble() ?? 0.0;
    }

    // Fetch orders for this partner
    final orders = await db.query(
      'sale_order',
      where: 'partner_id = ?',
      whereArgs: [id],
    );

    // Fetch payments for this partner
    final payments = await db.query(
      'account_payment',
      where: 'partner_id = ?',
      whereArgs: [id],
    );

    final List<Map<String, dynamic>> all = [];

    // Orders → positive amounts
    for (final row in orders) {
      all.add({
        'date':   row['date_order'] ?? '',
        'type':   row['invoice_type'] == 'return' ? 'Return' : 'Sale Order',
        'amount': (row['amount_total'] as num?)?.toDouble() ?? 0.0,
        'ref':    row['mobile_uuid'] ?? 'SO-${row['id']}',
        'isPayment': false,
        'isReturn':  row['invoice_type'] == 'return',
      });
    }

    // Payments → negative amounts
    for (final row in payments) {
      all.add({
        'date':   row['payment_date'] ?? '',
        'type':   'Account Payment',
        'amount': (row['amount'] as num?)?.toDouble() ?? 0.0,
        'ref':    row['mobile_uuid'] ?? 'PAY-${row['id']}',
        'isPayment': true,
        'isReturn':  false,
      });
    }

    // Sort descending by date
    all.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));

    if (mounted) {
      setState(() {
        _ledgerRecords   = all;
        _isLoadingLedger = false;
      });
    }
  }

  // ── Print ────────────────────────────────────────────────────────────
  Future<void> _printStatement() async {
    if (_selectedCustomerId == null) {
      _showSnackBar('Please select a customer first.', isError: true);
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final bool? connected = await PrinterService().isConnected();
      if (connected == true) {
        await PrinterService().printCustomerStatement(
          _customerName,
          _creditBalance,
          _ledgerRecords,
        );
        _showSnackBar('Statement printed successfully!');
      } else {
        _showSnackBar('Printer not connected. Please connect in Settings.', isError: true);
      }
    } catch (e) {
      _showSnackBar('Printing failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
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

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _label),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoadingCustomers
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Page header ─────────────────────────────
                        const Text(
                          'Customer Statement',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF111827),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Review transaction history and balances.',
                          style: TextStyle(fontSize: 14, color: _hint),
                        ),
                        const SizedBox(height: 24),

                        // ── Customer dropdown ───────────────────────
                        _buildSectionLabel('CUSTOMER'),
                        const SizedBox(height: 8),
                        _buildCustomerDropdown(),
                        const SizedBox(height: 20),

                        // ── Balance card ────────────────────────────
                        if (_selectedCustomerId != null) ...[
                          _buildBalanceCard(),
                          const SizedBox(height: 16),

                          // ── Print button ────────────────────────────
                          _buildPrintButton(),
                          const SizedBox(height: 28),

                          // ── Transaction history ─────────────────────
                          const Text(
                            'Transaction History',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111827),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildTransactionList(),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // ── Customer Dropdown ────────────────────────────────────────────────
  Widget _buildCustomerDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          const Text(
            'CUSTOMER',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: _hint,
              letterSpacing: 1.4,
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              isExpanded: true,
              value: _selectedCustomerId,
              hint: const Text(
                'Select a customer…',
                style: TextStyle(color: _hint, fontSize: 15),
              ),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _hint,
                size: 26,
              ),
              style: const TextStyle(
                color: Color(0xFF111827),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              dropdownColor: Colors.white,
              borderRadius: BorderRadius.circular(14),
              // ✅ value = customer['id'] as int (primitive) — no assertion errors
              items: _customers.map((c) {
                return DropdownMenuItem<int>(
                  value: c['id'] as int,
                  child: Text(c['name']?.toString() ?? 'Unknown'),
                );
              }).toList(),
              onChanged: _onCustomerSelected,
            ),
          ),
        ],
      ),
    );
  }

  // ── Balance Card ─────────────────────────────────────────────────────
  Widget _buildBalanceCard() {
    // Sum totals from ledger
    double totalOrders   = 0;
    double totalPayments = 0;
    for (final r in _ledgerRecords) {
      final amt = (r['amount'] as num).toDouble();
      if (r['isPayment'] == true) {
        totalPayments += amt;
      } else {
        totalOrders += amt;
      }
    }
    final netBalance = totalOrders - totalPayments;
    // "Overdue" heuristic: overdue = credit_balance from partner record
    final overdue = _creditBalance > 0 ? _creditBalance : 0.0;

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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CURRENT TOTAL BALANCE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _hint,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 10),
                _isLoadingLedger
                    ? const CircularProgressIndicator(color: _teal)
                    : Text(
                        '\$${netBalance.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111827),
                          letterSpacing: -0.5,
                        ),
                      ),
                if (overdue > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.arrow_downward, color: Colors.red, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '\$${overdue.toStringAsFixed(2)} Overdue',
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2F1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.receipt_long_outlined, color: _teal, size: 22),
          ),
        ],
      ),
    );
  }

  // ── Print Button ─────────────────────────────────────────────────────
  Widget _buildPrintButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: (_isPrinting || _isLoadingLedger || _ledgerRecords.isEmpty)
            ? null
            : _printStatement,
        icon: _isPrinting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
              )
            : const Icon(Icons.print_outlined, size: 22),
        label: Text(
          _isPrinting ? 'Printing…' : 'Print Statement',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _teal,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _teal.withValues(alpha: 0.5),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  // ── Transaction List ─────────────────────────────────────────────────
  Widget _buildTransactionList() {
    if (_isLoadingLedger) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }
    if (_ledgerRecords.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(
            'No transactions found for this customer.',
            style: TextStyle(color: _hint, fontSize: 14),
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _ledgerRecords.length,
      itemBuilder: (context, index) => _buildTransactionCard(_ledgerRecords[index]),
    );
  }

  Widget _buildTransactionCard(Map<String, dynamic> record) {
    final bool isPayment = record['isPayment'] == true;
    final bool isReturn  = record['isReturn']  == true;
    final double amount  = (record['amount'] as num).toDouble();
    final String ref     = record['ref']?.toString() ?? '—';
    final String type    = record['type']?.toString() ?? '—';

    // Date formatting: take first 10 chars of ISO string → "YYYY-MM-DD"
    String rawDate = record['date']?.toString() ?? '';
    String dateLabel = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;

    // Display: payments are negative (red), sales are positive (dark), returns are orange
    final Color amountColor = isPayment
        ? _amber
        : isReturn
            ? Colors.orange
            : const Color(0xFF111827);
    final String amountPrefix = isPayment ? '-' : '+';

    // Icon
    final IconData icon = isPayment
        ? Icons.payments_outlined
        : isReturn
            ? Icons.assignment_return_outlined
            : Icons.shopping_cart_outlined;
    final Color iconBg = isPayment
        ? const Color(0xFFFFF7ED)
        : const Color(0xFFE8F2F1);
    final Color iconColor = isPayment ? _amber : _teal;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ref,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$dateLabel · $type',
                      style: const TextStyle(fontSize: 12, color: _hint),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$amountPrefix\$${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: amountColor,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  // ── Helper ───────────────────────────────────────────────────────────
  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _hint,
        letterSpacing: 1.4,
      ),
    );
  }
}
