import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/screens/new_order_screen.dart';

class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key});

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  // ── Vanguard Field palette ───────────────────────────────────────────
  static const Color _teal  = Color(0xFF00796B);
  static const Color _amber = Color(0xFFFFAB40);
  static const Color _bg    = Color(0xFFF4F4F9);

  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> _routeStops = [];
  bool _isLoading     = true;
  int? _checkingInId; // stop ID currently being processed

  @override
  void initState() {
    super.initState();
    _fetchRouteStops();
  }

  // ── Data ─────────────────────────────────────────────────────────────
  Future<void> _fetchRouteStops() async {
    setState(() => _isLoading = true);
    final db = await _dbHelper.database;

    final results = await db.rawQuery('''
      SELECT
        vrs.id,
        vrs.route_id,
        vrs.partner_id,
        vrs.status,
        vrs.sync_status,
        rp.name   AS partner_name,
        rp.address AS partner_address,
        rp.credit_balance
      FROM van_route_stop vrs
      JOIN res_partner rp ON vrs.partner_id = rp.odoo_id
    ''');

    if (mounted) {
      setState(() {
        _routeStops = results;
        _isLoading  = false;
      });
    }
  }

  // ── Check-In (GPS preserved) ─────────────────────────────────────────
  Future<void> _checkIn(Map<String, dynamic> stop) async {
    final int stopId       = stop['id'] as int;
    final int partnerId    = stop['partner_id'] as int;
    final String custName  = stop['partner_name']?.toString() ?? 'Customer';

    setState(() => _checkingInId = stopId);

    double lat         = 0.0;
    double lng         = 0.0;
    bool   hasLocation = false;

    // ── GPS logic (DO NOT REMOVE) ────────────────────────────────────
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (serviceEnabled &&
          (permission == LocationPermission.whileInUse ||
              permission == LocationPermission.always)) {
        final Position position = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.high),
        );
        lat         = position.latitude;
        lng         = position.longitude;
        hasLocation = true;
      }
    } catch (e) {
      debugPrint('Location error: $e');
    }

    // ── Persist to SQLite ────────────────────────────────────────────
    final db = await _dbHelper.database;
    await db.update(
      'van_route_stop',
      {
        'status':      'visited',
        'sync_status': 'pending',
        'latitude':    lat,
        'longitude':   lng,
      },
      where:     'id = ?',
      whereArgs: [stopId],
    );

    if (mounted) {
      setState(() => _checkingInId = null);

      // ── GPS feedback snackbar ───────────────────────────────────
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hasLocation
                ? 'Checked in at $custName with GPS.'
                : 'Checked in without GPS. Please enable location.',
          ),
          backgroundColor: hasLocation ? _teal : Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
        ),
      );

      // ── Refresh list then navigate to New Order ──────────────────
      await _fetchRouteStops();

      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NewOrderScreen(
              partnerId:    partnerId,
              customerName: custName,
            ),
          ),
        );
        // Refresh again after returning from New Order
        _fetchRouteStops();
      }
    }
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final int remaining =
        _routeStops.where((s) => s['status'] != 'visited').length;
    final String todayDate =
        DateFormat('EEEE, MMMM d').format(DateTime.now());

    // Index of the first pending stop → "Current Stop"
    final int currentIndex =
        _routeStops.indexWhere((s) => s['status'] != 'visited');

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: _teal))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Top bar ───────────────────────────────────────
                  _buildTopBar(),

                  // ── Page header ───────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'North Sector',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF111827),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$todayDate • $remaining Stop${remaining == 1 ? '' : 's'} Remaining',
                          style: const TextStyle(
                            fontSize: 15,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Stop list ─────────────────────────────────────
                  Expanded(
                    child: _routeStops.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            itemCount: _routeStops.length,
                            itemBuilder: (context, index) {
                              final stop      = _routeStops[index];
                              final isVisited = stop['status'] == 'visited';
                              final isCurrent = index == currentIndex;

                              if (isVisited) {
                                return _buildCompletedCard(stop);
                              } else if (isCurrent) {
                                return _buildCurrentCard(stop);
                              } else {
                                return _buildFutureCard(stop);
                              }
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Top bar (Precision Navigator header) ────────────────────────────
  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.person, color: _amber, size: 20),
          ),
          const SizedBox(width: 10),
          const Text(
            'Precision Navigator',
            style: TextStyle(
              color: _teal,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _fetchRouteStops,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.sync, color: _teal, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  // ── Card: COMPLETED (visited) ────────────────────────────────────────
  Widget _buildCompletedCard(Map<String, dynamic> stop) {
    final String name    = stop['partner_name']?.toString() ?? 'Customer';
    final String address = stop['partner_address']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F0F0),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Strike-through customer name
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF9CA3AF),
                    decoration: TextDecoration.lineThrough,
                    decorationColor: Color(0xFF9CA3AF),
                  ),
                ),
                if (address.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    address,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFFADB5BD)),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: const [
                    Icon(Icons.access_time, size: 14, color: Color(0xFFADB5BD)),
                    SizedBox(width: 4),
                    Text(
                      'Completed',
                      style: TextStyle(
                          fontSize: 13, color: Color(0xFFADB5BD)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: _teal,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, color: Colors.white, size: 18),
          ),
        ],
      ),
    );
  }

  // ── Card: CURRENT stop (first pending) ──────────────────────────────
  Widget _buildCurrentCard(Map<String, dynamic> stop) {
    final int    stopId  = stop['id'] as int;
    final String name    = stop['partner_name']?.toString() ?? 'Customer';
    final String address = stop['partner_address']?.toString() ?? '';
    final bool   isBusy  = _checkingInId == stopId;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        // Amber top accent border
        border: const Border(
          top: BorderSide(color: _amber, width: 3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "CURRENT STOP" badge
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: _amber,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'CURRENT STOP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _amber,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Customer name (large)
            Text(
              name,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111827),
                letterSpacing: -0.3,
              ),
            ),

            // Address
            if (address.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined,
                      size: 15, color: Color(0xFF6B7280)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      address,
                      style: const TextStyle(
                          fontSize: 14, color: Color(0xFF6B7280)),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),

            // Check-In button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: isBusy ? null : () => _checkIn(stop),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _teal.withValues(alpha: 0.6),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: isBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Check-In',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward, size: 20),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Card: FUTURE pending stops ──────────────────────────────────────
  Widget _buildFutureCard(Map<String, dynamic> stop) {
    final String name    = stop['partner_name']?.toString() ?? 'Customer';
    final String address = stop['partner_address']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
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
          Text(
            name,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111827),
            ),
          ),
          if (address.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              address,
              style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
          ],
          const SizedBox(height: 16),
          // Outlined "View Details" button
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: () {
                // Show a preview bottom sheet with customer info
                _showStopDetails(stop);
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: _teal,
                side: const BorderSide(color: _teal, width: 1.2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'View Details',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty state ──────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.route, size: 64, color: Color(0xFFD1D5DB)),
          SizedBox(height: 16),
          Text(
            'No stops assigned for today.',
            style: TextStyle(fontSize: 16, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  // ── View Details bottom sheet ────────────────────────────────────────
  void _showStopDetails(Map<String, dynamic> stop) {
    final String name    = stop['partner_name']?.toString() ?? 'Customer';
    final String address = stop['partner_address']?.toString() ?? '—';
    final double balance = (stop['credit_balance'] as num?)?.toDouble() ?? 0.0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(name,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.location_on_outlined,
                  size: 16, color: Color(0xFF6B7280)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(address,
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF6B7280))),
              ),
            ]),
            const SizedBox(height: 12),
            Text('Credit Balance: \$${balance.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontSize: 14, color: Color(0xFF6B7280))),
            const SizedBox(height: 8),
            const Text('Status: Upcoming',
                style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
          ],
        ),
      ),
    );
  }
}
