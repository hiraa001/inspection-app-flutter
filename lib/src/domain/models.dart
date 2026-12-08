/// Plain, immutable domain models with hand-written JSON mapping.
///
/// No code generation on purpose: the models are small, and keeping them
/// free of build_runner keeps the project quick to clone and build.
library;

/// The result an inspector records for one checklist item.
enum ItemOutcome {
  pass('Pass'),
  fail('Fail'),
  advisory('Advisory'),
  notApplicable('N/A');

  const ItemOutcome(this.label);
  final String label;

  static ItemOutcome? fromName(String? name) =>
      name == null ? null : ItemOutcome.values.byName(name);
}

class Site {
  const Site({
    required this.id,
    required this.name,
    required this.address,
    required this.client,
  });

  final String id;
  final String name;
  final String address;
  final String client;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'client': client,
  };

  factory Site.fromJson(Map<String, dynamic> j) => Site(
    id: j['id'] as String,
    name: j['name'] as String,
    address: j['address'] as String,
    client: j['client'] as String,
  );
}

class ChecklistItem {
  const ChecklistItem({required this.id, required this.title, this.hint = ''});

  final String id;
  final String title;
  final String hint;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'hint': hint};

  factory ChecklistItem.fromJson(Map<String, dynamic> j) => ChecklistItem(
    id: j['id'] as String,
    title: j['title'] as String,
    hint: (j['hint'] as String?) ?? '',
  );
}

class ChecklistSection {
  const ChecklistSection({
    required this.id,
    required this.title,
    required this.items,
  });

  final String id;
  final String title;
  final List<ChecklistItem> items;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'items': [for (final i in items) i.toJson()],
  };

  factory ChecklistSection.fromJson(Map<String, dynamic> j) => ChecklistSection(
    id: j['id'] as String,
    title: j['title'] as String,
    items: [
      for (final i in j['items'] as List)
        ChecklistItem.fromJson(Map<String, dynamic>.from(i as Map)),
    ],
  );
}

/// A reusable checklist, e.g. "Fire safety walkthrough".
class InspectionTemplate {
  const InspectionTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.sections,
  });

  final String id;
  final String name;
  final String description;
  final List<ChecklistSection> sections;

  Iterable<ChecklistItem> get allItems => sections.expand((s) => s.items);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'sections': [for (final s in sections) s.toJson()],
  };

  factory InspectionTemplate.fromJson(Map<String, dynamic> j) =>
      InspectionTemplate(
        id: j['id'] as String,
        name: j['name'] as String,
        description: (j['description'] as String?) ?? '',
        sections: [
          for (final s in j['sections'] as List)
            ChecklistSection.fromJson(Map<String, dynamic>.from(s as Map)),
        ],
      );
}

/// What the inspector recorded against one checklist item.
class ItemResult {
  const ItemResult({this.outcome, this.note = '', this.photoIds = const []});

  final ItemOutcome? outcome;
  final String note;
  final List<String> photoIds;

  bool get isAnswered => outcome != null;

  ItemResult copyWith({
    ItemOutcome? outcome,
    bool clearOutcome = false,
    String? note,
    List<String>? photoIds,
  }) => ItemResult(
    outcome: clearOutcome ? null : (outcome ?? this.outcome),
    note: note ?? this.note,
    photoIds: photoIds ?? this.photoIds,
  );

  Map<String, dynamic> toJson() => {
    'outcome': outcome?.name,
    'note': note,
    'photoIds': photoIds,
  };

  factory ItemResult.fromJson(Map<String, dynamic> j) => ItemResult(
    outcome: ItemOutcome.fromName(j['outcome'] as String?),
    note: (j['note'] as String?) ?? '',
    photoIds: [for (final p in (j['photoIds'] as List? ?? [])) p as String],
  );
}

enum InspectionStatus {
  /// Being filled in on the device. Editable.
  inProgress('In progress'),

  /// Finished by the inspector and waiting in the outbox. Read-only.
  submitted('Waiting to sync'),

  /// Accepted by the server.
  synced('Synced');

  const InspectionStatus(this.label);
  final String label;
}

class Inspection {
  const Inspection({
    required this.id,
    required this.siteId,
    required this.templateId,
    required this.inspector,
    required this.createdAt,
    required this.updatedAt,
    this.results = const {},
    this.status = InspectionStatus.inProgress,
    this.submittedAt,
    this.serverId,
  });

  final String id;
  final String siteId;
  final String templateId;
  final String inspector;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Keyed by [ChecklistItem.id]. Items not in the map are unanswered.
  final Map<String, ItemResult> results;
  final InspectionStatus status;
  final DateTime? submittedAt;
  final String? serverId;

  bool get isEditable => status == InspectionStatus.inProgress;

  ItemResult resultFor(String itemId) => results[itemId] ?? const ItemResult();

  Inspection copyWith({
    Map<String, ItemResult>? results,
    InspectionStatus? status,
    DateTime? updatedAt,
    DateTime? submittedAt,
    String? serverId,
  }) => Inspection(
    id: id,
    siteId: siteId,
    templateId: templateId,
    inspector: inspector,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    results: results ?? this.results,
    status: status ?? this.status,
    submittedAt: submittedAt ?? this.submittedAt,
    serverId: serverId ?? this.serverId,
  );

  Inspection withResult(String itemId, ItemResult result, DateTime now) =>
      copyWith(results: {...results, itemId: result}, updatedAt: now);

  Map<String, dynamic> toJson() => {
    'id': id,
    'siteId': siteId,
    'templateId': templateId,
    'inspector': inspector,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'results': {for (final e in results.entries) e.key: e.value.toJson()},
    'status': status.name,
    'submittedAt': submittedAt?.toIso8601String(),
    'serverId': serverId,
  };

  factory Inspection.fromJson(Map<String, dynamic> j) => Inspection(
    id: j['id'] as String,
    siteId: j['siteId'] as String,
    templateId: j['templateId'] as String,
    inspector: (j['inspector'] as String?) ?? '',
    createdAt: DateTime.parse(j['createdAt'] as String),
    updatedAt: DateTime.parse(j['updatedAt'] as String),
    results: {
      for (final e in Map<String, dynamic>.from(j['results'] as Map).entries)
        e.key: ItemResult.fromJson(Map<String, dynamic>.from(e.value as Map)),
    },
    status: InspectionStatus.values.byName(j['status'] as String),
    submittedAt: j['submittedAt'] == null
        ? null
        : DateTime.parse(j['submittedAt'] as String),
    serverId: j['serverId'] as String?,
  );
}
