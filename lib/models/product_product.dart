class ProductProduct {
  final int? id;
  final int? odooId;
  final String? defaultCode;
  final double? listPrice;
  final String? syncStatus;

  ProductProduct({
    this.id,
    this.odooId,
    this.defaultCode,
    this.listPrice,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'default_code': defaultCode,
      'list_price': listPrice,
      'sync_status': syncStatus,
    };
  }

  factory ProductProduct.fromMap(Map<String, dynamic> map) {
    return ProductProduct(
      id: map['id'],
      odooId: map['odoo_id'],
      defaultCode: map['default_code'],
      listPrice: map['list_price']?.toDouble(),
      syncStatus: map['sync_status'],
    );
  }
}
