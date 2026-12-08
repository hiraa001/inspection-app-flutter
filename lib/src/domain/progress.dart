import 'models.dart';

/// Progress of one section of the checklist.
class SectionProgress {
  const SectionProgress({
    required this.sectionId,
    required this.title,
    required this.answered,
    required this.total,
  });

  final String sectionId;
  final String title;
  final int answered;
  final int total;

  double get fraction => total == 0 ? 0 : answered / total;
  bool get isComplete => total > 0 && answered == total;
}

/// Everything the UI needs to show how far an inspection has got and
/// whether it can be submitted. A pure function of (template, inspection),
/// so it is trivial to unit-test and never goes stale.
class InspectionProgress {
  const InspectionProgress._({
    required this.answered,
    required this.total,
    required this.counts,
    required this.failsWithoutNote,
    required this.sections,
  });

  /// Items with an outcome. Results for items that are no longer in the
  /// template are ignored.
  final int answered;
  final int total;
  final Map<ItemOutcome, int> counts;

  /// Ids of items marked "fail" that have no note yet. A fail must explain
  /// what is wrong before the inspection can be submitted.
  final List<String> failsWithoutNote;
  final List<SectionProgress> sections;

  factory InspectionProgress.calculate(
    InspectionTemplate template,
    Inspection inspection,
  ) {
    final counts = {for (final o in ItemOutcome.values) o: 0};
    final failsWithoutNote = <String>[];
    final sections = <SectionProgress>[];
    var answered = 0;
    var total = 0;

    for (final section in template.sections) {
      var sectionAnswered = 0;
      for (final item in section.items) {
        total++;
        final result = inspection.resultFor(item.id);
        final outcome = result.outcome;
        if (outcome == null) continue;
        answered++;
        sectionAnswered++;
        counts[outcome] = counts[outcome]! + 1;
        if (outcome == ItemOutcome.fail && result.note.trim().isEmpty) {
          failsWithoutNote.add(item.id);
        }
      }
      sections.add(
        SectionProgress(
          sectionId: section.id,
          title: section.title,
          answered: sectionAnswered,
          total: section.items.length,
        ),
      );
    }

    return InspectionProgress._(
      answered: answered,
      total: total,
      counts: counts,
      failsWithoutNote: failsWithoutNote,
      sections: sections,
    );
  }

  double get fraction => total == 0 ? 0 : answered / total;
  int get percent => (fraction * 100).round();
  int get remaining => total - answered;
  bool get isComplete => total > 0 && answered == total;
  bool get canSubmit => isComplete && failsWithoutNote.isEmpty;

  /// A short, human reason why Submit is disabled, or null when it is not.
  String? get blockingReason {
    if (total == 0) return 'This checklist has no items.';
    if (!isComplete) {
      return '$remaining item${remaining == 1 ? '' : 's'} still to check';
    }
    if (failsWithoutNote.isNotEmpty) {
      final n = failsWithoutNote.length;
      return '$n failed item${n == 1 ? ' needs' : 's need'} a note';
    }
    return null;
  }
}
