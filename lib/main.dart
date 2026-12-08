import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';
import 'src/data/local_store.dart';
import 'src/data/seed.dart';
import 'src/state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await LocalDb.openHive();
  await SeedData.seedIfEmpty(db, DateTime.now());
  runApp(
    ProviderScope(
      overrides: [localDbProvider.overrideWithValue(db)],
      child: const InspectionApp(),
    ),
  );
}
