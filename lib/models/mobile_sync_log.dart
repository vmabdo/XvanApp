class MobileSyncLog {
  final int? id;
  final String? tableName;
  final String? recordUuid;
  final String? operationType;
  final String? syncStatus;
  final String? errorMessage;

  MobileSyncLog({
    this.id,
    this.tableName,
    this.recordUuid,
    this.operationType,
    this.syncStatus,
    this.errorMessage,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'table_name': tableName,
      'record_uuid': recordUuid,
      'operation_type': operationType,
      'sync_status': syncStatus,
      'error_message': errorMessage,
    };
  }

  factory MobileSyncLog.fromMap(Map<String, dynamic> map) {
    return MobileSyncLog(
      id: map['id'],
      tableName: map['table_name'],
      recordUuid: map['record_uuid'],
      operationType: map['operation_type'],
      syncStatus: map['sync_status'],
      errorMessage: map['error_message'],
    );
  }
}
