import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app_shell.dart';
import 'screens/inspection_screen.dart';
import 'screens/outbox_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/site_screen.dart';
import 'screens/sites_screen.dart';

/// Routes:
///   /sites                                    all sites
///   /sites/:siteId                            one site and its inspections
///   /sites/:siteId/inspections/:inspectionId  the checklist
///   /outbox                                   unsynced work
///   /settings                                 simulation switches
///
/// A StatefulShellRoute keeps each tab's navigation stack alive, so going
/// to the Outbox and back returns you to the checklist you were on.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/sites',
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/sites'),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sites',
                builder: (_, _) => const SitesScreen(),
                routes: [
                  GoRoute(
                    path: ':siteId',
                    builder: (_, state) =>
                        SiteScreen(siteId: state.pathParameters['siteId']!),
                    routes: [
                      GoRoute(
                        path: 'inspections/:inspectionId',
                        builder: (_, state) => InspectionScreen(
                          inspectionId: state.pathParameters['inspectionId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/outbox', builder: (_, _) => const OutboxScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (_, state) =>
        Scaffold(body: Center(child: Text('Page not found: ${state.uri}'))),
  );
  ref.onDispose(router.dispose);
  return router;
});
