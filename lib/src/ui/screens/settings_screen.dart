import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../theme.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final backend = ref.watch(mockBackendProvider);
    // Rebuild the server numbers whenever the outbox changes.
    ref.watch(outboxProvider);
    final scheme = Theme.of(context).colorScheme;

    Widget heading(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        t,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            heading('Connection'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    key: const ValueKey('offline-switch'),
                    secondary: const Icon(Icons.cloud_off_outlined),
                    title: const Text('Simulate offline'),
                    subtitle: const Text(
                      'Keep working; submissions wait in the outbox.',
                    ),
                    value: s.offline,
                    onChanged: n.setOffline,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.sync),
                    title: const Text('Auto-sync'),
                    subtitle: const Text(
                      'Send on submit, when back online and after each back-off.',
                    ),
                    value: s.autoSync,
                    onChanged: n.setAutoSync,
                  ),
                ],
              ),
            ),
            heading('Mock server'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SliderRow(
                      label: 'Latency',
                      value: s.latencyMs.toDouble(),
                      max: 3000,
                      divisions: 30,
                      display: '${s.latencyMs} ms',
                      onChanged: (v) => n.setLatency(v.round()),
                    ),
                    _SliderRow(
                      label: 'Random failures',
                      value: s.failureRate,
                      max: 0.9,
                      divisions: 18,
                      display: '${(s.failureRate * 100).round()}%',
                      onChanged: n.setFailureRate,
                    ),
                    _SliderRow(
                      label: 'Lost responses',
                      help: 'Server saves, but the reply never arrives.',
                      value: s.lostResponseRate,
                      max: 0.9,
                      divisions: 18,
                      display: '${(s.lostResponseRate * 100).round()}%',
                      onChanged: n.setLostResponseRate,
                    ),
                  ],
                ),
              ),
            ),
            heading('What the server has seen'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 32,
                  runSpacing: 12,
                  children: [
                    _Stat(label: 'Requests', value: backend.requestCount),
                    _Stat(label: 'Records stored', value: backend.recordCount),
                    _Stat(
                      label: 'Duplicates prevented',
                      value: backend.replayCount,
                    ),
                  ],
                ),
              ),
            ),
            heading('Demo'),
            Card(
              child: ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('Reset demo data'),
                subtitle: const Text(
                  'Deletes everything on this device and loads the samples again.',
                ),
                onTap: () async {
                  await resetDemoData(ref);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Demo data reset.')),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
    this.help,
  });

  final String label;
  final String? help;
  final double value;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          Text(display, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
      if (help != null)
        Text(
          help!,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      Slider(
        value: value.clamp(0, max),
        max: max,
        divisions: divisions,
        onChanged: onChanged,
      ),
    ],
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$value', style: Theme.of(context).textTheme.headlineSmall),
      Text(
        label,
        style: TextStyle(color: Theme.of(context).colorScheme.outline),
      ),
    ],
  );
}
