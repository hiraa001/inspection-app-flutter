import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../domain/progress.dart';
import '../../state/providers.dart';
import '../../sync/outbox_entry.dart';
import '../theme.dart';
import '../widgets/item_sheet.dart';
import '../widgets/outcome_picker.dart';

class InspectionScreen extends ConsumerWidget {
  const InspectionScreen({super.key, required this.inspectionId});

  final String inspectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inspection = ref.watch(inspectionProvider(inspectionId));
    final progress = ref.watch(progressProvider(inspectionId));
    final catalog = ref.watch(catalogProvider);
    if (inspection == null || progress == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Inspection not found')),
      );
    }
    final template = catalog.templates[inspection.templateId]!;
    final site = catalog.site(inspection.siteId);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(template.name),
            Text(
              site?.name ?? '',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
        actions: [
          if (inspection.isEditable)
            IconButton(
              tooltip: 'Discard draft',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _discard(context, ref, inspection),
            ),
        ],
      ),
      bottomNavigationBar: inspection.isEditable
          ? _SubmitBar(inspection: inspection, progress: progress)
          : null,
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _SummaryCard(inspection: inspection, progress: progress),
            const SizedBox(height: 12),
            for (final (index, section) in template.sections.indexed) ...[
              _SectionCard(
                inspection: inspection,
                section: section,
                progress: progress.sections[index],
                failsWithoutNote: progress.failsWithoutNote,
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    Inspection inspection,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard this draft?'),
        content: const Text('Its answers, notes and photos will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    context.go('/sites/${inspection.siteId}');
    await ref.read(inspectionsProvider.notifier).discard(inspection.id);
  }
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.inspection, required this.progress});

  final Inspection inspection;
  final InspectionProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final entry = ref
        .watch(outboxProvider)
        .where((e) => e.inspectionId == inspection.id)
        .lastOrNull;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: progress.fraction,
                          strokeWidth: 6,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                      Text(
                        '${progress.percent}%',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${progress.answered} of ${progress.total} items checked',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Inspector: ${inspection.inspector}',
                        style: TextStyle(color: scheme.outline),
                      ),
                    ],
                  ),
                ),
                if (entry != null)
                  StatusChip(
                    label: entry.status.label,
                    color: syncColor(entry.status),
                    icon: syncIcon(entry.status),
                  )
                else
                  StatusChip(
                    label: inspection.status.label,
                    color: scheme.primary,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in ItemOutcome.values)
                  StatusChip(
                    label: '${o.label} ${progress.counts[o]}',
                    color: outcomeColor(o),
                    icon: outcomeIcon(o),
                  ),
              ],
            ),
            if (entry != null) ...[
              const Divider(height: 28),
              _SyncLine(entry: entry),
            ],
          ],
        ),
      ),
    );
  }
}

class _SyncLine extends StatelessWidget {
  const _SyncLine({required this.entry});

  final OutboxEntry entry;

  @override
  Widget build(BuildContext context) {
    final text = switch (entry.status) {
      SyncStatus.synced =>
        'Synced as ${entry.serverId}. This inspection is now read-only.',
      SyncStatus.syncing => 'Sending to the server...',
      SyncStatus.pending =>
        entry.attempts == 0
            ? 'Saved on this device. Waiting to sync.'
            : 'Attempt ${entry.attempts} failed: ${entry.lastError}. Retrying automatically.',
      SyncStatus.failed =>
        'Sync failed: ${entry.lastError}. Retry it from the Outbox.',
    };
    return Row(
      children: [
        Icon(syncIcon(entry.status), color: syncColor(entry.status), size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
        if (entry.status != SyncStatus.synced)
          TextButton(
            onPressed: () => context.go('/outbox'),
            child: const Text('Open outbox'),
          ),
      ],
    );
  }
}

class _SectionCard extends ConsumerWidget {
  const _SectionCard({
    required this.inspection,
    required this.section,
    required this.progress,
    required this.failsWithoutNote,
  });

  final Inspection inspection;
  final ChecklistSection section;
  final SectionProgress progress;
  final List<String> failsWithoutNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    section.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
                if (progress.isComplete)
                  const Icon(
                    Icons.task_alt,
                    size: 18,
                    color: Color(0xFF2E7D32),
                  ),
                const SizedBox(width: 6),
                Text(
                  '${progress.answered}/${progress.total}',
                  style: TextStyle(color: scheme.outline),
                ),
              ],
            ),
          ),
          for (final (i, item) in section.items.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            _ItemRow(
              inspection: inspection,
              item: item,
              needsNote: failsWithoutNote.contains(item.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({
    required this.inspection,
    required this.item,
    required this.needsNote,
  });

  final Inspection inspection;
  final ChecklistItem item;
  final bool needsNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = inspection.resultFor(item.id);
    final scheme = Theme.of(context).colorScheme;
    final notifier = ref.read(inspectionsProvider.notifier);

    void openSheet() =>
        showItemSheet(context, inspectionId: inspection.id, item: item);

    return InkWell(
      key: ValueKey('item-${item.id}'),
      onTap: openSheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title),
                      if (item.hint.isNotEmpty)
                        Text(
                          item.hint,
                          style: TextStyle(color: scheme.outline, fontSize: 13),
                        ),
                    ],
                  ),
                ),
                if (result.photoIds.isNotEmpty) ...[
                  Icon(Icons.photo_outlined, size: 18, color: scheme.outline),
                  Text(
                    ' ${result.photoIds.length}',
                    style: TextStyle(color: scheme.outline),
                  ),
                ],
                IconButton(
                  tooltip: 'Notes and photos',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    result.note.isEmpty
                        ? Icons.edit_note_outlined
                        : Icons.sticky_note_2_outlined,
                  ),
                  onPressed: openSheet,
                ),
              ],
            ),
            const SizedBox(height: 6),
            OutcomePicker(
              selected: result.outcome,
              enabled: inspection.isEditable,
              onSelected: (o) async {
                await notifier.setOutcome(inspection.id, item.id, o);
                // A fail needs an explanation: open the note straight away.
                if (o == ItemOutcome.fail &&
                    result.outcome != ItemOutcome.fail &&
                    result.note.trim().isEmpty &&
                    context.mounted) {
                  openSheet();
                }
              },
            ),
            if (result.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                result.note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ],
            if (needsNote) ...[
              const SizedBox(height: 6),
              Text(
                'Add a note to explain this fail',
                style: TextStyle(
                  color: outcomeColor(ItemOutcome.fail),
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SubmitBar extends ConsumerWidget {
  const _SubmitBar({required this.inspection, required this.progress});

  final Inspection inspection;
  final InspectionProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reason = progress.blockingReason;
    final scheme = Theme.of(context).colorScheme;

    Future<void> submit() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Submit inspection?'),
          content: const Text(
            'It goes to the outbox and syncs when there is a connection. You cannot edit it afterwards.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      final done = await ref
          .read(inspectionsProvider.notifier)
          .submit(inspection.id);
      if (done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Submitted. Added to the outbox.')),
        );
      }
    }

    return Material(
      color: scheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: PageBody(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    reason ?? 'All items checked. Ready to submit.',
                    style: TextStyle(
                      color: reason == null
                          ? const Color(0xFF2E7D32)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: progress.canSubmit ? submit : null,
                  icon: const Icon(Icons.send),
                  label: const Text('Submit inspection'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
