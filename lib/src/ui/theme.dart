import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../sync/outbox_entry.dart';

const _seed = Color(0xFF1B5E7A);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: brightness == Brightness.light
        ? const Color(0xFFF4F6F8)
        : scheme.surface,
    cardTheme: CardThemeData(
      elevation: 0,
      color: brightness == Brightness.light
          ? Colors.white
          : scheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: brightness == Brightness.light
          ? const Color(0xFFF4F6F8)
          : scheme.surface,
      scrolledUnderElevation: 0,
    ),
  );
}

/// Colours for outcomes: the same in light and dark mode so a "fail"
/// always looks like a fail.
Color outcomeColor(ItemOutcome o) => switch (o) {
  ItemOutcome.pass => const Color(0xFF2E7D32),
  ItemOutcome.fail => const Color(0xFFC62828),
  ItemOutcome.advisory => const Color(0xFFB26A00),
  ItemOutcome.notApplicable => const Color(0xFF607D8B),
};

IconData outcomeIcon(ItemOutcome o) => switch (o) {
  ItemOutcome.pass => Icons.check_circle,
  ItemOutcome.fail => Icons.cancel,
  ItemOutcome.advisory => Icons.error,
  ItemOutcome.notApplicable => Icons.remove_circle,
};

Color syncColor(SyncStatus s) => switch (s) {
  SyncStatus.pending => const Color(0xFF6D6D6D),
  SyncStatus.syncing => const Color(0xFF1565C0),
  SyncStatus.synced => const Color(0xFF2E7D32),
  SyncStatus.failed => const Color(0xFFC62828),
};

IconData syncIcon(SyncStatus s) => switch (s) {
  SyncStatus.pending => Icons.schedule,
  SyncStatus.syncing => Icons.sync,
  SyncStatus.synced => Icons.cloud_done,
  SyncStatus.failed => Icons.sync_problem,
};

/// Centres page content and caps its width, so the app looks right on a
/// phone and in a wide browser window.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 860});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

String timeAgo(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}
