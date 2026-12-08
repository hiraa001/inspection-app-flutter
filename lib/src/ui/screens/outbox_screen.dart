import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../state/providers.dart';
import '../../sync/outbox_entry.dart';
import '../theme.dart';

class OutboxScreen extends ConsumerStatefulWidget {
  const OutboxScreen({super.key});

  @override
  ConsumerState<OutboxScreen> createState() => _OutboxScreenState();
}

class _OutboxScreenState extends ConsumerState<OutboxScreen> {
  bool _showAll = false;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Ticks once a second only while a back-off countdown is on screen.
  void _updateTicker(List<OutboxEntry> entries) {
    final counting = entries.any(
      (e) => e.status == SyncStatus.pending && e.nextAttemptAt != null,
    );
    if (counting && _ticker == null) {
      _ticker = Timer.periodic(
        const Duration(seconds: 1),
        (_) => mounted ? setState(() {}) : null,
      );
    } else if (!counting && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(outboxProvider);
    final settings = ref.watch(settingsProvider);
    final service = ref.watch(syncServiceProvider);
    _updateTicker(all);
    final entries = (_showAll ? all : all.where((e) => e.isActive))
        .toList()
        .reversed
        .toList();
    final active = all.where((e) => e.isActive).length;
    final failed = all.where((e) => e.status == SyncStatus.failed).length;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Outbox'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              onPressed: settings.offline || active == 0
                  ? null
                  : () => ref.read(outboxProvider.notifier).syncNow(),
              icon: service.isSyncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              label: const Text('Sync now'),
            ),
          ),
        ],
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              settings.offline
                  ? 'Offline: $active waiting. Nothing is sent until you are back online.'
                  : '$active waiting${failed > 0 ? ' · $failed need a retry' : ''}'
                        '${settings.autoSync ? ' · auto-sync on' : ' · auto-sync off'}',
              style: TextStyle(color: scheme.outline),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Unsynced')),
                ButtonSegment(value: true, label: Text('All')),
              ],
              selected: {_showAll},
              onSelectionChanged: (s) => setState(() => _showAll = s.first),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.cloud_done_outlined,
                        size: 40,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _showAll
                            ? 'Nothing has been submitted yet.'
                            : 'Everything is synced.',
                      ),
                    ],
                  ),
                ),
              ),
            for (final e in entries) ...[
              _EntryCard(entry: e, maxAttempts: service.config.maxAttempts),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends ConsumerWidget {
  const _EntryCard({required this.entry, required this.maxAttempts});

  final OutboxEntry entry;
  final int maxAttempts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final inspection = ref.watch(inspectionProvider(entry.inspectionId));
    final details = <String>[
      'Queued ${timeAgo(entry.createdAt, now)}',
      if (entry.attempts > 0) 'attempt ${entry.attempts} of $maxAttempts',
      if (entry.status == SyncStatus.pending && entry.nextAttemptAt != null)
        _nextTry(entry.nextAttemptAt!, now),
      if (entry.serverId != null) 'server id ${entry.serverId}',
    ];

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: inspection == null
            ? null
            : () => context.go(
                '/sites/${inspection.siteId}/inspections/${inspection.id}',
              ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(syncIcon(entry.status), color: syncColor(entry.status)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusChip(
                    label: entry.status.label,
                    color: syncColor(entry.status),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                details.join(' · '),
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              if (entry.lastError != null && entry.status != SyncStatus.synced)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Last error: ${entry.lastError}',
                    style: TextStyle(color: syncColor(SyncStatus.failed)),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                'Idempotency key ${entry.idempotencyKey.substring(0, 8)}...',
                style: TextStyle(
                  color: scheme.outline,
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
              if (entry.status == SyncStatus.failed)
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () =>
                        ref.read(outboxProvider.notifier).retry(entry.id),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _nextTry(DateTime at, DateTime now) {
    final s = at.difference(now).inSeconds;
    return s <= 0 ? 'retrying now' : 'next try in ${s}s';
  }
}
