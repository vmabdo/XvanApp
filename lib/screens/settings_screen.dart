import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:van_sales_app/services/printer_service.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:van_sales_app/screens/login_screen.dart';

// ─────────────────────────────────────────────
//  Vanguard Field Design Tokens
// ─────────────────────────────────────────────
const _kTeal = Color(0xFF00796B);
const _kScaffoldBg = Color(0xFFF4F4F9);
const _kCardBg = Colors.white;
const _kInputFill = Color(0xFFF0F0F5);
const _kDangerCardBg = Color(0xFFFFF5F5);
const _kDangerRed = Color(0xFFD32F2F);
const _kSecondaryBtnBg = Color(0xFFEEEEEE);
const _kSecondaryBtnFg = Color(0xFF424242);
const _kSubtitleColor = Color(0xFF757575);

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _apiUrlController = TextEditingController();
  final PrinterService _printerService = PrinterService();

  List<BluetoothDevice> _devices = [];
  BluetoothDevice? _selectedDevice;
  bool _isLoading = true;

  // ─── Lifecycle ───────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _apiUrlController.dispose();
    super.dispose();
  }

  // ─── Load ────────────────────────────────────
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _apiUrlController.text = prefs.getString('api_base_url') ?? '';

    final List<BluetoothDevice> devices =
        await _printerService.getPairedDevices();
    final String? defaultAddress = prefs.getString('default_printer');

    BluetoothDevice? selected;
    if (defaultAddress != null) {
      try {
        selected =
            devices.firstWhere((d) => d.address == defaultAddress);
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _devices = devices;
        _selectedDevice = selected;
        _isLoading = false;
      });
    }

    // Listen to Bluetooth state changes (no-op storage needed for UI rebuild)
    _printerService.bluetooth.onStateChanged().listen((_) {
      if (mounted) setState(() {});
    });
  }

  // ─── Network ─────────────────────────────────
  Future<void> _saveApiSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_base_url', _apiUrlController.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Network settings saved successfully.'),
          ],
        ),
        backgroundColor: _kTeal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  // ─── Printer ─────────────────────────────────
  Future<void> _savePrinterSettings(BluetoothDevice? device) async {
    if (device == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('default_printer', device.address ?? '');
    setState(() => _selectedDevice = device);

    final bool result = await _printerService.connect(device);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result
            ? 'Printer connected and saved.'
            : 'Printer saved but connection failed.'),
        backgroundColor: result ? _kTeal : Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Future<void> _testPrint() async {
    final bool? connected = await _printerService.isConnected();
    if (connected != true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Printer not connected.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      return;
    }
    await _printerService.printInvoice(
      'Test Customer',
      'cash',
      'normal',
      123.45,
      [
        {'name': 'Test Item', 'qty': 1, 'price': 123.45, 'subtotal': 123.45},
      ],
    );
  }

  // ─── Danger Zone ─────────────────────────────
  Future<void> _handleWipeLocalData() async {
    // Step 1: Count pending records across relevant tables
    final db = await DatabaseHelper().database;
    const tablesToCheck = [
      'sale_order',
      'account_payment',
      'van_route_stop',
      'driver_expense',
      'transfer_request',
      'return_order',
    ];

    int pendingCount = 0;
    for (final table in tablesToCheck) {
      try {
        pendingCount += Sqflite.firstIntValue(
              await db.rawQuery(
                'SELECT COUNT(*) FROM $table WHERE sync_status = ?',
                ['pending'],
              ),
            ) ??
            0;
      } catch (_) {}
    }

    if (!mounted) return;

    // Step 2: Abort if pending records exist
    if (pendingCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.sync_problem, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cannot wipe data. You have $pendingCount unsynced transaction(s).',
                ),
              ),
            ],
          ),
          backgroundColor: _kDangerRed,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      return;
    }

    // Step 3: Confirmation dialog
    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: _kDangerRed, size: 28),
            const SizedBox(width: 10),
            const Text(
              'Are you sure?',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'This will permanently delete all local transaction data '
          '(orders, payments, expenses, transfers). '
          'Master data (customers, products, inventory) will be preserved.\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kDangerRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Wipe Data'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Step 4: Execute wipe
    await db.transaction((txn) async {
      await txn.delete('sale_order');
      await txn.delete('sale_order_line');
      await txn.delete('account_payment');
      await txn.delete('driver_expense');
      await txn.delete('transfer_request');
      await txn.delete('transfer_request_line');
    });

    // Step 5: Clear SharedPreferences except login status
    final prefs = await SharedPreferences.getInstance();
    final String? savedUrl = prefs.getString('api_base_url');
    final String? savedPrinter = prefs.getString('default_printer');
    await prefs.clear();
    if (savedUrl != null) await prefs.setString('api_base_url', savedUrl);
    if (savedPrinter != null) {
      await prefs.setString('default_printer', savedPrinter);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Local transaction data wiped successfully.'),
          ],
        ),
        backgroundColor: _kTeal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  // ─── Build ────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kScaffoldBg,
      appBar: AppBar(
        backgroundColor: _kScaffoldBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black87, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Precision Navigator',
          style: TextStyle(
            color: _kTeal,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _kTeal),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
              children: [
                // ── Page Header ───────────────────────
                _buildPageHeader(),
                const SizedBox(height: 28),

                // ── Network Configuration Card ─────────
                _buildNetworkCard(),
                const SizedBox(height: 20),

                // ── Peripherals Card ───────────────────
                _buildPeripheralsCard(),
                const SizedBox(height: 20),

                // ── Danger Zone Card ───────────────────
                _buildDangerZoneCard(),
                const SizedBox(height: 20),

                // ── Developer Actions ──────────────────
                _buildDeveloperActions(),
                const SizedBox(height: 20),

                // ── Logout ─────────────────────────────
                _buildLogoutButton(),
              ],
            ),
    );
  }

  // ─── Page Header ─────────────────────────────
  Widget _buildPageHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'System Settings',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: Colors.black87,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Configure operational parameters and device connections.',
          style: TextStyle(
            fontSize: 14,
            color: _kSubtitleColor,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ─── Network Configuration Card ──────────────
  Widget _buildNetworkCard() {
    return _VanguardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card heading
          _buildCardHeading(
            icon: Icons.dns_rounded,
            label: 'Network Configuration',
          ),
          const SizedBox(height: 20),

          // API Base URL field
          TextField(
            controller: _apiUrlController,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
            decoration: InputDecoration(
              labelText: 'API Base URL',
              labelStyle: TextStyle(
                  color: _kTeal, fontSize: 12, fontWeight: FontWeight.w600),
              filled: true,
              fillColor: _kInputFill,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kTeal, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Save Network button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saveApiSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                textStyle: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600),
              ),
              child: const Text('Save Network'),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Peripherals Card ────────────────────────
  Widget _buildPeripheralsCard() {
    return _VanguardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeading(
            icon: Icons.print_rounded,
            label: 'Peripherals',
          ),
          const SizedBox(height: 20),

          // Active Printer dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: _kInputFill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(
                  'Active Thermal Printer',
                  style: TextStyle(
                    color: _kTeal,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                DropdownButton<BluetoothDevice>(
                  value: _selectedDevice,
                  isExpanded: true,
                  underline: const SizedBox(),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded,
                      color: Colors.black54),
                  style: const TextStyle(
                      fontSize: 14, color: Colors.black87),
                  hint: const Text(
                    'Select a printer…',
                    style: TextStyle(color: Colors.black38, fontSize: 14),
                  ),
                  items: _devices.map((device) {
                    return DropdownMenuItem<BluetoothDevice>(
                      value: device,
                      child: Text(
                        '${device.name ?? "Unknown"} - (${device.address ?? ""})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _savePrinterSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Test Print button (secondary style)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _testPrint,
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: const Text('Test Print'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kSecondaryBtnBg,
                foregroundColor: _kSecondaryBtnFg,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                textStyle: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Danger Zone Card ────────────────────────
  Widget _buildDangerZoneCard() {
    return Container(
      decoration: BoxDecoration(
        color: _kDangerCardBg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Heading with red warning icon
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: _kDangerRed, size: 22),
                const SizedBox(width: 10),
                const Text(
                  'Danger Zone',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Warning text
            Text(
              'Wiping local data will remove all unsynced invoices, '
              'vehicle checks, and route progress. This action cannot be '
              'undone. Ensure you have attempted a manual sync before proceeding.',
              style: TextStyle(
                fontSize: 13,
                color: _kSubtitleColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),

            // Wipe Local Data button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _handleWipeLocalData,
                icon: const Icon(Icons.delete_sweep_rounded, size: 20),
                label: const Text('Wipe Local Data'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kDangerRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeveloperActions() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _forceClearSync,
        icon: const Icon(Icons.bug_report, size: 20),
        label: const Text('Force Clear Sync (Dev)'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange.shade800,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Future<void> _forceClearSync() async {
    final db = await DatabaseHelper().database;
    const tables = [
      'sale_order',
      'account_payment',
      'van_route_stop',
      'driver_expense',
      'transfer_request',
      'return_order',
    ];
    await db.transaction((txn) async {
      for (final t in tables) {
        try {
          await txn.update(t, {'sync_status': 'synced'}, where: 'sync_status = ?', whereArgs: ['pending']);
        } catch (_) {}
      }
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Phantom sync data cleared.'),
        backgroundColor: _kTeal,
      ),
    );
  }

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('isLoggedIn');
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );
        },
        icon: const Icon(Icons.logout, size: 20),
        label: const Text('Log Out'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _kDangerRed,
          side: const BorderSide(color: _kDangerRed),
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  // ─── Card Heading ─────────────────────────────
  Widget _buildCardHeading({required IconData icon, required String label}) {
    return Row(
      children: [
        Icon(icon, color: _kTeal, size: 22),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────
//  Shared Vanguard Card Container
// ─────────────────────────────────────────────────
class _VanguardCard extends StatelessWidget {
  final Widget child;
  const _VanguardCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    );
  }
}
