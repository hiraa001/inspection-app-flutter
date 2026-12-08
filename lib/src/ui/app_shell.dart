import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../state/providers.dart';

/// Navigation around the three tabs: a bottom bar on phones, a side rail
/// on wide screens. Shows an "offline" strip whenever offline is simulated.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeOutboxCountProvider);
    final offline = ref.watch(settingsProvider.select((s) => s.offline));
    final wide = MediaQuery.sizeOf(context).width >= 760;

    void go(int i) =>
        shell.goBranch(i, initialLocation: i == shell.currentIndex);

    Widget outboxIcon(IconData icon) => Badge(
      isLabelVisible: active > 0,
      label: Text('$active'),
      child: Icon(icon),
    );

    final body = Column(
      children: [
        if (offline) const _OfflineBanner(),
        Expanded(child: shell),
      ],
    );

    if (wide) {
      final scheme = Theme.of(context).colorScheme;
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: go,
              labelType: NavigationRailLabelType.all,
              backgroundColor: scheme.surface,
              leading: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                child: CircleAvatar(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: const Icon(Icons.fact_check_outlined),
                ),
              ),
              destinations: [
                const NavigationRailDestination(
                  icon: Icon(Icons.apartment_outlined),
                  selectedIcon: Icon(Icons.apartment),
                  label: Text('Sites'),
                ),
                NavigationRailDestination(
                  icon: outboxIcon(Icons.outbox_outlined),
                  selectedIcon: outboxIcon(Icons.outbox),
                  label: const Text('Outbox'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune),
                  label: Text('Settings'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.apartment_outlined),
            selectedIcon: Icon(Icons.apartment),
            label: 'Sites',
          ),
          NavigationDestination(
            icon: outboxIcon(Icons.outbox_outlined),
            selectedIcon: outboxIcon(Icons.outbox),
            label: 'Outbox',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF37474F),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.cloud_off, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Offline (simulated). Work is saved on this device and syncs when you are back online.',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            TextButton(
              onPressed: () => GoRouter.of(context).go('/settings'),
              child: const Text(
                'Change',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
