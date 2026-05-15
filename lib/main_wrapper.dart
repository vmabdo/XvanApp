import 'package:flutter/material.dart';
import 'package:van_sales_app/screens/dashboard_screen.dart';
import 'package:van_sales_app/screens/route_screen.dart';
import 'package:van_sales_app/screens/inventory_screen.dart';
import 'package:van_sales_app/screens/sync_screen.dart';

class MainWrapper extends StatefulWidget {
  final int initialIndex;

  const MainWrapper({super.key, this.initialIndex = 0});

  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper> {
  int _currentIndex = 0;
  static const Color _teal = Color(0xFF00796B);

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(onNavigateTab: _onTabTapped),
          const RouteScreen(),
          const InventoryScreen(),
          const SyncScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildNavItem(Icons.grid_view_rounded, 'DASHBOARD', 0),
                _buildNavItem(Icons.route_outlined, 'MY ROUTE', 1),
                _buildNavItem(Icons.inventory_2_outlined, 'INVENTORY', 2),
                _buildNavItem(Icons.sync, 'SYNC', 3),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData icon, String label, int index) {
    final selected = _currentIndex == index;
    return GestureDetector(
      onTap: () => _onTabTapped(index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFE8F2F1) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: selected ? _teal : Colors.grey.shade500,
              size: 24,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              color: selected ? _teal : Colors.grey.shade500,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
