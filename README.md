# Field Inspections: an offline-first inspection app in Flutter

Inspectors walk a site, tick through a checklist, add notes and photos, and press Submit, with or without signal. Finished inspections wait in an **outbox** on the device and reach the server when the connection allows: in order, with **exponential back-off** between retries, and with **idempotency keys** so a retried submission never creates a duplicate.

![Inspection checklist on the web build](docs/demo.png)

**Live demo:** https://hiraa001.github.io/demos/inspection-app-flutter/
(It runs fully in the browser. The "server" is a mock with adjustable latency and failure rates, so you can watch retries happen.)

## Features

- **Sites → inspections → checklist.** Four sample sites and three checklist templates (fire safety, electrical, weekly site safety), grouped into sections.
- **Four outcomes per item:** Pass, Fail, Advisory, N/A. Large colour-coded buttons; tapping the selected one clears it.
- **Notes and photos per item.** Photos come from the camera or gallery on Android, and from a file picker on the web. They are resized and stored on the device.
- **Live progress:** overall percentage, per-section counts and a tally of each outcome.
- **Submit rules:** every item must be checked, and every Fail needs a note. The Submit bar says exactly what is missing ("1 failed item needs a note").
- **Outbox screen:** each submission shows `Pending`, `Syncing`, `Synced` or `Failed`, the attempt number, a countdown to the next retry, the last error and its idempotency key. Failed entries have a Retry button; "Sync now" skips the back-off wait.
- **Simulate offline** switch, auto-sync switch, and sliders for the mock server's latency, random failures and "lost responses" (the server saves the record but the reply never arrives).
- **Server counters** in Settings: requests, records stored and duplicates prevented, so you can see idempotency working.
- Phone layout with a bottom bar, wide layout with a side rail. Light and dark themes.

## Stack

| Area | Choice |
|---|---|
| UI | Flutter 3.41, Material 3 |
| State | Riverpod 3 (`Notifier`, `Provider.family`) |
| Navigation | go_router 17 with `StatefulShellRoute` (each tab keeps its own stack) |
| Local storage | Hive CE (IndexedDB on the web, files on Android) |
| Photos | image_picker |
| Tests | flutter_test (unit + widget) |
| CI | GitHub Actions: format, analyze, test, web build |

### Why Hive CE for storage

The app has to store data **on both Android and the web** from the same code. I looked at three options:

- **Drift (SQLite)** is my usual choice on mobile, but on the web it needs a WebAssembly SQLite build and a web worker, and its storage options differ by browser. That is more setup and more ways to fail than this app needs.
- **sembast** works everywhere, but it needs a different factory per platform.
- **Hive CE** (the maintained community fork of Hive) opens the same boxes on every platform: IndexedDB in the browser, files on the device. It is fast for key/value access, which is all this app does.

The data is small documents (an inspection, an outbox entry) read by id, with no joins or queries, so a key/value store fits. Each document is saved as a JSON string, so there are no Hive type adapters and no code generation. All storage sits behind a 5-method `JsonStore` interface. Tests use an in-memory version, and moving to Drift later would only mean writing one new class.

## Architecture

```mermaid
flowchart LR
  subgraph UI["UI (widgets + go_router)"]
    S[Sites / Site] --> I[Inspection checklist]
    I --> SH[Item sheet: outcome, note, photos]
    O[Outbox]
    ST[Settings]
  end

  subgraph State["Riverpod providers"]
    IN[InspectionsNotifier]
    PR[progressProvider]
    OB[OutboxNotifier]
    SE[SettingsNotifier]
  end

  subgraph Core["Pure Dart core"]
    P[InspectionProgress.calculate]
    SY[SyncService - outbox queue]
    BO[Backoff]
  end

  subgraph Storage["Hive CE boxes"]
    DB[(inspections / outbox / photos / settings)]
  end

  API[[SubmissionApi]]
  MB[MockBackend: latency, failures, lost responses, idempotency records]

  I --> IN
  I --> PR --> P
  O --> OB --> SY
  ST --> SE
  IN -- submit --> SY
  IN --> DB
  SY --> DB
  SY --> BO
  SY --> API
  API -.implemented by.-> MB
  SY -- onSynced --> IN
```

### How a submission travels

