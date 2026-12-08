import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../theme.dart';

/// Four large, colour-coded choices: Pass / Fail / Advisory / N/A.
/// Big touch targets matter on site, often with gloves on.
class OutcomePicker extends StatelessWidget {
  const OutcomePicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final ItemOutcome? selected;
  final ValueChanged<ItemOutcome> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in ItemOutcome.values)
          _OutcomeButton(
            outcome: o,
            selected: selected == o,
            enabled: enabled,
            scheme: scheme,
            onTap: () => onSelected(o),
          ),
      ],
    );
  }
}

class _OutcomeButton extends StatelessWidget {
  const _OutcomeButton({
    required this.outcome,
    required this.selected,
    required this.enabled,
    required this.scheme,
    required this.onTap,
  });

  final ItemOutcome outcome;
  final bool selected;
  final bool enabled;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = outcomeColor(outcome);
    final fg = selected
        ? Colors.white
        : (enabled ? scheme.onSurfaceVariant : scheme.outline);
    final iconColor = selected
        ? Colors.white
        : (enabled ? color : scheme.outline);
    return Semantics(
      button: true,
      selected: selected,
      label: outcome.label,
      child: Material(
        color: selected ? color : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? color : scheme.outlineVariant),
        ),
        child: InkWell(
          key: ValueKey('outcome-${outcome.name}'),
          customBorder: const StadiumBorder(),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(outcomeIcon(outcome), size: 16, color: iconColor),
                  const SizedBox(width: 6),
                  Text(
                    outcome.label,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
