import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// A tiny key/value store of JSON documents.
///
/// The rest of the app only sees this interface, so the storage engine can
/// be swapped (Hive on device and web, an in-memory map in tests) without
/// touching business logic.
abstract class JsonStore {
  Iterable<Map<String, dynamic>> values();
  Map<String, dynamic>? get(String id);
  Future<void> put(String id, Map<String, dynamic> value);
  Future<void> delete(String id);
  Future<void> clear();
}

/// Binary blobs (photos), kept apart from the JSON documents so listing
/// inspections never has to load image bytes.
abstract class BlobStore {
  Uint8List? get(String id);
  Future<void> put(String id, Uint8List bytes);
  Future<void> delete(String id);
  Future<void> clear();
}

/// All the local stores the app uses.
class LocalDb {
  LocalDb({
    required this.sites,
    required this.templates,
    required this.inspections,
    required this.outbox,
    required this.settings,
    required this.server,
    required this.photos,
  });

  final JsonStore sites;
  final JsonStore templates;
  final JsonStore inspections;
  final JsonStore outbox;
  final JsonStore settings;

  /// Storage for the mock backend, so its "server side" records (and
  /// therefore idempotency) survive a page reload in the demo.
  final JsonStore server;
  final BlobStore photos;

  List<JsonStore> get _jsonStores => [
    sites,
    templates,
    inspections,
    outbox,
    settings,
    server,
  ];

  Future<void> clearAll() async {
    for (final s in _jsonStores) {
      await s.clear();
    }
    await photos.clear();
  }

  /// Opens the Hive boxes. Hive CE stores data in IndexedDB on the web and
  /// in files on Android/iOS/desktop, from the same code.
  static Future<LocalDb> openHive() async {
    await Hive.initFlutter('inspection_app');
    Future<JsonStore> json(String name) async =>
        HiveJsonStore(await Hive.openBox<String>(name));
    return LocalDb(
      sites: await json('sites'),
      templates: await json('templates'),
      inspections: await json('inspections'),
      outbox: await json('outbox'),
      settings: await json('settings'),
      server: await json('mock_server'),
      photos: HiveBlobStore(await Hive.openBox<Uint8List>('photos')),
    );
  }

  /// A throwaway database for tests.
  factory LocalDb.inMemory() => LocalDb(
    sites: MemoryJsonStore(),
    templates: MemoryJsonStore(),
    inspections: MemoryJsonStore(),
    outbox: MemoryJsonStore(),
    settings: MemoryJsonStore(),
    server: MemoryJsonStore(),
    photos: MemoryBlobStore(),
  );
}

/// Values are stored as JSON strings: Hive then never has to know about the
/// model classes (no type adapters), and nested maps come back with the
/// right types.
class HiveJsonStore implements JsonStore {
  HiveJsonStore(this._box);
  final Box<String> _box;

  @override
  Iterable<Map<String, dynamic>> values() =>
      _box.values.map((v) => jsonDecode(v) as Map<String, dynamic>);

  @override
  Map<String, dynamic>? get(String id) {
    final v = _box.get(id);
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }

  @override
  Future<void> put(String id, Map<String, dynamic> value) =>
      _box.put(id, jsonEncode(value));

  @override
  Future<void> delete(String id) => _box.delete(id);

  @override
  Future<void> clear() => _box.clear();
}

class HiveBlobStore implements BlobStore {
  HiveBlobStore(this._box);
  final Box<Uint8List> _box;

  @override
  Uint8List? get(String id) => _box.get(id);

  @override
  Future<void> put(String id, Uint8List bytes) => _box.put(id, bytes);

  @override
  Future<void> delete(String id) => _box.delete(id);

  @override
  Future<void> clear() => _box.clear();
}

class MemoryJsonStore implements JsonStore {
  final Map<String, String> _data = {};

  @override
  Iterable<Map<String, dynamic>> values() =>
      _data.values.map((v) => jsonDecode(v) as Map<String, dynamic>);

  @override
  Map<String, dynamic>? get(String id) {
    final v = _data[id];
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }

  @override
  Future<void> put(String id, Map<String, dynamic> value) async =>
      _data[id] = jsonEncode(value);

  @override
  Future<void> delete(String id) async => _data.remove(id);

  @override
  Future<void> clear() async => _data.clear();
}

class MemoryBlobStore implements BlobStore {
  final Map<String, Uint8List> _data = {};

  @override
  Uint8List? get(String id) => _data[id];

  @override
  Future<void> put(String id, Uint8List bytes) async => _data[id] = bytes;

  @override
  Future<void> delete(String id) async => _data.remove(id);

  @override
  Future<void> clear() async => _data.clear();
}
