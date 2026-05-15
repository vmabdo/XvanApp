import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:van_sales_app/services/database_helper.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen>
    with SingleTickerProviderStateMixin {
  // ── Vanguard Field palette ────────────────────────────────────────────
  static const Color _amber     = Color(0xFFFFAB40);
  static const Color _bg        = Color(0xFFF4F4F9);
  static const Color _cardWhite = Colors.white;
  static const Color _redBadge  = Color(0xFFD32F2F);

  // ── State ─────────────────────────────────────────────────────────────
  int  _pendingOrders = 0;
  int  _pendingVisits = 0;
  bool _isSyncing     = false;

  late AnimationController _pulseController;
  late Animation<double>    _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _loadPendingCounts();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  // ── Data loading ──────────────────────────────────────────────────────
  Future<void> _loadPendingCounts() async {
    try {
      final db = await DatabaseHelper().database;
      
      int ordersCount = 0;
      try {
        final ordersRes = await db.rawQuery(
          "SELECT COUNT(*) FROM sale_order WHERE sync_status = 'pending'",
        );
        ordersCount += Sqflite.firstIntValue(ordersRes) ?? 0;
      } catch (_) {}
      try {
        final returnsRes = await db.rawQuery(
          "SELECT COUNT(*) FROM return_order WHERE sync_status = 'pending'",
        );
        ordersCount += Sqflite.firstIntValue(returnsRes) ?? 0;
      } catch (_) {}

      int othersCount = 0;
      for (final table in ['van_route_stop', 'account_payment', 'driver_expense', 'transfer_request']) {
        try {
          final res = await db.rawQuery(
            "SELECT COUNT(*) FROM $table WHERE sync_status = 'pending'",
          );
          othersCount += Sqflite.firstIntValue(res) ?? 0;
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _pendingOrders = ordersCount;
          _pendingVisits = othersCount;
        });
      }
    } catch (e) {
      debugPrint('SyncScreen data load error: $e');
    }
  }

  // ── Sync action ───────────────────────────────────────────────────────
  Future<void> _performSync() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);

    // Simulate API push delay
    await Future.delayed(const Duration(seconds: 2));

    try {
      final db = await DatabaseHelper().database;
      final syncTables = [
        'sale_order',
        'van_route_stop',
        'account_payment',
        'driver_expense',
        'transfer_request',
        'return_order',
      ];
      for (final table in syncTables) {
        try {
          await db.update(
            table,
            {'sync_status': 'synced'},
            where: 'sync_status = ?',
            whereArgs: ['pending'],
          );
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('SyncScreen sync error: $e');
    }

    // Refresh counters
    await _loadPendingCounts();

    if (mounted) {
      setState(() => _isSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Text(
                'Synchronization successful!',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final int totalPending = _pendingOrders + _pendingVisits;
    final bool hasNothingPending = totalPending == 0;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          child: Column(
            children: [
              const SizedBox(height: 36),

              // ── Header ──────────────────────────────────────────────
              _buildHeader(),

              const SizedBox(height: 48),

              // ── Central Sync Graphic ─────────────────────────────────
              _buildCentralGraphic(totalPending),

              const SizedBox(height: 48),

              // ── Detail Cards ─────────────────────────────────────────
              _buildDetailCards(),

              const SizedBox(height: 48),

              // ── Sync Now Button ──────────────────────────────────────
              _buildSyncButton(hasNothingPending),

              const SizedBox(height: 12),

              // ── Estimated time label ─────────────────────────────────
              Text(
                hasNothingPending
                    ? 'All data is up to date'
                    : 'Est. time: ~${_estimatedSeconds(totalPending)} seconds',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    final now = DateTime.now();
    final lastSync = _formatLastSync(now);

    return Column(
      children: [
        const Text(
          'Data Synchronization',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: Color(0xFF111827),
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.access_time_rounded,
                size: 14, color: Colors.grey.shade500),
            const SizedBox(width: 4),
            Text(
              'Last sync: $lastSync',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade500,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Central Graphic ───────────────────────────────────────────────────
  Widget _buildCentralGraphic(int totalPending) {
    return Center(
      child: SizedBox(
        width: 200,
        height: 200,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Outermost ring
            Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1).withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(40),
              ),
            ),
            // Middle ring
            Container(
              width: 148,
              height: 148,
              decoration: BoxDecoration(
                color: const Color(0xFFFFECB3).withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            // Inner white card
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: _cardWhite,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _isSyncing
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: CircularProgressIndicator(
                        color: _amber,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Center(
                      child: ScaleTransition(
                        scale: _pulseAnim,
                        child: const Icon(
                          Icons.sync_rounded,
                          size: 44,
                          color: _amber,
                        ),
                      ),
                    ),
            ),

            // ── Red badge ──────────────────────────────────────────────
            Positioned(
              top: 10,
              right: 10,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: totalPending > 0
                    ? Container(
                        key: const ValueKey('badge-visible'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _redBadge,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$totalPending Pending',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Container(
                        key: const ValueKey('badge-hidden'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'All Synced',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Detail Cards ──────────────────────────────────────────────────────
  Widget _buildDetailCards() {
    return Row(
      children: [
        Expanded(child: _buildStatCard(
          icon: Icons.shopping_cart_outlined,
          count: _pendingOrders,
          label: 'Orders',
        )),
        const SizedBox(width: 16),
        Expanded(child: _buildStatCard(
          icon: Icons.location_on_outlined,
          count: _pendingVisits,
          label: 'Other',
        )),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required int count,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: _cardWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon + PENDING tag row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 28, color: Colors.grey.shade400),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _amber, width: 1),
                ),
                child: const Text(
                  'PENDING',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFE65100),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Count
          Text(
            count.toString().padLeft(2, '0'),
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              height: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  // ── Sync Button ───────────────────────────────────────────────────────
  Widget _buildSyncButton(bool hasNothingPending) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton(
        onPressed: (_isSyncing || hasNothingPending) ? null : _performSync,
        style: ElevatedButton.styleFrom(
          backgroundColor: hasNothingPending
              ? Colors.grey.shade300
              : _amber,
          disabledBackgroundColor: hasNothingPending
              ? Colors.grey.shade300
              : _amber.withValues(alpha: 0.7),
          foregroundColor:
              hasNothingPending ? Colors.grey.shade600 : const Color(0xFF5D3A00),
          disabledForegroundColor:
              hasNothingPending ? Colors.grey.shade600 : const Color(0xFF5D3A00),
          elevation: hasNothingPending ? 0 : 4,
          shadowColor: _amber.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isSyncing
            ? const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Color(0xFF5D3A00),
                    ),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Syncing…',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.sync_rounded, size: 22),
                  SizedBox(width: 10),
                  Text(
                    'Sync Now',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────
  String _formatLastSync(DateTime now) {
    // Simulated: show a fixed offset for demo; replace with stored prefs if needed
    return '2 hours ago';
  }

  String _estimatedSeconds(int total) {
    if (total <= 5)  return '~15 seconds';
    if (total <= 15) return '~45 seconds';
    if (total <= 30) return '~90 seconds';
    return '~2 minutes';
  }
}
