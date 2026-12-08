import 'package:flutter_test/flutter_test.dart';
import 'package:inspection_app/src/domain/models.dart';
import 'package:inspection_app/src/domain/progress.dart';

const template = InspectionTemplate(
  id: 't',
  name: 'T',
  description: '',
  sections: [
    ChecklistSection(
      id: 's1',
      title: 'One',
      items: [
        ChecklistItem(id: 'a', title: 'A'),
        ChecklistItem(id: 'b', title: 'B'),
      ],
    ),
    ChecklistSection(
      id: 's2',
      title: 'Two',
      items: [
        ChecklistItem(id: 'c', title: 'C'),
        ChecklistItem(id: 'd', title: 'D'),
      ],
    ),
  ],
);

Inspection inspection(Map<String, ItemResult> results) => Inspection(
  id: 'i',
  siteId: 's',
  templateId: 't',
  inspector: 'x',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  results: results,
);

void main() {
  test('nothing answered', () {
    final p = InspectionProgress.calculate(template, inspection({}));
    expect(p.answered, 0);
    expect(p.total, 4);
    expect(p.fraction, 0);
    expect(p.canSubmit, isFalse);
    expect(p.blockingReason, '4 items still to check');
  });

  test('partial progress, counts and per-section numbers', () {
    final p = InspectionProgress.calculate(
      template,
      inspection({
        'a': const ItemResult(outcome: ItemOutcome.pass),
        'b': const ItemResult(outcome: ItemOutcome.advisory),
        'c': const ItemResult(outcome: ItemOutcome.notApplicable),
        'd': const ItemResult(note: 'note only, no outcome yet'),
      }),
    );
    expect(p.answered, 3);
    expect(p.percent, 75);
    expect(p.remaining, 1);
    expect(p.blockingReason, '1 item still to check');
    expect(p.counts[ItemOutcome.pass], 1);
    expect(p.counts[ItemOutcome.advisory], 1);
    expect(p.counts[ItemOutcome.notApplicable], 1);
    expect(p.counts[ItemOutcome.fail], 0);
    expect(p.sections.map((s) => (s.answered, s.total)), [(2, 2), (1, 2)]);
    expect(p.sections.first.isComplete, isTrue);
    expect(p.sections.last.isComplete, isFalse);
  });

  test('a fail without a note blocks submit; whitespace does not count', () {
    final results = {
      'a': const ItemResult(outcome: ItemOutcome.pass),
      'b': const ItemResult(outcome: ItemOutcome.fail, note: '   '),
      'c': const ItemResult(outcome: ItemOutcome.pass),
      'd': const ItemResult(outcome: ItemOutcome.fail),
    };
    final p = InspectionProgress.calculate(template, inspection(results));
    expect(p.isComplete, isTrue);
    expect(p.canSubmit, isFalse);
    expect(p.failsWithoutNote, ['b', 'd']);
    expect(p.blockingReason, '2 failed items need a note');

    final fixed = InspectionProgress.calculate(
      template,
      inspection({
        ...results,
        'b': const ItemResult(outcome: ItemOutcome.fail, note: 'Cracked'),
        'd': const ItemResult(outcome: ItemOutcome.fail, note: 'Missing'),
      }),
    );
    expect(fixed.canSubmit, isTrue);
    expect(fixed.blockingReason, isNull);
    expect(fixed.fraction, 1);
  });

  test('results for items no longer in the template are ignored', () {
    final p = InspectionProgress.calculate(
      template,
      inspection({
        'a': const ItemResult(outcome: ItemOutcome.pass),
        'gone': const ItemResult(outcome: ItemOutcome.fail),
      }),
    );
    expect(p.answered, 1);
    expect(p.counts[ItemOutcome.fail], 0);
    expect(p.failsWithoutNote, isEmpty);
  });

  test('an empty template can never be submitted', () {
    const empty = InspectionTemplate(
      id: 'e',
      name: 'E',
      description: '',
      sections: [],
    );
    final p = InspectionProgress.calculate(empty, inspection({}));
    expect(p.fraction, 0);
    expect(p.canSubmit, isFalse);
    expect(p.blockingReason, 'This checklist has no items.');
  });

  test('inspection JSON round-trips', () {
    final i = inspection({
      'a': const ItemResult(
        outcome: ItemOutcome.fail,
        note: 'n',
        photoIds: ['p1', 'p2'],
      ),
    });
    final back = Inspection.fromJson(i.toJson());
    expect(back.resultFor('a').outcome, ItemOutcome.fail);
    expect(back.resultFor('a').photoIds, ['p1', 'p2']);
    expect(back.resultFor('missing').isAnswered, isFalse);
    expect(back.status, InspectionStatus.inProgress);
  });
}
