import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/screens/route_screen.dart';
import 'package:van_sales_app/screens/inventory_screen.dart';
import 'package:van_sales_app/screens/sync_screen.dart';
import 'package:van_sales_app/screens/customer_statement_screen.dart';
import 'package:van_sales_app/screens/payment_collection_screen.dart';
import 'package:van_sales_app/screens/return_order_screen.dart';
import 'package:van_sales_app/screens/expenses_screen.dart';
import 'package:van_sales_app/screens/stock_transfers_screen.dart';
import 'package:van_sales_app/screens/new_customer_screen.dart';
import 'package:van_sales_app/screens/end_of_day_screen.dart';
import 'package:van_sales_app/screens/settings_screen.dart';
import 'package:van_sales_app/screens/customer_list_screen.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int)? onNavigateTab;
  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // ── Vanguard Field palette ──────────────────────────────────────────
  static const Color _teal      = Color(0xFF00796B);
  static const Color _amber     = Color(0xFFFFAB40);
  static const Color _bg        = Color(0xFFF4F4F9);
  static const Color _cardWhite = Colors.white;

  // ── Dynamic data ────────────────────────────────────────────────────
  int _visitedStops   = 0;   // stops visited today
  int _totalStops     = 0;   // total stops today
  int _pendingSync    = 0;   // pending records across all transactional tables
  int _pendingStock   = 0;   // pending stock transfer requests

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    try {
      final db = await DatabaseHelper().database;

      // Route status: visited vs total
      final visitedRes = await db.rawQuery(
        "SELECT COUNT(*) FROM van_route_stop WHERE status = 'visited'",
      );
      final totalRes = await db.rawQuery(
        "SELECT COUNT(*) FROM van_route_stop",
      );

      // Pending sync: sum across transactional tables
      final syncTables = [
        'sale_order',
        'van_route_stop',
        'account_payment',
        'driver_expense',
        'transfer_request',
        'return_order',
      ];
      int totalPending = 0;
      for (final table in syncTables) {
        try {
          final res = await db.rawQuery(
            "SELECT COUNT(*) FROM $table WHERE sync_status = 'pending'",
          );
          totalPending += Sqflite.firstIntValue(res) ?? 0;
        } catch (_) {}
      }

      // Stock requests pending approval
      int stockPending = 0;
      try {
        final stockRes = await db.rawQuery(
          "SELECT COUNT(*) FROM transfer_request WHERE sync_status = 'pending'",
        );
        stockPending = Sqflite.firstIntValue(stockRes) ?? 0;
      } catch (_) {}

      if (mounted) {
        setState(() {
          _visitedStops = Sqflite.firstIntValue(visitedRes) ?? 0;
          _totalStops   = Sqflite.firstIntValue(totalRes)   ?? 0;
          _pendingSync  = totalPending;
          _pendingStock = stockPending;
        });
      }
    } catch (e) {
      debugPrint('Dashboard data load error: $e');
    }
  }

  // ── Navigation helper ───────────────────────────────────────────────
  Future<void> _navigate(Widget screen, {bool reload = false}) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (reload) _loadDashboardData();
  }

  // ── Build ───────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          children: [
            _buildHeader(),
            const SizedBox(height: 24),
            _buildSummarySection(),
            const SizedBox(height: 16),
            _buildPrimaryActions(),
            const SizedBox(height: 24),
            _buildOperationsSection(),
            const SizedBox(height: 16),
            _buildEndOfDayTile(),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── 1. Header ───────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Row(
      children: [
        // Avatar
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.grey.shade300,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.person, color: Colors.grey, size: 24),
        ),
        const SizedBox(width: 12),
        // Title
        const Expanded(
          child: Text(
            'Welcome, Driver',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _teal,
              letterSpacing: -0.3,
            ),
          ),
        ),
        // Settings gear
        GestureDetector(
          onTap: () => _navigate(const SettingsScreen()),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.settings, color: Color(0xFF374151), size: 22),
          ),
        ),
      ],
    );
  }

  // ── 2. Summary Section ──────────────────────────────────────────────
  Widget _buildSummarySection() {
    return Column(
      children: [
        _buildStatCard(
          label: 'Route Status',
          icon: Icons.route,
          value: '$_visitedStops',
          valueSuffix: '/$_totalStops',
          subLabel: 'Visited',
        ),
        const SizedBox(height: 12),
        _buildStatCard(
          label: 'Sync Status',
          icon: Icons.sync,
          iconColor: _amber,
          value: '$_pendingSync',
          subLabel: 'Pending Transactions',
        ),
        const SizedBox(height: 12),
        _buildStatCard(
          label: 'Stock Requests',
          icon: Icons.inventory_2_outlined,
          value: '$_pendingStock',
          subLabel: 'Pending Approval',
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String label,
    required IconData icon,
    required String value,
    String valueSuffix = '',
    required String subLabel,
    Color iconColor = const Color(0xFF6B7280),
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: _cardWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7280),
                ),
              ),
              Icon(icon, color: iconColor, size: 20),
            ],
          ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                    height: 1.1,
                  ),
                ),
                if (valueSuffix.isNotEmpty)
                  TextSpan(
                    text: valueSuffix,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subLabel,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ],
      ),
    );
  }

  // ── 3. Primary Actions ──────────────────────────────────────────────
  Widget _buildPrimaryActions() {
    return Column(
      children: [
        // My Route — Teal
        GestureDetector(
          onTap: () {
            if (widget.onNavigateTab != null) {
              widget.onNavigateTab!(1);
            } else {
              _navigate(const RouteScreen(), reload: true);
            }
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'My Route',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _totalStops > 0
                            ? 'Resume next stop · ${_totalStops - _visitedStops} remaining'
                            : 'Resume next stop',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.route, color: Colors.white, size: 24),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Collect Payment — Amber
        GestureDetector(
          onTap: () => _navigate(const PaymentCollectionScreen()),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: _amber,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Collect Payment',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Process open invoices',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.payments_outlined, color: Colors.white, size: 24),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── 4. Operations Grid ──────────────────────────────────────────────
  Widget _buildOperationsSection() {
    final operations = [
      _OpItem('Van Inventory',        Icons.inventory_2_outlined,     () {
        if (widget.onNavigateTab != null) {
          widget.onNavigateTab!(2);
        } else {
          _navigate(const InventoryScreen());
        }
      }),
      _OpItem('Customer\nDirectory',  Icons.people_alt_outlined,       () => _navigate(const CustomerListScreen())),
      _OpItem('Customer\nStatement',  Icons.receipt_outlined,          () => _navigate(const CustomerStatementScreen())),
      _OpItem('Add Expense',          Icons.receipt_long_outlined,     () => _navigate(const ExpensesScreen())),
      _OpItem('Process Return',       Icons.assignment_return_outlined,() => _navigate(const ReturnOrderScreen())),
      _OpItem('Data\nSynchronization',Icons.cloud_sync_outlined,       () {
        if (widget.onNavigateTab != null) {
          widget.onNavigateTab!(3);
        } else {
          _navigate(const SyncScreen(), reload: true);
        }
      }),
      _OpItem('Request Stock',        Icons.shopping_basket_outlined,  () => _navigate(const StockTransfersScreen(), reload: true)),
      _OpItem('Add New\nCustomer',    Icons.person_add_alt_1_outlined, () => _navigate(const NewCustomerScreen())),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Operations',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF111827),
          ),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.15,
          ),
          itemCount: operations.length,
          itemBuilder: (context, index) => _buildOpCard(operations[index]),
        ),
      ],
    );
  }

  Widget _buildOpCard(_OpItem item) {
    return GestureDetector(
      onTap: item.onTap,
      child: Container(
        decoration: BoxDecoration(
          color: _cardWhite,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F2F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(item.icon, color: _teal, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              item.label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 5. End of Day Tile ──────────────────────────────────────────────
  Widget _buildEndOfDayTile() {
    return GestureDetector(
      onTap: () => _navigate(const EndOfDayScreen()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: _cardWhite,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F2F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.summarize_outlined, color: _teal, size: 24),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'End of Day Summary',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Review totals and close shift',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF), size: 22),
          ],
        ),
      ),
    );
  }

}

// ── Helper data classes ─────────────────────────────────────────────────
class _OpItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _OpItem(this.label, this.icon, this.onTap);
}
