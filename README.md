# Dead Head Cost

An offline-first expense tracker built with Flutter and Material 3. All data is
stored locally on the device — there is no account, network sync, or backend.

## Features

- **Dashboard** — monthly budget status, today/month totals, recent expenses,
  per-category breakdown and month-over-month trend.
- **Transactions** — full-text search, category filter, sort, add/edit/delete
  with confirmation, and empty/error states.
- **Reports** — period selector (This Month, Last 30 Days, This Year, All Time,
  Custom range) plus a currency selector. Reports never sum mixed currencies.
- **Categories** — add, rename and delete custom categories. Renaming/deleting
  is transactional and keeps every transaction's denormalized category
  name/icon/color/budget in sync. Transactions are reassigned, never deleted,
  when a category is removed, and the last remaining category cannot be deleted.
- **Settings** — theme (system/light/dark), default currency, monthly budget,
  category budgets, CSV export, JSON backup/restore.
- **Backup/restore** — JSON backups include transactions, categories and all app
  settings. Restores are validated up front and applied in a single SQLite
  transaction (all-or-nothing).
- **Money correctness** — amounts are stored as integer minor units (e.g. cents)
  and parsed with exact string/integer arithmetic only; no floating point is
  used for money.

## Architecture

```
lib/
  main.dart                 App shell, tabs, theme application
  models/expense.dart       Currency, Category, Expense, DateOnly, parsing/validation
  services/
    expense_repository.dart SQLite access, migrations, backups, CSV export
    budget_service.dart     Monthly + per-category budget calculations
    report_service.dart     Period totals, averages, breakdowns, trends
  screens/                  Dashboard, transactions, reports, settings, form
```

- State is kept small and explicit; screens use `FutureBuilder` against the
  repository/services.
- `ExpenseRepository` is a singleton with `resetForTest()` and
  `initDatabase(directoryPath: ...)` so tests can run against isolated temp DBs.

### Database

- Engine: `sqflite` on Android/iOS, `sqflite_common_ffi` on Linux/macOS/Windows.
- File name: `dead_head_cost.db`.
- Location: the platform application documents directory
  (`getApplicationDocumentsDirectory()`), overridable in tests.
- Schema version: 5. Migrations are idempotent (`PRAGMA table_info` checks) and
  seed default categories without overwriting custom budgets.

## Platform support

| Platform | Status |
| --- | --- |
| Linux | Supported (release build verified) |
| Android | Supported |
| macOS / Windows | Supported via FFI SQLite |
| **Web** | **Not supported** — relies on `dart:io` and `sqflite`; use a desktop/mobile build. |

## Commands

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test

# Release builds
flutter build linux --release
flutter build apk --release
```

Linux output: `build/linux/x64/release/bundle/dead_head_cost`.

## Data export / import

- CSV export and JSON backup open a native save dialog (via `file_picker`) so
  you choose the destination; restore opens a file picker for the backup.
- JSON backups are validated for shape/integrity before anything is changed.
- On startup the app opens the existing database in place; no data is migrated
  destructively or deleted automatically.

## Tests

`flutter test` covers money parsing/validation, model mapping, repository CRUD,
category operations, migrations from a legacy v1 database, backup
round-trip/validation, and core widget flows (dashboard, add expense, search,
delete, settings, reports). Run only one `flutter test` process at a time —
the repository uses a single SQLite file per test directory.
