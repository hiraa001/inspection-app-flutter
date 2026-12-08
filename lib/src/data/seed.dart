import '../domain/models.dart';
import 'local_store.dart';

/// Synthetic sample data so the app is useful the first time it opens.
/// All names and addresses are made up.
class SeedData {
  static const sites = [
    Site(
      id: 'site-riverside',
      name: 'Riverside Apartments, Block A',
      address: '12 Wharf Road, Northbridge',
      client: 'Northbridge Living',
    ),
    Site(
      id: 'site-oaklane',
      name: 'Oak Lane Primary School',
      address: '3 Oak Lane, Eastfield',
      client: 'Eastfield Council',
    ),
    Site(
      id: 'site-harbour',
      name: 'Harbour Business Park, Unit 4',
      address: 'Unit 4, Quay Street, Porthaven',
      client: 'Porthaven Estates',
    ),
    Site(
      id: 'site-meadow',
      name: 'Meadow View Homes, Plot 12',
      address: 'Plot 12, Meadow View, Greenhill',
      client: 'Greenhill Homes',
    ),
  ];

  static const templates = [
    InspectionTemplate(
      id: 'tpl-fire',
      name: 'Fire safety walkthrough',
      description: 'Escape routes, alarms, doors and extinguishers.',
      sections: [
        ChecklistSection(
          id: 'fire-routes',
          title: 'Escape routes',
          items: [
            ChecklistItem(
              id: 'fire-routes-clear',
              title: 'Escape routes are clear of obstructions',
              hint: 'Corridors, stairs and final exits.',
            ),
            ChecklistItem(
              id: 'fire-routes-signs',
              title: 'Exit signs are visible and lit',
            ),
            ChecklistItem(
              id: 'fire-routes-lighting',
              title: 'Emergency lighting works when tested',
            ),
          ],
        ),
        ChecklistSection(
          id: 'fire-alarm',
          title: 'Alarm and detection',
          items: [
            ChecklistItem(
              id: 'fire-alarm-panel',
              title: 'Alarm panel shows no faults',
            ),
            ChecklistItem(
              id: 'fire-alarm-call',
              title: 'Call points are unobstructed',
            ),
            ChecklistItem(
              id: 'fire-alarm-detectors',
              title: 'Smoke detectors are fitted and not covered',
            ),
          ],
        ),
        ChecklistSection(
          id: 'fire-doors',
          title: 'Fire doors',
          items: [
            ChecklistItem(
              id: 'fire-doors-close',
              title: 'Doors close fully on their own',
              hint: 'Open each door fully and let it go.',
            ),
            ChecklistItem(
              id: 'fire-doors-seals',
              title: 'Intumescent seals are intact',
            ),
            ChecklistItem(
              id: 'fire-doors-propped',
              title: 'No doors are wedged or propped open',
            ),
          ],
        ),
        ChecklistSection(
          id: 'fire-ext',
          title: 'Extinguishers',
          items: [
            ChecklistItem(
              id: 'fire-ext-present',
              title: 'Extinguishers are in their marked positions',
            ),
            ChecklistItem(
              id: 'fire-ext-service',
              title: 'Service labels are in date',
            ),
          ],
        ),
      ],
    ),
    InspectionTemplate(
      id: 'tpl-electrical',
      name: 'Electrical visual check',
      description: 'A quick visual check of the installation.',
      sections: [
        ChecklistSection(
          id: 'el-board',
          title: 'Distribution board',
          items: [
            ChecklistItem(
              id: 'el-board-labels',
              title: 'Circuits are labelled',
            ),
            ChecklistItem(
              id: 'el-board-rcd',
              title: 'RCD test button trips the device',
            ),
            ChecklistItem(
              id: 'el-board-access',
              title: 'Board is accessible and not used for storage',
            ),
          ],
        ),
        ChecklistSection(
          id: 'el-acc',
          title: 'Accessories',
          items: [
            ChecklistItem(
              id: 'el-acc-damage',
              title: 'No damaged sockets or switches',
            ),
            ChecklistItem(
              id: 'el-acc-heat',
              title: 'No signs of heat or scorching',
            ),
            ChecklistItem(
              id: 'el-acc-cables',
              title: 'No exposed or trailing cables',
            ),
          ],
        ),
      ],
    ),
    InspectionTemplate(
      id: 'tpl-site',
      name: 'Weekly site safety',
      description: 'Construction site housekeeping and access.',
      sections: [
        ChecklistSection(
          id: 'ss-access',
          title: 'Access and welfare',
          items: [
            ChecklistItem(
              id: 'ss-access-signs',
              title: 'Site entrance signs are in place',
            ),
            ChecklistItem(
              id: 'ss-access-welfare',
              title: 'Welfare facilities are clean and stocked',
            ),
          ],
        ),
        ChecklistSection(
          id: 'ss-work',
          title: 'Work at height',
          items: [
            ChecklistItem(
              id: 'ss-work-scaffold',
              title: 'Scaffold tag is current',
              hint: 'Inspected in the last 7 days.',
            ),
            ChecklistItem(
              id: 'ss-work-edges',
              title: 'Open edges are protected',
            ),
            ChecklistItem(
              id: 'ss-work-ladders',
              title: 'Ladders are tied or footed',
            ),
          ],
        ),
        ChecklistSection(
          id: 'ss-house',
          title: 'Housekeeping',
          items: [
            ChecklistItem(
              id: 'ss-house-waste',
              title: 'Waste is in skips, not on walkways',
            ),
            ChecklistItem(
              id: 'ss-house-materials',
              title: 'Materials are stacked safely',
            ),
          ],
        ),
      ],
    ),
  ];

