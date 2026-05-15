class StockPicking {
  final int? id;
  final int? odooId;
  final String? mobileUuid;
  final String? name;
  final String? state;
  final bool repAccepted;
  final String? syncStatus;

  StockPicking({
    this.id,
    this.odooId,
    this.mobileUuid,
    this.name,
    this.state,
    this.repAccepted = false,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'mobile_uuid': mobileUuid,
      'name': name,
      'state': state,
      'rep_accepted': repAccepted ? 1 : 0,
      'sync_status': syncStatus,
    };
  }

  factory StockPicking.fromMap(Map<String, dynamic> map) {
    return StockPicking(
      id: map['id'],
      odooId: map['odoo_id'],
      mobileUuid: map['mobile_uuid'],
      name: map['name'],
      state: map['state'],
      repAccepted: map['rep_accepted'] == 1,
      syncStatus: map['sync_status'],
    );
  }
}
