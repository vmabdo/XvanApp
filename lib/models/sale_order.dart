class SaleOrder {
  final int? id;
  final int? odooId;
  final String? mobileUuid;
  final int? partnerId;
  final double? amountTotal;
  final String? saleType; // cash or credit
  final String? invoiceType; // normal or tax
  final String? state;
  final String? syncStatus;
  final bool offlineCreated;
  final DateTime? dateOrder;
  final String? returnReason;
  final double? latitude;
  final double? longitude;

  SaleOrder({
    this.id,
    this.odooId,
    this.mobileUuid,
    this.partnerId,
    this.amountTotal,
    this.saleType,
    this.invoiceType,
    this.state,
    this.syncStatus,
    this.offlineCreated = false,
    this.dateOrder,
    this.returnReason,
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'mobile_uuid': mobileUuid,
      'partner_id': partnerId,
      'amount_total': amountTotal,
      'sale_type': saleType,
      'invoice_type': invoiceType,
      'state': state,
      'sync_status': syncStatus,
      'offline_created': offlineCreated ? 1 : 0,
      'date_order': dateOrder?.toIso8601String(),
      'return_reason': returnReason,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  factory SaleOrder.fromMap(Map<String, dynamic> map) {
    return SaleOrder(
      id: map['id'],
      odooId: map['odoo_id'],
      mobileUuid: map['mobile_uuid'],
      partnerId: map['partner_id'],
      amountTotal: map['amount_total']?.toDouble(),
      saleType: map['sale_type'],
      invoiceType: map['invoice_type'],
      state: map['state'],
      syncStatus: map['sync_status'],
      offlineCreated: map['offline_created'] == 1,
      dateOrder: map['date_order'] != null ? DateTime.parse(map['date_order']) : null,
      returnReason: map['return_reason'],
      latitude: map['latitude']?.toDouble(),
      longitude: map['longitude']?.toDouble(),
    );
  }
}
