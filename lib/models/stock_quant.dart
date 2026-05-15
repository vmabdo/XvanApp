class StockQuant {
  final int? id;
  final int? odooId;
  final int? productId;
  final int? locationId;
  final double? quantity;
  final String? syncStatus;

  StockQuant({
    this.id,
    this.odooId,
    this.productId,
    this.locationId,
    this.quantity,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'product_id': productId,
      'location_id': locationId,
      'quantity': quantity,
      'sync_status': syncStatus,
    };
  }

  factory StockQuant.fromMap(Map<String, dynamic> map) {
    return StockQuant(
      id: map['id'],
      odooId: map['odoo_id'],
      productId: map['product_id'],
      locationId: map['location_id'],
      quantity: map['quantity']?.toDouble(),
      syncStatus: map['sync_status'],
    );
  }
}
