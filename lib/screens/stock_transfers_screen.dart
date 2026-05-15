import 'package:flutter/material.dart';
import 'package:van_sales_app/models/product_template.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:van_sales_app/services/printer_service.dart';

// ---------------------------------------------------------------------------
// Vanguard Field colour tokens
// ---------------------------------------------------------------------------
const _kTeal = Color(0xFF00796B);
const _kBg = Color(0xFFF4F4F9);
const _kCardBg = Colors.white;


// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------
class StockTransfersScreen extends StatefulWidget {
  const StockTransfersScreen({super.key});

  @override
  State<StockTransfersScreen> createState() => _StockTransfersScreenState();
}

class _StockTransfersScreenState extends State<StockTransfersScreen> {
  // ── product data ──────────────────────────────────────────────────────────
  List<ProductTemplate> _availableProducts = [];
  ProductTemplate? _selectedProduct;
  final _searchController = TextEditingController();

  // ── qty stepper ───────────────────────────────────────────────────────────
  int _qty = 1;

  // ── cart ──────────────────────────────────────────────────────────────────
  /// Each entry: { 'product': ProductTemplate, 'name': String, 'sku': String, 'qty': int }
  final List<Map<String, dynamic>> _cartItems = [];

  // ── state flags ───────────────────────────────────────────────────────────
  bool _isLoading = true;
  bool _isProcessing = false;

  // ── lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── data ──────────────────────────────────────────────────────────────────
  Future<void> _fetchProducts() async {
    final db = await DatabaseHelper().database;
    List<Map<String, dynamic>> productMaps = [];

    try {
      productMaps = await db.query('product_product');
    } catch (_) {}

    if (productMaps.isEmpty) {
      try {
        productMaps = await db.query('product_template');
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _availableProducts =
            productMaps.map((m) => ProductTemplate.fromMap(m)).toList();
        _isLoading = false;
      });
    }
  }

  // ── add to cart ───────────────────────────────────────────────────────────
  void _addToCart() {
    if (_selectedProduct == null) {
      _showSnack('Please select a product first.', isError: true);
      return;
    }
    if (_qty <= 0) {
      _showSnack('Quantity must be at least 1.', isError: true);
      return;
    }

    final String name =
        _selectedProduct!.name ?? _selectedProduct!.defaultCode ?? 'Unknown';
    final String sku = _selectedProduct!.defaultCode ?? '-';

    // Merge with existing cart entry if product already added
    final existingIndex =
        _cartItems.indexWhere((i) => i['product_id'] == _selectedProduct!.id);

    setState(() {
      if (existingIndex >= 0) {
        _cartItems[existingIndex]['qty'] =
            (_cartItems[existingIndex]['qty'] as int) + _qty;
      } else {
        _cartItems.add({
          'product': _selectedProduct,
          'product_id': _selectedProduct!.id,
          'name': name,
          'sku': sku,
          'qty': _qty,
        });
      }
      // Reset inputs
      _selectedProduct = null;
      _searchController.clear();
      _qty = 1;
    });
  }

  // ── remove from cart ──────────────────────────────────────────────────────
  void _removeFromCart(int index) =>
      setState(() => _cartItems.removeAt(index));

  // ── submit ────────────────────────────────────────────────────────────────
  Future<void> _submitTransferRequest() async {
    if (_cartItems.isEmpty) {
      _showSnack('Add at least one product before submitting.', isError: true);
      return;
    }

    setState(() => _isProcessing = true);

    final db = await DatabaseHelper().database;
    final String uuid = DateTime.now().millisecondsSinceEpoch.toString();

    try {
      await db.transaction((txn) async {
        // 1. Insert request header
        await txn.insert('transfer_request', {
          'mobile_uuid': uuid,
          'date': DateTime.now().toIso8601String(),
          'sync_status': 'pending',
        });

        // 2. Insert request lines
        for (final item in _cartItems) {
          await txn.insert('transfer_request_line', {
            'request_mobile_uuid': uuid,
            'product_id': item['product_id'],
            'product_name': item['name'],
            'quantity': item['qty'],
            'sync_status': 'pending',
          });
        }
      });

      // 3. Optional thermal print (best-effort)
      try {
        final bool? connected = await PrinterService().isConnected();
        if (connected == true) {
          await PrinterService().printStockRequest(_cartItems);
        }
      } catch (_) {}

      if (mounted) {
        _showSnack('Transfer request submitted and pending sync');
        setState(() {
          _cartItems.clear();
          _isProcessing = false;
        });
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showSnack('Failed to submit request: $e', isError: true);
      }
    }
  }

  // ── helpers ───────────────────────────────────────────────────────────────
  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : _kTeal,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _sectionCard({required Widget child}) => Container(
        decoration: BoxDecoration(
          color: _kCardBg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: child,
      );

  // ── build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _kTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Request Stock',
          style: TextStyle(
            color: _kTeal,
            fontWeight: FontWeight.w600,
            fontSize: 17,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kTeal))
          : Column(
              children: [
                // ── scrollable content ──────────────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Page title block
                        const Text(
                          'Request Stock',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1A1A2E),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Select items to restock your vehicle from the main warehouse. '
                          'Requests are typically processed within 2 hours.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF757575),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // ── Input Card ──────────────────────────────────────
                        _sectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Searchable Autocomplete
                              _SearchField(
                                products: _availableProducts,
                                controller: _searchController,
                                onSelected: (product) {
                                  setState(() => _selectedProduct = product);
                                  FocusScope.of(context).unfocus();
                                },
                              ),
                              const SizedBox(height: 16),

                              // Quantity Stepper
                              _QtyStepper(
                                qty: _qty,
                                onDecrement: () {
                                  if (_qty > 1) setState(() => _qty--);
                                },
                                onIncrement: () => setState(() => _qty++),
                              ),
                              const SizedBox(height: 16),

                              // Add to Request button
                              SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  onPressed: _addToCart,
                                  icon: const Icon(Icons.add_circle_outline),
                                  label: const Text(
                                    'Add to Request',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _kTeal,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    elevation: 0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 28),

                        // ── Current Request header ───────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Current Request',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A1A2E),
                              ),
                            ),
                            Text(
                              '${_cartItems.length} ${_cartItems.length == 1 ? 'Item' : 'Items'}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _kTeal,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // ── Cart items list ──────────────────────────────────
                        if (_cartItems.isEmpty)
                          _EmptyCartPlaceholder()
                        else
                          ListView.separated(
                            physics: const NeverScrollableScrollPhysics(),
                            shrinkWrap: true,
                            itemCount: _cartItems.length,
                            separatorBuilder: (ctx, idx) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = _cartItems[index];
                              return _CartItemCard(
                                name: item['name'] as String,
                                sku: item['sku'] as String,
                                qty: item['qty'] as int,
                                onDelete: () => _removeFromCart(index),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),

                // ── Sticky Submit Button ────────────────────────────────────
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed:
                          (_isProcessing || _cartItems.isEmpty)
                              ? null
                              : _submitTransferRequest,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.send_rounded),
                      label: Text(
                        _isProcessing
                            ? 'Submitting...'
                            : 'Submit Transfer Request',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kTeal,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            _kTeal.withValues(alpha: 0.4),
                        disabledForegroundColor: Colors.white70,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

// =============================================================================
// Sub-widgets
// =============================================================================

/// Searchable product Autocomplete field styled in Vanguard Field gray-fill.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.products,
    required this.controller,
    required this.onSelected,
  });

  final List<ProductTemplate> products;
  final TextEditingController controller;
  final ValueChanged<ProductTemplate> onSelected;

  @override
  Widget build(BuildContext context) {
    return Autocomplete<ProductTemplate>(
      displayStringForOption: (p) =>
          p.name ?? p.defaultCode ?? 'Unknown',
      optionsBuilder: (textEditingValue) {
        if (textEditingValue.text.isEmpty) return products;
        final query = textEditingValue.text.toLowerCase();
        return products.where((p) {
          final name = (p.name ?? '').toLowerCase();
          final sku = (p.defaultCode ?? '').toLowerCase();
          return name.contains(query) || sku.contains(query);
        });
      },
      onSelected: onSelected,
      fieldViewBuilder:
          (context, textEditingController, focusNode, onFieldSubmitted) {
        // Keep external controller text in sync so we can clear it
        textEditingController.text = controller.text;
        textEditingController.addListener(() {
          controller.text = textEditingController.text;
        });
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFFEEEEEE),
            borderRadius: BorderRadius.circular(10),
          ),
          child: TextField(
            controller: textEditingController,
            focusNode: focusNode,
            style: const TextStyle(fontSize: 15, color: Color(0xFF212121)),
            decoration: InputDecoration(
              hintText: 'Search by SKU or Product Name...',
              hintStyle: const TextStyle(
                  fontSize: 14, color: Color(0xFF9E9E9E)),
              prefixIcon: const Icon(Icons.search,
                  color: Color(0xFF9E9E9E), size: 20),
              border: InputBorder.none,
              filled: false,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 14),
            ),
            onSubmitted: (_) => onFieldSubmitted(),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final product = options.elementAt(index);
                  return ListTile(
                    dense: true,
                    title: Text(
                      product.name ?? product.defaultCode ?? 'Unknown',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: product.defaultCode != null
                        ? Text(
                            'SKU: ${product.defaultCode}',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF9E9E9E)),
                          )
                        : null,
                    onTap: () => onSelected(product),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

/// ± quantity stepper matching the design image.
class _QtyStepper extends StatelessWidget {
  const _QtyStepper({
    required this.qty,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int qty;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEEEEE),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          // — button
          _StepperButton(
            icon: Icons.remove,
            onTap: onDecrement,
          ),

          // quantity display
          Expanded(
            child: Center(
              child: Text(
                '$qty',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A2E),
                ),
              ),
            ),
          ),

          // + button
          _StepperButton(
            icon: Icons.add,
            onTap: onIncrement,
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Icon(icon, color: const Color(0xFF424242), size: 22),
      ),
    );
  }
}

/// A single cart item card matching the design.
class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.name,
    required this.sku,
    required this.qty,
    required this.onDelete,
  });

  final String name;
  final String sku;
  final int qty;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Product image placeholder
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFFEEEEEE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: Color(0xFF9E9E9E),
                size: 28,
              ),
            ),
            const SizedBox(width: 12),

            // Name + SKU
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SKU: $sku',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9E9E9E),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A2E),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Qty badge + delete
            Column(
              children: [
                // Qty badge
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEEEEE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'x$qty',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF424242),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Delete button
                GestureDetector(
                  onTap: onDelete,
                  child: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                    size: 20,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder shown when the cart is empty.
class _EmptyCartPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          const Text(
            'No items added yet.',
            style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 14),
          ),
        ],
      ),
    );
  }
}
