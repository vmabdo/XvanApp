import 'package:flutter/material.dart';
import 'package:van_sales_app/services/database_helper.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Map<String, dynamic>> _allProducts = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  final Color _teal = const Color(0xFF00796B);
  final Color _amber = const Color(0xFFFFAB40);
  final Color _bgColor = const Color(0xFFF4F4F9);

  @override
  void initState() {
    super.initState();
    _loadInventory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInventory() async {
    setState(() {
      _isLoading = true;
    });

    final db = await DatabaseHelper().database;
    // We fetch from product_template (which acts as product_product in our local SQLite schema)
    final query = '''
      SELECT pt.name, pt.default_code, IFNULL(SUM(sq.quantity), 0) as quantity
      FROM product_template pt
      LEFT JOIN stock_quant sq ON pt.odoo_id = sq.product_id
      GROUP BY pt.id
      ORDER BY pt.name ASC
    ''';
    final results = await db.rawQuery(query);

    setState(() {
      _allProducts = results;
      _filteredProducts = results;
      _isLoading = false;
    });
  }

  void _filterProducts(String query) {
    if (query.isEmpty) {
      setState(() {
        _filteredProducts = _allProducts;
      });
    } else {
      final lowercaseQuery = query.toLowerCase();
      setState(() {
        _filteredProducts = _allProducts.where((product) {
          final name = (product['name'] as String?)?.toLowerCase() ?? '';
          final code = (product['default_code'] as String?)?.toLowerCase() ?? '';
          return name.contains(lowercaseQuery) || code.contains(lowercaseQuery);
        }).toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Total items computation
    final totalItems = _filteredProducts.length;
    // Mock capacity computation
    double sumQuantities = 0;
    for (var p in _allProducts) {
      final double q = (p['quantity'] as num?)?.toDouble() ?? 0.0;
      sumQuantities += q;
    }
    final double maxCapacity = 500.0;
    double capacityRatio = maxCapacity > 0 ? sumQuantities / maxCapacity : 0;
    if (capacityRatio > 1.0) capacityRatio = 1.0;
    final int capacityPercent = (capacityRatio * 100).toInt();

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: _bgColor,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Van Inventory',
          style: TextStyle(
            color: Color(0xFF101828),
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.sync_rounded, color: _teal),
            onPressed: _loadInventory,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: _teal))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Area
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Text(
                    'TOTAL ITEMS: $totalItems | LAST RESTOCK: OCT 25, 2023',
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),

                // Capacity Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Van Capacity',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '$capacityPercent% ',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: _teal,
                                    ),
                                  ),
                                  const TextSpan(
                                    text: 'Full',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: capacityRatio,
                            minHeight: 12,
                            backgroundColor: Colors.grey.shade200,
                            valueColor: AlwaysStoppedAnimation<Color>(_teal),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Search Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search inventory...',
                      hintStyle: TextStyle(color: Colors.grey.shade500),
                      prefixIcon: Icon(Icons.search, color: Colors.grey.shade500),
                      filled: true,
                      fillColor: Colors.grey.shade200,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onChanged: _filterProducts,
                  ),
                ),

                // Inventory List
                Expanded(
                  child: _filteredProducts.isEmpty
                      ? const Center(child: Text('No products found.'))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: _filteredProducts.length,
                          itemBuilder: (context, index) {
                            final product = _filteredProducts[index];
                            final name = product['name'] as String? ?? 'Unknown Product';
                            final code = product['default_code'] as String? ?? 'No Code';
                            final double rawQty = (product['quantity'] as num?)?.toDouble() ?? 0.0;
                            final int quantity = rawQty.toInt();

                            final isLowStock = quantity < 10;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: isLowStock
                                    ? Border.all(color: _amber, width: 2)
                                    : null,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: isLowStock
                                        ? Border(
                                            left: BorderSide(
                                              color: _amber,
                                              width: 4,
                                            ),
                                          )
                                        : null,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16.0),
                                    child: Row(
                                      children: [
                                        // Product Icon
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: isLowStock
                                                ? _amber.withValues(alpha: 0.1)
                                                : Colors.grey.shade100,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Icon(
                                            Icons.inventory_2_outlined, // In image it slightly varies, this is a generic robust icon
                                            color: isLowStock ? _amber : _teal,
                                            size: 24,
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        
                                        // Name & Details
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                code,
                                                style: const TextStyle(
                                                  color: Colors.grey,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        
                                        // Quantity Component
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              '$quantity',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 22,
                                                color: isLowStock ? _amber : Colors.black,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              isLowStock ? 'LOW QTY' : 'QTY',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: 0.5,
                                                color: isLowStock ? _amber : Colors.grey,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
