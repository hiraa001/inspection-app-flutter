import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sync/mock_backend.dart';
import 'providers.dart';

class AppSettings {
  const AppSettings({
    this.offline = false,
    this.autoSync = true,
    this.latencyMs = 900,
    this.failureRate = 0.25,
    this.lostResponseRate = 0.1,
    this.inspector = 'Sam Taylor',
  });

  /// "Simulate offline": the sync service behaves as if there is no network.
  final bool offline;

  /// Send the outbox automatically (on submit, when back online, and when a
  /// back-off delay ends). When off, only "Sync now" sends.
  final bool autoSync;
  final int latencyMs;
  final double failureRate;
  final double lostResponseRate;
  final String inspector;

  MockBackendConfig get backendConfig => MockBackendConfig(
    latency: Duration(milliseconds: latencyMs),
    failureRate: failureRate,
    lostResponseRate: lostResponseRate,
  );

  AppSettings copyWith({
    bool? offline,
    bool? autoSync,
    int? latencyMs,
    double? failureRate,
    double? lostResponseRate,
  }) => AppSettings(
    offline: offline ?? this.offline,
    autoSync: autoSync ?? this.autoSync,
    latencyMs: latencyMs ?? this.latencyMs,
    failureRate: failureRate ?? this.failureRate,
    lostResponseRate: lostResponseRate ?? this.lostResponseRate,
    inspector: inspector,
  );

  Map<String, dynamic> toJson() => {
    'offline': offline,
    'autoSync': autoSync,
    'latencyMs': latencyMs,
    'failureRate': failureRate,
    'lostResponseRate': lostResponseRate,
    'inspector': inspector,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    offline: j['offline'] as bool? ?? false,
    autoSync: j['autoSync'] as bool? ?? true,
    latencyMs: j['latencyMs'] as int? ?? 900,
    failureRate: (j['failureRate'] as num?)?.toDouble() ?? 0.25,
    lostResponseRate: (j['lostResponseRate'] as num?)?.toDouble() ?? 0.1,
    inspector: j['inspector'] as String? ?? 'Sam Taylor',
  );
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'app';

  @override
  AppSettings build() {
    final json = ref.watch(localDbProvider).settings.get(_key);
    return json == null
        ? ref.watch(defaultSettingsProvider)
        : AppSettings.fromJson(json);
  }

  Future<void> _set(AppSettings next) async {
    final before = state;
    state = next;
    await ref.read(localDbProvider).settings.put(_key, next.toJson());
    if (before.offline != next.offline || before.autoSync != next.autoSync) {
      ref.read(syncServiceProvider).onConditionsChanged();
    }
  }

  Future<void> setOffline(bool v) => _set(state.copyWith(offline: v));
  Future<void> setAutoSync(bool v) => _set(state.copyWith(autoSync: v));
  Future<void> setLatency(int ms) => _set(state.copyWith(latencyMs: ms));
  Future<void> setFailureRate(double r) => _set(state.copyWith(failureRate: r));
  Future<void> setLostResponseRate(double r) =>
      _set(state.copyWith(lostResponseRate: r));
}
