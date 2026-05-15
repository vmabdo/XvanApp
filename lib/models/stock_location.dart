class StockLocation {
  final int? id;
  final int? odooId;
  final String? name;
  final String? completeName;
  final String? usage;
  final String? syncStatus;

  StockLocation({
    this.id,
    this.odooId,
    this.name,
    this.completeName,
    this.usage,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'name': name,
      'complete_name': completeName,
      'usage': usage,
      'sync_status': syncStatus,
    };
  }

  factory StockLocation.fromMap(Map<String, dynamic> map) {
    return StockLocation(
      id: map['id'],
      odooId: map['odoo_id'],
      name: map['name'],
      completeName: map['complete_name'],
      usage: map['usage'],
      syncStatus: map['sync_status'],
    );
  }
}
