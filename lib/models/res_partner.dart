class ResPartner {
  final int? id;
  final int? odooId;
  final String? name;
  final double? creditLimit;
  final double? creditBalance;
  final String? phone;
  final String? address;
  final bool isActive;
  final bool offlineCreated;
  final String? syncStatus;

  ResPartner({
    this.id,
    this.odooId,
    this.name,
    this.creditLimit,
    this.creditBalance,
    this.phone,
    this.address,
    this.isActive = true,
    this.offlineCreated = false,
    this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'odoo_id': odooId,
      'name': name,
      'credit_limit': creditLimit,
      'credit_balance': creditBalance,
      'phone': phone,
      'address': address,
      'is_active': isActive ? 1 : 0,
      'offline_created': offlineCreated ? 1 : 0,
      'sync_status': syncStatus,
    };
  }

  factory ResPartner.fromMap(Map<String, dynamic> map) {
    return ResPartner(
      id: map['id'],
      odooId: map['odoo_id'],
      name: map['name'],
      creditLimit: map['credit_limit']?.toDouble(),
      creditBalance: map['credit_balance']?.toDouble(),
      phone: map['phone'],
      address: map['address'],
      isActive: map['is_active'] == 1,
      offlineCreated: map['offline_created'] == 1,
      syncStatus: map['sync_status'],
    );
  }
}