  /// Writes the sample sites, templates and a few inspections, but only
  /// when the database is empty (first launch or after "Reset demo data").
  static Future<void> seedIfEmpty(
    LocalDb db,
    DateTime now, {
    String inspector = 'Sam Taylor',
  }) async {
    if (db.sites.values().isNotEmpty) return;
    for (final s in sites) {
      await db.sites.put(s.id, s.toJson());
    }
    for (final t in templates) {
      await db.templates.put(t.id, t.toJson());
    }

    // One inspection part-way through, to show progress and outcomes.
    final demo = Inspection(
      id: 'insp-demo-fire',
      siteId: 'site-riverside',
      templateId: 'tpl-fire',
      inspector: inspector,
      createdAt: now.subtract(const Duration(hours: 2)),
      updatedAt: now.subtract(const Duration(minutes: 5)),
      results: const {
        'fire-routes-clear': ItemResult(outcome: ItemOutcome.pass),
        'fire-routes-signs': ItemResult(
          outcome: ItemOutcome.fail,
          note:
              'Exit sign above stair B is not lit. Reported to the facilities team.',
        ),
        'fire-routes-lighting': ItemResult(
          outcome: ItemOutcome.advisory,
          note:
              'Two fittings on level 2 are slow to light. Re-test next visit.',
        ),
        'fire-alarm-panel': ItemResult(outcome: ItemOutcome.pass),
        'fire-alarm-call': ItemResult(outcome: ItemOutcome.pass),
        'fire-alarm-detectors': ItemResult(outcome: ItemOutcome.pass),
        'fire-doors-close': ItemResult(outcome: ItemOutcome.pass),
        'fire-doors-seals': ItemResult(outcome: ItemOutcome.pass),
      },
    );

    // One finished but not yet submitted.
    final ready = Inspection(
      id: 'insp-demo-electrical',
      siteId: 'site-oaklane',
      templateId: 'tpl-electrical',
      inspector: inspector,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now.subtract(const Duration(hours: 20)),
      results: const {
        'el-board-labels': ItemResult(outcome: ItemOutcome.pass),
        'el-board-rcd': ItemResult(outcome: ItemOutcome.pass),
        'el-board-access': ItemResult(
          outcome: ItemOutcome.advisory,
          note: 'Cleaning trolley stored in front of the board.',
        ),
        'el-acc-damage': ItemResult(outcome: ItemOutcome.pass),
        'el-acc-heat': ItemResult(outcome: ItemOutcome.pass),
        'el-acc-cables': ItemResult(outcome: ItemOutcome.notApplicable),
      },
    );

    for (final i in [demo, ready]) {
      await db.inspections.put(i.id, i.toJson());
    }
  }
}
