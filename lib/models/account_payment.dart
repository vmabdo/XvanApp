class AccountPayment {
  final int? id;
  final String mobileUuid;
  final int partnerId;
  final double amount;
  final DateTime paymentDate;
  final String syncStatus;

  AccountPayment({
    this.id,
    required this.mobileUuid,
    required this.partnerId,
    required this.amount,
    required this.paymentDate,
    required this.syncStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'mobile_uuid': mobileUuid,
      'partner_id': partnerId,
      'amount': amount,
      'payment_date': paymentDate.toIso8601String(),
      'sync_status': syncStatus,
    };
  }

  factory AccountPayment.fromMap(Map<String, dynamic> map) {
    return AccountPayment(
      id: map['id'],
      mobileUuid: map['mobile_uuid'],
      partnerId: map['partner_id'],
      amount: map['amount'].toDouble(),
      paymentDate: DateTime.parse(map['payment_date']),
      syncStatus: map['sync_status'],
    );
  }
}
