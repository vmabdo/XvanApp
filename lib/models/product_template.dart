class ProductTemplate {
  final int? id;
  final int? odooId;
  final String? name;
  final String? defaultCode;
  final double? listPrice;
  final String? syncStatus;

  ProductTemplate({
    this.id,
    this.odooId,
    this.name,
    this.defaultCode,
    this.listPrice,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'name': name,
      'default_code': defaultCode,
      'list_price': listPrice,
      'sync_status': syncStatus,
    };
  }

  factory ProductTemplate.fromMap(Map<String, dynamic> map) {
    return ProductTemplate(
      id: map['id'],
      odooId: map['odoo_id'],
      name: map['name'],
      defaultCode: map['default_code'],
      listPrice: map['list_price']?.toDouble(),
      syncStatus: map['sync_status'],
    );
  }
}
