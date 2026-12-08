import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/local_store.dart';
import '../data/seed.dart';
import '../domain/models.dart';
import '../domain/progress.dart';
import '../sync/mock_backend.dart';
import '../sync/outbox_entry.dart';
import '../sync/sync_service.dart';
import 'settings.dart';

export 'settings.dart';

/// The opened local database. Overridden in main() (Hive) and in tests
/// (in memory).
final localDbProvider = Provider<LocalDb>(
  (ref) => throw UnimplementedError('localDbProvider must be overridden'),
);

/// Settings used before the user changes anything. Tests override this to
/// get a fast, reliable backend.
final defaultSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

/// The clock, so tests can control "now".
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// Reference data: sites and checklist templates.
class Catalog {
  Catalog(this.sites, this.templates);

  factory Catalog.load(LocalDb db) => Catalog(
    [for (final j in db.sites.values()) Site.fromJson(j)]
      ..sort((a, b) => a.name.compareTo(b.name)),
    {
      for (final j in db.templates.values())
        j['id'] as String: InspectionTemplate.fromJson(j),
    },
  );

  final List<Site> sites;
  final Map<String, InspectionTemplate> templates;

  Site? site(String id) => sites.where((s) => s.id == id).firstOrNull;
}

final catalogProvider = Provider<Catalog>(
  (ref) => Catalog.load(ref.watch(localDbProvider)),
);

final mockBackendProvider = Provider<MockBackend>(
  (ref) => MockBackend(
    store: ref.watch(localDbProvider).server,
    config: () => ref.read(settingsProvider).backendConfig,
  ),
);

final syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(
    store: ref.watch(localDbProvider).outbox,
    api: ref.watch(mockBackendProvider),
    isOnline: () => !ref.read(settingsProvider).offline,
    autoSync: () => ref.read(settingsProvider).autoSync,
    clock: ref.watch(clockProvider),
    onSynced: (e) => ref
        .read(inspectionsProvider.notifier)
        .markSynced(e.inspectionId, e.serverId!),
  );
  ref.onDispose(service.dispose);
  // Entries left over from the last session start sending straight away.
  Future.microtask(service.onConditionsChanged);
  return service;
});

/// The outbox entries as Riverpod state, so widgets rebuild on change.
class OutboxNotifier extends Notifier<List<OutboxEntry>> {
  @override
  List<OutboxEntry> build() {
    final service = ref.watch(syncServiceProvider);
    void listener() => state = service.entries;
    service.addListener(listener);
    ref.onDispose(() => service.removeListener(listener));
    return service.entries;
  }

  Future<void> syncNow() => ref.read(syncServiceProvider).syncNow(force: true);
  Future<void> retry(String id) => ref.read(syncServiceProvider).retry(id);
}

final outboxProvider = NotifierProvider<OutboxNotifier, List<OutboxEntry>>(
  OutboxNotifier.new,
);

final activeOutboxCountProvider = Provider<int>(
  (ref) => ref.watch(outboxProvider).where((e) => e.isActive).length,
);

/// All inspections on the device, newest first.
class InspectionsNotifier extends Notifier<List<Inspection>> {
  LocalDb get _db => ref.read(localDbProvider);
  DateTime _now() => ref.read(clockProvider)();

  @override
  List<Inspection> build() {
    final db = ref.watch(localDbProvider);
    return _sorted([
      for (final j in db.inspections.values()) Inspection.fromJson(j),
    ]);
  }

  static List<Inspection> _sorted(List<Inspection> list) =>
      list..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Inspection? byId(String id) => state.where((i) => i.id == id).firstOrNull;

  Future<void> _save(Inspection i) async {
    await _db.inspections.put(i.id, i.toJson());
    state = _sorted([...state.where((x) => x.id != i.id), i]);
  }

  Future<Inspection> create(String siteId, String templateId) async {
    final now = _now();
    final inspection = Inspection(
      id: const Uuid().v4(),
      siteId: siteId,
      templateId: templateId,
      inspector: ref.read(settingsProvider).inspector,
      createdAt: now,
      updatedAt: now,
    );
    await _save(inspection);
    return inspection;
  }

