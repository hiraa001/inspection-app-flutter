import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../state/providers.dart';
import '../theme.dart';

class SiteScreen extends ConsumerWidget {
  const SiteScreen({super.key, required this.siteId});

  final String siteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final site = catalog.site(siteId);
    if (site == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Site not found')),
      );
    }
    final inspections = ref
        .watch(inspectionsProvider)
        .where((i) => i.siteId == siteId)
        .toList();
    final scheme = Theme.of(context).colorScheme;

    Future<void> start() async {
      final template = await showDialog<InspectionTemplate>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose a checklist'),
          children: [
            for (final t in catalog.templates.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, t),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.name),
                  subtitle: Text(
                    '${t.allItems.length} items Â· ${t.description}',
                  ),
                ),
              ),
          ],
        ),
      );
      if (template == null || !context.mounted) return;
      final created = await ref
          .read(inspectionsProvider.notifier)
          .create(siteId, template.id);
      if (context.mounted) {
        context.go('/sites/$siteId/inspections/${created.id}');
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(site.name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: start,
        icon: const Icon(Icons.add),
        label: const Text('New inspection'),
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            Text(
              '${site.address} Â· ${site.client}',
              style: TextStyle(color: scheme.outline),
            ),
            const SizedBox(height: 16),
            if (inspections.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No inspections yet. Tap "New inspection" to start one.',
                  ),
                ),
              ),
            for (final i in inspections) ...[
              _InspectionTile(inspection: i),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _InspectionTile extends ConsumerWidget {
  const _InspectionTile({required this.inspection});

  final Inspection inspection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final template = ref
        .watch(catalogProvider)
        .templates[inspection.templateId];
    final progress = ref.watch(progressProvider(inspection.id));
    final color = switch (inspection.status) {
      InspectionStatus.inProgress => Theme.of(context).colorScheme.primary,
      InspectionStatus.submitted => const Color(0xFF6D6D6D),
      InspectionStatus.synced => const Color(0xFF2E7D32),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () => context.go(
          '/sites/${inspection.siteId}/inspections/${inspection.id}',
        ),
        title: Text(template?.name ?? inspection.templateId),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              StatusChip(label: inspection.status.label, color: color),
              const SizedBox(width: 10),
              if (progress != null)
                Text('${progress.answered}/${progress.total} checked'),
              if (inspection.serverId != null) ...[
                const SizedBox(width: 10),
                Text(inspection.serverId!),
              ],
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
