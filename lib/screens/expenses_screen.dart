import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:van_sales_app/services/database_helper.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  // ── Vanguard Field palette ──────────────────────────────────────────
  static const Color _teal    = Color(0xFF00796B);
  static const Color _bg      = Color(0xFFF4F4F9);
  static const Color _fieldBg = Color(0xFFE8E8E8);
  static const Color _hint    = Color(0xFFADB5BD);
  static const Color _label   = Color(0xFF374151);

  // ── State ───────────────────────────────────────────────────────────
  final _amountController = TextEditingController(text: '0.00');
  final _notesController  = TextEditingController();

  final List<String> _categories = [
    'Fuel',
    'Tolls',
    'Meals',
    'Maintenance',
    'Other',
  ];
  String? _selectedCategory;
  bool _isProcessing = false;

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ── Save logic ──────────────────────────────────────────────────────
  Future<void> _saveExpense() async {
    final amountText = _amountController.text.trim();
    final amount     = double.tryParse(amountText) ?? 0.0;

    // 1. Validate
    if (amount <= 0) {
      _showSnackBar('Please enter a valid amount greater than 0.', isError: true);
      return;
    }
    if (_selectedCategory == null) {
      _showSnackBar('Please select an expense category.', isError: true);
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final db = await DatabaseHelper().database;

      // 2. Insert into SQLite
      await db.insert('driver_expense', {
        'category':    _selectedCategory,
        'amount':      amount,
        'date':        DateTime.now().toIso8601String(),
        'notes':       _notesController.text.trim(),
        'sync_status': 'pending',
      });

      if (mounted) {
        // 3. Clear form
        _amountController.text = '0.00';
        _notesController.clear();
        setState(() => _selectedCategory = null);

        // 4. Success SnackBar
        _showSnackBar(
          'Expense saved locally and will be deducted from End of Day totals.',
        );

        // 5. Return to previous screen
        Navigator.pop(context);
      }
    } catch (e) {
      debugPrint('Error saving expense: $e');
      if (mounted) {
        _showSnackBar('Database error: Could not save expense.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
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

  // ── Capture receipt placeholder ─────────────────────────────────────
  void _captureReceipt() {
    // image_picker integration planned for a future iteration.
    _showSnackBar('Camera capture will be available in the next update.');
  }

  // ── Build ───────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF374151)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'New Expense',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Amount Card ──────────────────────────────────
                  _buildAmountCard(),
                  const SizedBox(height: 28),

                  // ── Expense Category ─────────────────────────────
                  _buildFieldLabel('Expense Category'),
                  const SizedBox(height: 8),
                  _buildCategoryDropdown(),
                  const SizedBox(height: 24),

                  // ── Notes ────────────────────────────────────────
                  _buildFieldLabel('Notes or Receipt No.'),
                  const SizedBox(height: 8),
                  _buildNotesField(),
                  const SizedBox(height: 24),

                  // ── Digital Documentation ─────────────────────────
                  _buildFieldLabel('Digital Documentation'),
                  const SizedBox(height: 8),
                  _buildCaptureReceiptCard(),
                ],
              ),
            ),
          ),

          // ── Sticky Save Button ─────────────────────────────────────
          _buildSaveButton(),
        ],
      ),
    );
  }

  // ── Amount card (large centered input) ─────────────────────────────
  Widget _buildAmountCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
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
        children: [
          // "AMOUNT" label
          const Text(
            'AMOUNT',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _hint,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 16),
          // Currency + number row
          IntrinsicHeight(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Currency symbol
                Text(
                  '\$',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w400,
                    color: Colors.grey.shade600,
                    height: 1.0,
                  ),
                ),
                const SizedBox(width: 4),
                // Editable number
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                    ],
                    onTap: () {
                      // Clear placeholder on first tap
                      if (_amountController.text == '0.00') {
                        _amountController.clear();
                      }
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.w300,
                      color: Colors.grey.shade500,
                      letterSpacing: -1,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Category dropdown ───────────────────────────────────────────────
  Widget _buildCategoryDropdown() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCategory,
          isExpanded: true,
          hint: const Text(
            'Select a category...',
            style: TextStyle(color: _hint, fontSize: 15),
          ),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _hint, size: 28),
          style: const TextStyle(
            color: Color(0xFF111827),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14),
          items: _categories.map((cat) {
            return DropdownMenuItem<String>(
              value: cat,
              child: Text(cat),
            );
          }).toList(),
          onChanged: (val) => setState(() => _selectedCategory = val),
        ),
      ),
    );
  }

  // ── Notes field ─────────────────────────────────────────────────────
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
        hintText: 'Add specific details, location, or\nreference numbers...',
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

  // ── Capture receipt card ────────────────────────────────────────────
  Widget _buildCaptureReceiptCard() {
    return GestureDetector(
      onTap: _captureReceipt,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(
          color: _fieldBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.add_a_photo_outlined,
                color: _teal,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Capture Receipt',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Save button (sticky at bottom) ──────────────────────────────────
  Widget _buildSaveButton() {
    return Container(
      color: _bg,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton.icon(
          onPressed: _isProcessing ? null : _saveExpense,
          icon: _isProcessing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : const Icon(Icons.save_outlined, size: 22),
          label: Text(
            _isProcessing ? 'Saving...' : 'Save Expense',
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

  // ── Section label helper ────────────────────────────────────────────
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