  Future<void> _edit(
    String id,
    String itemId,
    ItemResult Function(ItemResult) change,
  ) async {
    final i = byId(id);
    if (i == null || !i.isEditable) return;
    await _save(i.withResult(itemId, change(i.resultFor(itemId)), _now()));
  }

  /// Tapping the outcome that is already selected clears it.
  Future<void> setOutcome(String id, String itemId, ItemOutcome outcome) =>
      _edit(
        id,
        itemId,
        (r) => r.outcome == outcome
            ? r.copyWith(clearOutcome: true)
            : r.copyWith(outcome: outcome),
      );

  Future<void> setNote(String id, String itemId, String note) =>
      _edit(id, itemId, (r) => r.copyWith(note: note));

  Future<void> addPhoto(String id, String itemId, Uint8List bytes) async {
    final photoId = const Uuid().v4();
    await _db.photos.put(photoId, bytes);
    await _edit(
      id,
      itemId,
      (r) => r.copyWith(photoIds: [...r.photoIds, photoId]),
    );
  }

  Future<void> removePhoto(String id, String itemId, String photoId) async {
    await _edit(
      id,
      itemId,
      (r) =>
          r.copyWith(photoIds: r.photoIds.where((p) => p != photoId).toList()),
    );
    await _db.photos.delete(photoId);
  }

  Future<void> discard(String id) async {
    final i = byId(id);
    if (i == null || !i.isEditable) return;
    for (final r in i.results.values) {
      for (final p in r.photoIds) {
        await _db.photos.delete(p);
      }
    }
    await _db.inspections.delete(id);
    state = state.where((x) => x.id != id).toList();
  }

  /// Locks the inspection and puts it in the outbox. Returns false when
  /// the checklist is not ready to submit.
  Future<bool> submit(String id) async {
    final i = byId(id);
    if (i == null || !i.isEditable) return false;
    final catalog = ref.read(catalogProvider);
    final template = catalog.templates[i.templateId]!;
    if (!InspectionProgress.calculate(template, i).canSubmit) return false;

    final submitted = i.copyWith(
      status: InspectionStatus.submitted,
      submittedAt: _now(),
      updatedAt: _now(),
    );
    await _save(submitted);
    final site = catalog.site(i.siteId);
    await ref
        .read(syncServiceProvider)
        .enqueue(
          inspectionId: i.id,
          label: '${template.name} · ${site?.name ?? i.siteId}',
          // Photos travel separately in a real system; the payload carries
          // their ids so the server can match the uploads.
          payload: submitted.toJson(),
        );
    return true;
  }

  void markSynced(String id, String serverId) {
    final i = byId(id);
    if (i == null) return;
    unawaited(
      _save(i.copyWith(status: InspectionStatus.synced, serverId: serverId)),
    );
  }
}

final inspectionsProvider =
    NotifierProvider<InspectionsNotifier, List<Inspection>>(
      InspectionsNotifier.new,
    );

final inspectionProvider = Provider.family<Inspection?, String>(
  (ref, id) =>
      ref.watch(inspectionsProvider).where((i) => i.id == id).firstOrNull,
);

final progressProvider = Provider.family<InspectionProgress?, String>((
  ref,
  id,
) {
  final i = ref.watch(inspectionProvider(id));
  if (i == null) return null;
  final t = ref.watch(catalogProvider).templates[i.templateId];
  return t == null ? null : InspectionProgress.calculate(t, i);
});

/// Wipes the device and the mock server, then loads the sample data again.
Future<void> resetDemoData(WidgetRef ref) async {
  final db = ref.read(localDbProvider);
  ref.read(syncServiceProvider).dispose();
  await db.clearAll();
  await SeedData.seedIfEmpty(db, DateTime.now());
  ref.invalidate(settingsProvider);
  ref.invalidate(catalogProvider);
  ref.invalidate(mockBackendProvider);
  ref.invalidate(inspectionsProvider);
}
