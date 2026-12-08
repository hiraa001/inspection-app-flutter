import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inspection_app/src/app.dart';
import 'package:inspection_app/src/data/local_store.dart';
import 'package:inspection_app/src/data/seed.dart';
import 'package:inspection_app/src/domain/models.dart';
import 'package:inspection_app/src/state/providers.dart';
import 'package:inspection_app/src/sync/outbox_entry.dart';

/// A fast, reliable mock server so the widget tests are deterministic.
const fastSettings = AppSettings(
  latencyMs: 0,
  failureRate: 0,
  lostResponseRate: 0,
);

Future<(ProviderContainer, LocalDb)> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final db = LocalDb.inMemory();
  await SeedData.seedIfEmpty(db, DateTime.now());
  final container = ProviderContainer(
    overrides: [
      localDbProvider.overrideWithValue(db),
      defaultSettingsProvider.overrideWithValue(fastSettings),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const InspectionApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (container, db);
}

Finder outcomeOf(String itemId, ItemOutcome o) => find.descendant(
  of: find.byKey(ValueKey('item-$itemId')),
  matching: find.byKey(ValueKey('outcome-${o.name}')),
);

void main() {
  testWidgets('sites list shows the seeded sites', (tester) async {
    await pumpApp(tester);
    expect(find.text('Sites'), findsWidgets);
    for (final s in SeedData.sites) {
      expect(find.text(s.name), findsOneWidget);
    }
  });

  testWidgets(
    'new inspection: check items, a fail needs a note, submit and sync',
    (tester) async {
      final (container, _) = await pumpApp(tester);

      await tester.tap(find.text('Meadow View Homes, Plot 12'));
      await tester.pumpAndSettle();
      expect(
        find.text('No inspections yet. Tap "New inspection" to start one.'),
        findsOneWidget,
      );

      await tester.tap(find.text('New inspection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Electrical visual check'));
      await tester.pumpAndSettle();

      expect(find.text('0 of 6 items checked'), findsOneWidget);
      expect(find.text('6 items still to check'), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Submit inspection');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      for (final id in [
        'el-board-labels',
        'el-board-rcd',
        'el-board-access',
        'el-acc-damage',
        'el-acc-heat',
      ]) {
        await tester.tap(outcomeOf(id, ItemOutcome.pass));
        await tester.pump();
      }
      expect(find.text('5 of 6 items checked'), findsOneWidget);

      // Choosing Fail opens the note sheet straight away.
      await tester.tap(outcomeOf('el-acc-cables', ItemOutcome.fail));
      await tester.pumpAndSettle();
      expect(find.text('Note (required for a fail)'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('1 failed item needs a note'), findsOneWidget);
      expect(find.text('Add a note to explain this fail'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      // Add the note.
      await tester.tap(find.byTooltip('Notes and photos').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('note-field')),
        'Extension lead across the corridor.',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('All items checked. Ready to submit.'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
      await tester.pumpAndSettle();

      // Queued, sent to the (instant) mock server and marked synced.
      final entry = container.read(outboxProvider).single;
      expect(entry.status, SyncStatus.synced);
      expect(
        find.textContaining('Synced as ${entry.serverId}'),
        findsOneWidget,
      );
      expect(
        find.text('Submit inspection'),
        findsNothing,
        reason: 'a submitted inspection is read-only',
      );
      expect(container.read(mockBackendProvider).recordCount, 1);
    },
  );

  testWidgets('offline: a submission waits in the outbox until back online', (
    tester,
  ) async {
    final (container, _) = await pumpApp(tester);
    await container.read(settingsProvider.notifier).setOffline(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline (simulated)'), findsOneWidget);

    // The seeded electrical inspection is complete and ready to submit.
    await tester.tap(find.text('Oak Lane Primary School'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Electrical visual check'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Submit inspection'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Submit'));
    await tester.pumpAndSettle();

    expect(container.read(outboxProvider).single.status, SyncStatus.pending);
    expect(find.text('Saved on this device. Waiting to sync.'), findsOneWidget);

    await tester.tap(find.text('Outbox'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Electrical visual check · Oak Lane'),
      findsOneWidget,
    );
    expect(find.text('Pending'), findsOneWidget);

    await container.read(settingsProvider.notifier).setOffline(false);
    await tester.pumpAndSettle();
    expect(container.read(outboxProvider).single.status, SyncStatus.synced);
    expect(find.text('Everything is synced.'), findsOneWidget);
  });
}
