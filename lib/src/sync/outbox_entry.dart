enum SyncStatus {
  /// Waiting to be sent (first try, or a retry after a back-off delay).
  pending('Pending'),

  /// A request is in flight right now.
  syncing('Syncing'),

  /// The server accepted it.
  synced('Synced'),

  /// Gave up: a permanent error, or too many retries. Needs a manual retry.
  failed('Failed');

  const SyncStatus(this.label);
  final String label;
}

/// One unit of work in the outbox: "send this finished inspection".
///
/// The [idempotencyKey] is created once, when the entry is queued, and is
/// sent with every attempt. If the server already saw the key it returns
/// the first result instead of creating a second record.
class OutboxEntry {
  const OutboxEntry({
    required this.id,
    required this.inspectionId,
    required this.idempotencyKey,
    required this.label,
    required this.payload,
    required this.createdAt,
    this.status = SyncStatus.pending,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastError,
    this.serverId,
    this.syncedAt,
  });

  final String id;
  final String inspectionId;
  final String idempotencyKey;

  /// Human description for the Outbox screen.
  final String label;

  /// Snapshot of the inspection taken at submit time.
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final SyncStatus status;

  /// Attempts made since the entry was queued (or last manually retried).
  final int attempts;

  /// Earliest time of the next automatic attempt (back-off).
  final DateTime? nextAttemptAt;
  final String? lastError;
  final String? serverId;
  final DateTime? syncedAt;

  bool get isActive => status != SyncStatus.synced;

  OutboxEntry copyWith({
    SyncStatus? status,
    int? attempts,
    DateTime? nextAttemptAt,
    bool clearNextAttempt = false,
    String? lastError,
    bool clearError = false,
    String? serverId,
    DateTime? syncedAt,
  }) => OutboxEntry(
    id: id,
    inspectionId: inspectionId,
    idempotencyKey: idempotencyKey,
    label: label,
    payload: payload,
    createdAt: createdAt,
    status: status ?? this.status,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: clearNextAttempt
        ? null
        : (nextAttemptAt ?? this.nextAttemptAt),
    lastError: clearError ? null : (lastError ?? this.lastError),
    serverId: serverId ?? this.serverId,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'idempotencyKey': idempotencyKey,
    'label': label,
    'payload': payload,
    'createdAt': createdAt.toIso8601String(),
    'status': status.name,
    'attempts': attempts,
    'nextAttemptAt': nextAttemptAt?.toIso8601String(),
    'lastError': lastError,
    'serverId': serverId,
    'syncedAt': syncedAt?.toIso8601String(),
  };

  factory OutboxEntry.fromJson(Map<String, dynamic> j) => OutboxEntry(
    id: j['id'] as String,
    inspectionId: j['inspectionId'] as String,
    idempotencyKey: j['idempotencyKey'] as String,
    label: j['label'] as String,
    payload: Map<String, dynamic>.from(j['payload'] as Map),
    createdAt: DateTime.parse(j['createdAt'] as String),
    status: SyncStatus.values.byName(j['status'] as String),
    attempts: j['attempts'] as int,
    nextAttemptAt: _date(j['nextAttemptAt']),
    lastError: j['lastError'] as String?,
    serverId: j['serverId'] as String?,
    syncedAt: _date(j['syncedAt']),
  );

  static DateTime? _date(Object? v) =>
      v == null ? null : DateTime.parse(v as String);
}