1. **Submit.** The inspection is locked and saved. An outbox entry is written to local storage with a snapshot of the inspection and a new **idempotency key** (a UUID). This happens before any network call, so closing the app or losing signal loses nothing.
2. **Send.** `SyncService` takes due entries **oldest first** and sends each one with its key. Only one run happens at a time. If a second call arrives during a run, the queue goes round once more instead of starting a parallel run, so an entry is never sent twice at the same time.
3. **Retryable failure** (503, timeout, dropped connection): the entry goes back to `Pending` with `nextAttemptAt = now + delay`. The delay is 2 s, 4 s, 8 s and so on, never more than 60 s, with ±20% jitter so many phones don't all retry at the same moment. A timer wakes the queue when the delay ends.
4. **Permanent failure** (400 validation) or too many attempts (5): `Failed`. It waits for the user to press Retry, because sending it again would fail the same way.
5. **Lost response:** the server saved the record but the phone never got the reply. The retry carries the **same key**, the server finds it and returns the original server id, and no duplicate is created.
6. **App killed mid-request:** on the next start, entries stuck in `Syncing` go back to `Pending` and are sent again. The idempotency key makes this safe.
7. **Synced:** the inspection is marked synced with the server id.

## Project structure

```
lib/
  main.dart                    opens Hive, seeds sample data, starts the app
  src/
    app.dart                   MaterialApp.router + themes
    domain/
      models.dart              Site, InspectionTemplate, Inspection, ItemResult...
      progress.dart            InspectionProgress: counts, %, submit rules
    data/
      local_store.dart         JsonStore / BlobStore interfaces; Hive + in-memory versions
      seed.dart                synthetic sample sites, templates, inspections
    sync/
      outbox_entry.dart        OutboxEntry + SyncStatus
      backoff.dart             exponential back-off with cap and jitter
      submission_api.dart      the server contract + error types
      mock_backend.dart        fake server: latency, failures, idempotency records
      sync_service.dart        the outbox queue
    state/
      providers.dart           Riverpod providers and notifiers
      settings.dart            AppSettings + SettingsNotifier
    ui/
      router.dart              go_router routes
      app_shell.dart           bottom bar / side rail, offline banner
      theme.dart               colours, small shared widgets
      screens/                 sites, site, inspection, outbox, settings
      widgets/                 outcome picker, item sheet
test/
  sync_service_test.dart       queue, back-off, retries, idempotency, ordering
  progress_test.dart           progress and submit rules
  inspection_flow_test.dart    widget tests for the whole flow
```

## Run it

You need Flutter 3.41 or newer.

```bash
flutter pub get
flutter run -d chrome          # web
flutter run                    # a connected Android device or emulator
```

Things to try:

1. Open **Oak Lane Primary School → Electrical visual check**. It is complete, so submit it and watch it sync.
2. In **Settings**, turn on **Simulate offline**, then start and submit a new inspection. It waits in the **Outbox**. Turn offline off and it is sent.
3. Set **Random failures** to 70% and submit something. The Outbox shows the attempt count and the countdown to the next retry.
4. Set **Lost responses** to 90%. The record is saved on the first try, but the app keeps retrying. When a reply finally gets through, **Duplicates prevented** goes up and **Records stored** does not.

Build the web version the same way as the live demo:

```bash
flutter build web --release --base-href /demos/inspection-app-flutter/
```

The app uses go_router's default hash URLs (`/#/sites/...`), so deep links work on static hosting such as GitHub Pages with no server rewrite rules.

## Tests

```bash
flutter analyze
flutter test
```

28 tests:

- **Sync queue (17):** success, back-off timing (not sent early, sent when due, the delay doubles), "Sync now" skips the wait, giving up after the maximum attempts and then a manual retry, no retry on 4xx, unknown errors count as retryable, the same key on every attempt, oldest first, one failing entry does not block the others, offline then online, no double-queueing, overlapping runs never send twice, recovery after a crash, request timeout. End to end with the mock server: a lost response creates no duplicate; different submissions get different records; a bad payload is rejected as permanent.
- **Back-off (2):** doubling and the cap; jitter stays in range.
- **Progress (6):** empty, partial with counts and sections, a fail needs a note (whitespace does not count), results for removed items are ignored, an empty template, JSON round trip.
- **Widget flow (3):** the sites list; a new inspection from start to synced (Submit disabled until done, Fail opens the note sheet); offline submit, waiting in the outbox, and sync when back online.

The sync tests use a fake clock and a scripted API, so they are exact and fast. They never wait for real back-off delays; the only real wait is the 50 ms request-timeout test.

## What I'd add next

- A real HTTP `SubmissionApi` (Dio), with the key in an `Idempotency-Key` header and a server that keeps keys for 24 hours.
- Upload photos separately and resumably, linked by id, instead of keeping them only on the device.
- Background sync on Android with WorkManager, and the real network state from `connectivity_plus` next to the manual switch.
- Templates and sites downloaded from the server, with versioning so an old inspection still matches the template it was started on.
- Conflict handling if the same inspection could be edited on two devices.
- Encryption at rest for the Hive boxes (Hive CE supports AES boxes).
- Integration tests on a real device in CI.

## License

MIT. See [LICENSE](LICENSE). All sample data is made up.
