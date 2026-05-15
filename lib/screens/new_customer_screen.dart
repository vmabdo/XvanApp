import 'package:flutter/material.dart';
import 'package:van_sales_app/models/res_partner.dart';
import 'package:van_sales_app/services/database_helper.dart';

class NewCustomerScreen extends StatefulWidget {
  const NewCustomerScreen({super.key});

  @override
  State<NewCustomerScreen> createState() => _NewCustomerScreenState();
}

class _NewCustomerScreenState extends State<NewCustomerScreen> {
  // ── Vanguard Field palette ──────────────────────────────────────────
  static const Color _teal   = Color(0xFF00796B);
  static const Color _bg     = Color(0xFFF4F4F9);
  static const Color _label  = Color(0xFF374151);
  static const Color _hint   = Color(0xFF9CA3AF);
  static const Color _fieldBg = Color(0xFFEDEDED);

  // ── Controllers ─────────────────────────────────────────────────────
  final _nameController    = TextEditingController();
  final _phoneController   = TextEditingController();
  final _addressController = TextEditingController();

  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // ── Save logic ──────────────────────────────────────────────────────
  Future<void> _saveCustomer() async {
    final name    = _nameController.text.trim();
    final phone   = _phoneController.text.trim();
    final address = _addressController.text.trim();

    // 1. Validate required fields
    if (name.isEmpty) {
      _showSnackBar('Customer Name is required.', isError: true);
      return;
    }
    if (address.isEmpty) {
      _showSnackBar('Address is required.', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final db = await DatabaseHelper().database;

      // 2. Build the new partner model:
      //    - sync_status = 'pending' (ready for backend push)
      //    - offline_created = true  (flag for backend to create in Odoo)
      final newCustomer = ResPartner(
        name: name,
        phone: phone,
        address: address,
        creditLimit: 0.0,
        creditBalance: 0.0,
        isActive: true,
        offlineCreated: true,
        syncStatus: 'pending',
      );

      // 3. Insert into SQLite
      await db.insert('res_partner', newCustomer.toMap());

      if (mounted) {
        // 4. Clear fields
        _nameController.clear();
        _phoneController.clear();
        _addressController.clear();

        // 5. Success Snackbar
        _showSnackBar("Customer '$name' added offline and ready for sync.");

        // 6. Return to previous screen
        Navigator.pop(context);
      }
    } catch (e) {
      debugPrint('Error saving customer: $e');
      if (mounted) {
        _showSnackBar('Database error: Could not save customer.', isError: true);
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
          icon: const Icon(Icons.arrow_back, color: _teal),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Add Customer',
          style: TextStyle(
            color: _teal,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Page title ─────────────────────────────────────────
            const Text(
              'New Customer Profile',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: Color(0xFF111827),
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Enter the details below to add a new stop to your route.',
              style: TextStyle(
                fontSize: 15,
                color: _hint,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 36),

            // ── Customer Name ──────────────────────────────────────
            _buildFieldLabel('Customer Name'),
            const SizedBox(height: 8),
            _buildTextField(
              controller: _nameController,
              hint: 'e.g. Acme Corporation',
              icon: Icons.person_outline,
            ),
            const SizedBox(height: 24),

            // ── Phone Number ───────────────────────────────────────
            _buildFieldLabel('Phone Number'),
            const SizedBox(height: 8),
            _buildTextField(
              controller: _phoneController,
              hint: '(555) 123-4567',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 24),

            // ── Address ────────────────────────────────────────────
            _buildFieldLabel('Address'),
            const SizedBox(height: 8),
            _buildTextField(
              controller: _addressController,
              hint: '123 Industrial Pkwy, Suite 400',
              icon: Icons.location_on_outlined,
              maxLines: 3,
            ),
            const SizedBox(height: 48),

            // ── Save Button ────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveCustomer,
                icon: _isSaving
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
                  _isSaving ? 'Saving...' : 'Save Customer',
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
          ],
        ),
      ),
    );
  }

  // ── Helper widgets ──────────────────────────────────────────────────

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

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: const TextStyle(
        fontSize: 15,
        color: Color(0xFF111827),
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: _fieldBg,
        hintText: hint,
        hintStyle: const TextStyle(
          color: _hint,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        prefixIcon: Icon(icon, color: _hint, size: 22),
        // Align prefix icon to the top for multiline fields
        prefixIconConstraints: maxLines > 1
            ? const BoxConstraints(minWidth: 48, minHeight: 48)
            : null,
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
        contentPadding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: maxLines > 1 ? 16 : 0,
        ),
      ),
    );
  }
}
