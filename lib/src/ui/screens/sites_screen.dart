import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../state/providers.dart';
import '../theme.dart';

class SitesScreen extends ConsumerWidget {
  const SitesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final inspections = ref.watch(inspectionsProvider);
    final waiting = ref.watch(activeOutboxCountProvider);
    final open = inspections
        .where((i) => i.status == InspectionStatus.inProgress)
        .length;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Sites')),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              '$open in progress · $waiting waiting to sync',
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(height: 12),
            for (final site in catalog.sites) ...[
              _SiteCard(
                site: site,
                inspections: inspections
                    .where((i) => i.siteId == site.id)
                    .toList(),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _SiteCard extends ConsumerWidget {
  const _SiteCard({required this.site, required this.inspections});

  final Site site;
  final List<Inspection> inspections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final current = inspections
        .where((i) => i.status == InspectionStatus.inProgress)
        .firstOrNull;
    final progress = current == null
        ? null
        : ref.watch(progressProvider(current.id));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/sites/${site.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: const Icon(Icons.apartment),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      site.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${site.address} · ${site.client}',
                      style: TextStyle(color: scheme.outline),
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress.fraction,
                                minHeight: 6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('${progress.percent}%'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${inspections.length} inspection${inspections.length == 1 ? '' : 's'}',
                style: TextStyle(color: scheme.outline),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
