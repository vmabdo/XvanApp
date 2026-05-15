class VanRouteStop {
  final int? id;
  final int? routeId;
  final int? partnerId;
  final String? status; // 'pending' or 'visited'
  final String? syncStatus;

  VanRouteStop({
    this.id,
    this.routeId,
    this.partnerId,
    this.status = 'pending',
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'route_id': routeId,
      'partner_id': partnerId,
      'status': status,
      'sync_status': syncStatus,
    };
  }

  factory VanRouteStop.fromMap(Map<String, dynamic> map) {
    return VanRouteStop(
      id: map['id'],
      routeId: map['route_id'],
      partnerId: map['partner_id'],
      status: map['status'],
      syncStatus: map['sync_status'],
    );
  }
}
