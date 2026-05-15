import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';

class EndOfDayScreen extends StatefulWidget {
  const EndOfDayScreen({super.key});

  @override
  State<EndOfDayScreen> createState() => _EndOfDayScreenState();
}

class _EndOfDayScreenState extends State<EndOfDayScreen> {
  // ── Vanguard Field palette ─────────────────────────────────────────────
  static const Color _teal  = Color(0xFF00796B);
  static const Color _amber = Color(0xFFFFAB40);
  static const Color _bg    = Color(0xFFF4F4F9);

  // ── State ──────────────────────────────────────────────────────────────
  double _totalSales    = 0.0;
  double _totalCash     = 0.0;
  int    _visitedStops  = 0;
  int    _totalStops    = 0;
  int    _totalInvoices = 0;
  int    _pendingSync   = 0;   // pending sale_order records (drives status pill)
  bool   _isLoading     = true;
  bool   _isPrinting    = false;

  final NumberFormat _currency = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

  @override
  void initState() {
    super.initState();
    _fetchTotals();
  }

  // ── Data ───────────────────────────────────────────────────────────────
  Future<void> _fetchTotals() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper().database;
      final String todayPrefix = DateFormat('yyyy-MM-dd').format(DateTime.now());

      // 1. Total Sales — sum of amount_total from today's orders
      final salesResult = await db.rawQuery(
        "SELECT SUM(amount_total) as s FROM sale_order WHERE date_order LIKE ?",
        ['$todayPrefix%'],
      );
      final double sales =
          (salesResult.first['s'] as num?)?.toDouble() ?? 0.0;

      // 2. Cash Collected — sum of amount from today's payments
      final cashResult = await db.rawQuery(
        "SELECT SUM(amount) as s FROM account_payment WHERE payment_date LIKE ?",
        ['$todayPrefix%'],
      );
      final double cash =
          (cashResult.first['s'] as num?)?.toDouble() ?? 0.0;

      // 3. Visits — visited vs total from van_route_stop
      final visitedRes = await db.rawQuery(
        "SELECT COUNT(*) as c FROM van_route_stop WHERE status = 'visited'",
      );
      final totalStopsRes = await db.rawQuery(
        "SELECT COUNT(*) as c FROM van_route_stop",
      );
      final int visited = (visitedRes.first['c'] as int?) ?? 0;
      final int allStops = (totalStopsRes.first['c'] as int?) ?? 0;

      // 4. Total Invoices — count of today's orders
      final invoicesResult = await db.rawQuery(
        "SELECT COUNT(*) as c FROM sale_order WHERE date_order LIKE ?",
        ['$todayPrefix%'],
      );
      final int invoices = (invoicesResult.first['c'] as int?) ?? 0;

      // 5. Pending sync count for status pill
      final pendingRes = await db.rawQuery(
        "SELECT COUNT(*) as c FROM sale_order WHERE sync_status = 'pending'",
      );
      final int pending = Sqflite.firstIntValue(pendingRes) ?? 0;

