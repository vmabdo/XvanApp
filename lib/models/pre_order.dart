class PreOrder {
  final int? id;
  final String? mobileUuid;
  final int? partnerId;
  final String? requiredProductsNotes;
  final String? syncStatus;
  final DateTime? createdAt;

  PreOrder({
    this.id,
    this.mobileUuid,
    this.partnerId,
    this.requiredProductsNotes,
    this.syncStatus,
    this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'mobile_uuid': mobileUuid,
      'partner_id': partnerId,
      'required_products_notes': requiredProductsNotes,
      'sync_status': syncStatus,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  factory PreOrder.fromMap(Map<String, dynamic> map) {
    return PreOrder(
      id: map['id'],
      mobileUuid: map['mobile_uuid'],
      partnerId: map['partner_id'],
      requiredProductsNotes: map['required_products_notes'],
      syncStatus: map['sync_status'],
      createdAt: map['created_at'] != null ? DateTime.parse(map['created_at']) : null,
    );
  }
}