      if (mounted) {
        setState(() {
          _totalSales    = sales;
          _totalCash     = cash;
          _visitedStops  = visited;
          _totalStops    = allStops;
          _totalInvoices = invoices;
          _pendingSync   = pending;
          _isLoading     = false;
        });
      }
    } catch (e) {
      debugPrint('EndOfDayScreen fetch error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Print action ───────────────────────────────────────────────────────
  Future<void> _printZReport() async {
    if (_isPrinting) return;
    setState(() => _isPrinting = true);

    try {
      final bool? connected = await PrinterService().isConnected();
      if (connected == true) {
        await PrinterService().printZReport(
          _totalSales,
          _totalCash,
          _visitedStops,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Text(
                    'Z-Report printed. Shift closed.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              backgroundColor: _teal,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              margin: const EdgeInsets.all(16),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.print_disabled_outlined, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Text('Printer not connected.'),
                ],
              ),
              backgroundColor: const Color(0xFFB71C1C),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              margin: const EdgeInsets.all(16),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Printing failed: $e'),
            backgroundColor: const Color(0xFFB71C1C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _teal),
            )
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Status pill
                        _buildSyncPill(),
                        const SizedBox(height: 24),

                        // Total Sales card
                        _buildSalesCard(),
                        const SizedBox(height: 14),

                        // Cash Collected card
                        _buildCashCard(),
                        const SizedBox(height: 14),

                        // Total Visits card
                        _buildVisitsCard(),
                        const SizedBox(height: 14),

                        // Total Invoices card
                        _buildInvoicesCard(),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),

                // ── Sticky Print Button ──────────────────────────────────
                _buildPrintButton(),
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
            'End of Day',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              letterSpacing: -0.4,
            ),
          ),
          Text(
            "Summary for today's route",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
      titleSpacing: 0,
    );
  }

  // ── Sync Status Pill ───────────────────────────────────────────────────
  Widget _buildSyncPill() {
    final bool allSynced = _pendingSync == 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: allSynced
            ? const Color(0xFFE8F5E9)
            : const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: allSynced
              ? const Color(0xFF4CAF50).withValues(alpha: 0.4)
              : _amber.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: allSynced ? const Color(0xFF388E3C) : _amber,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            allSynced
                ? 'All data synced'
                : 'Syncing $_pendingSync Invoice${_pendingSync == 1 ? '' : 's'}...',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: allSynced
                  ? const Color(0xFF2E7D32)
                  : const Color(0xFFE65100),
            ),
          ),
        ],
      ),
    );
  }

  // ── Total Sales Card ───────────────────────────────────────────────────
  Widget _buildSalesCard() {
    return _SummaryCard(
      label: 'TOTAL SALES',
      watermarkIcon: Icons.trending_up_rounded,
      child: Text(
        _currency.format(_totalSales),
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: Color(0xFF111827),
          letterSpacing: -1,
          height: 1.1,
        ),
      ),
    );
  }

  // ── Cash Collected Card ────────────────────────────────────────────────
  Widget _buildCashCard() {
    return _SummaryCard(
      label: 'CASH COLLECTED',
      watermarkIcon: Icons.attach_money_rounded,
      child: Text(
        _currency.format(_totalCash),
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: Color(0xFF111827),
          letterSpacing: -1,
          height: 1.1,
        ),
      ),
    );
  }

  // ── Total Visits Card ──────────────────────────────────────────────────
  Widget _buildVisitsCard() {
    return _SummaryCard(
      label: 'TOTAL VISITS',
      iconBadge: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F2F1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.location_on_rounded, color: _teal, size: 20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$_visitedStops',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              height: 1.0,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '/ $_totalStops Planned',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  // ── Total Invoices Card ────────────────────────────────────────────────
  Widget _buildInvoicesCard() {
    return _SummaryCard(
      label: 'TOTAL INVOICES',
      iconBadge: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F2F1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.receipt_long_rounded, color: _teal, size: 20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$_totalInvoices',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
              height: 1.0,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Issued Today',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  // ── Print Button ───────────────────────────────────────────────────────
  Widget _buildPrintButton() {
    return Container(
      color: _bg,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton(
          onPressed: _isPrinting ? null : _printZReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: _teal,
            disabledBackgroundColor: _teal.withValues(alpha: 0.6),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white70,
            elevation: 4,
            shadowColor: _teal.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: _isPrinting
              ? const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Printing…',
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
                    Icon(Icons.print_outlined, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Print Z-Report',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ── Reusable Summary Card ──────────────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final String  label;
  final Widget  child;
  final IconData? watermarkIcon;
  final Widget?   iconBadge;

  const _SummaryCard({
    required this.label,
    required this.child,
    this.watermarkIcon,
    this.iconBadge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Watermark background icon (top-right)
          if (watermarkIcon != null)
            Positioned(
              right: -6,
              top: -6,
              child: Icon(
                watermarkIcon,
                size: 80,
                color: Colors.grey.shade100,
              ),
            ),

          // Foreground content
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Label row (with optional icon badge)
              Row(
                children: [
                  if (iconBadge != null) ...[
                    iconBadge!,
                    const SizedBox(width: 12),
                  ],
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF9CA3AF),
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ],
      ),
    );
  }
}
