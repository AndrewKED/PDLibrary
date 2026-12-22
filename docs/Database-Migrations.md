# Database migration system (design)

Status: **SQLite runner implemented** (`E:\Delphi\DUnits12\DBMigration_Ops.pas`, `source\Migrations.pas`); MySQL dialect and tests not yet done. The SQLite runner is complete and no longer on the wishlist; the MySQL dialect and tests are listed under housekeeping in [Wishlist.md](Wishlist.md).

Last updated: 2026-12-19

## Problem

`TDataModule1.CreateTables` (`source\Data.pas`) runs a block of `CREATE TABLE IF NOT EXISTS` statements on every start, against the SQLite file `content.db` in the public folder (FireDAC, `DriverID=SQLite`, `ForeignKeys=True`).

- **No upgrades.** `IF NOT EXISTS` skips tables that already exist, so a column added later never reaches an existing database.
- **No schema version.** Nothing records which schema a database has, so the program cannot tell that an upgrade is needed, or that the file came from a newer build.
- **No safety net.** There is no backup before a schema change and no rollback if one fails part-way.

The same need exists in another (MySQL) project, which currently uses Alembic for schema changes. Alembic has to be run separately from the Delphi application. The aim is one runner that both projects use, with upgrades applied automatically when the application starts.

## Why a home-grown runner

Entity Framework (.NET) and Alembic (Python) are tied to their own runtimes. Delphi has no well-maintained equivalent, and FireDAC has no migration feature. Both projects already use plain SQL through FireDAC, so a small shared runner gives the same result without a new dependency or a separate tool.

## Shape: a shared unit plus per-project migrations

| Part | Where | Contents |
|------|-------|----------|
| Runner | `E:\Delphi\DUnits12\DBMigration_Ops.pas` (new) | Migration list, runner, history table, backups, database dialects. Knows nothing about any one project. |
| Migrations | Each project, e.g. `source\Migrations.pas` in SeePDF | The project's numbered migrations, registered with the runner. |
| Call site | Each project's data module | Calls the runner after connecting, before anything else uses the database. |

In SeePDF, `TDataModule1.DataModuleCreate` becomes `Connect` followed by the runner, and `CreateTables` is removed.

### Registering migrations

The project builds a list of steps and passes it, with the open `TFDConnection`, to the runner. Each step has an id (1, 2, 3 ...), a short name, and one of:

- **SQL text:** one or more statements, run with FireDAC's `TFDScript` (`FireDAC.Comp.Script`), which handles multi-statement scripts. This covers most migrations.
- **SQL resource:** the same, but the script is an embedded `.sql` resource (e.g. `0002_add_set_colour.sql`). Useful for long scripts that are easier to read and diff as real SQL files.
- **Code step:** a Pascal procedure that receives the connection, for data conversions that SQL alone cannot do. Flag these with `//!!` for review.

A step may also be limited to one dialect (SQLite or MySQL) where the SQL differs, though in practice each project uses only one database.

Rules:

- Never edit a migration once released. Add a new one.
- Ids are consecutive and gap-free. The runner checks this at start-up and refuses a malformed list (a programming error, caught on the first test run).
- Use parameterised SQL for any data values in code steps.

## Version tracking

Both are kept, as agreed:

### `schema_migrations` table (the record of truth)

| Column | Meaning |
|--------|---------|
| `id` | Migration id (primary key) |
| `name` | Migration name |
| `appliedAt` | Date and time applied (UTC, ISO 8601 text) |
| `checksum` | SHA-256 of the step's SQL (`System.Hash`); for code steps, of the id and name |
| `appVersion` | Version of the application that applied it |
| `durationMs` | How long it took |

- This works on both SQLite and MySQL, so it is what the shared runner relies on.
- On start-up the runner compares each applied row's checksum with the step in the code. A mismatch means a released migration was edited, which is reported as a warning (development builds can make it an error).
- Adopted baselines (see below) are recorded with a note in `name`, e.g. `baseline (adopted)`.

### `PRAGMA user_version` (SQLite only)

- Kept equal to the highest applied id, inside the same transaction as the migration.
- A quick check that external tools (DB Browser for SQLite, the `sqlite3` shell) can see without knowing about `schema_migrations`.
- If the two ever disagree, `schema_migrations` wins and `user_version` is corrected, with a log entry.

MySQL has no equivalent, so the MySQL dialect uses `schema_migrations` alone.

## Baseline: migration 1

Migration 1 is the **current schema exactly as `CreateTables` creates it**, including `linking.defaultAudio`: `scores`, `audio`, `linking`, `audio_page_turns`, `audio_page_turn_points`, `sets`, `set_items`, and their indexes.

- **Empty database:** migration 1 runs normally.
- **Existing database, no `schema_migrations` table, tables already present:** the database is **adopted**:
  1. Check that each baseline table exists, and that each has the baseline columns (`PRAGMA table_info`).
  2. If everything matches, record migration 1 as applied (`baseline (adopted)`) without running it, and set `user_version = 1`.
  3. If something is missing, stop with a clear message listing what is missing, rather than guess. (The three SeePDF PCs already have `linking.defaultAudio`, since the program depends on it, so this is not expected.)
- New changes start at migration 2.

### Adopting an Alembic database (MySQL project)

The MySQL project's database already has Alembic's `alembic_version` table (one row: the current revision id). The project supplies a mapping from its final Alembic revision to a migration id:

- If `schema_migrations` is missing and `alembic_version` holds the mapped revision, the runner records migrations 1 to *N* as adopted and leaves `alembic_version` in place (harmless, and useful as a record).
- If `alembic_version` holds a different revision, the runner stops and reports it: the database needs to be brought up to that last Alembic revision first, once, with Alembic.

After that, Alembic is retired for that project and all changes are Delphi migrations.

## Runner

On start-up, after connecting:

1. Validate the step list (consecutive ids, no duplicates).
2. Take a lock so that two copies of the program cannot migrate at once (MySQL: `GET_LOCK`; SQLite: not implemented, since SeePDF already allows only one running copy, and each migration's write transaction blocks other writers).
3. Create `schema_migrations` if missing, adopting an existing database as above.
4. Read the applied ids. If the database has an id **higher** than any step the program knows, stop: an older build must not touch a newer database. The message names the unknown migrations, so it is clear which newer version created them.
5. If nothing is pending, finish (the common case, costing one small query).
6. If migrations are pending, **back up first** (see below).
7. Apply each pending step in order. After each, insert its `schema_migrations` row (and on SQLite set `user_version`).
8. On any failure: roll back (where possible), report which migration failed and the database error, point to the backup, and stop. The application must not continue on a half-upgraded database.

The runner reports through a callback (status text for a splash or log), so it has no UI of its own and suits both FMX and VCL programs.

## Backups

- Written to the **same folder as the database**.
- SQLite: `content.db` is copied with `VACUUM INTO 'content.db.v<N>-<yyyymmdd-hhnnss>.bak'`, where *N* is the version before the upgrade. `VACUUM INTO` gives a consistent copy even while the connection is open.
- MySQL: there is no in-database file copy. The project supplies a backup callback (e.g. run `mysqldump` to the configured folder). If none is supplied, the runner asks for confirmation before proceeding, unless configured not to.
- Backups are only made when migrations are pending, so they are rare.
- Keep the last few (proposed default: 5, a parameter of the runner); older migration backups in that folder are deleted after a successful upgrade.

These are separate from the user's `.pdlbak` full backups ([Import-Export.md](Import-Export.md#full-backup-and-restore)).

## Transactions: SQLite and MySQL differ

- **SQLite:** DDL is transactional. Each migration, its `schema_migrations` row and `user_version` change are committed together or not at all.
- **MySQL:** most DDL (`CREATE`, `ALTER`, `DROP`) commits implicitly, so a migration that fails part-way **cannot be rolled back**. Mitigations:
  - keep each MySQL migration small (ideally one DDL statement);
  - the `schema_migrations` row is written only after the step succeeds, so a failed step is retried next time and must therefore be written to be safely re-runnable where possible (`IF NOT EXISTS` / `IF EXISTS`);
  - the pre-upgrade backup is the real safety net.

## SQLite specifics

- `ALTER TABLE ... ADD COLUMN` works directly.
- `RENAME COLUMN` (SQLite 3.25+) and `DROP COLUMN` (SQLite 3.35+) work for simple cases. `DROP COLUMN` fails if the column is indexed, part of a key or constraint, or used in a foreign key. Check the bundled version with `SELECT sqlite_version()`.
- Anything else (retyping a column, changing a constraint or foreign key) needs a table rebuild: create the new table, copy the rows, drop the old one, rename, recreate indexes.
- The schema uses `ON DELETE RESTRICT` and `CASCADE`. A rebuild must run with `PRAGMA foreign_keys = OFF`, which cannot be changed inside a transaction. The runner therefore lets a step declare that it needs foreign keys off: the runner turns them off before the transaction, runs `PRAGMA foreign_key_check` before committing (any violation rolls back), and turns them back on afterwards.
- Keep `PRAGMA foreign_keys` on for normal operation.

## Tests

A small DUnitX test project for `DBMigration_Ops`, using in-memory SQLite databases:

- empty database migrates to the latest version;
- an existing (pre-runner) database is adopted, and a database missing a baseline column is refused;
- a failing step rolls back and leaves the version unchanged;
- a database newer than the program is refused;
- an edited migration is detected by its checksum;
- the resulting schema (`sqlite_master`) matches a database built from the baseline plus all migrations.

Each project can add a test that builds its database at each released version and migrates it forward.

## Optional extras

- A function that dumps the current schema to a text file, so each migration shows as a readable diff in git.
- Down-migrations are deliberately **not** planned. For desktop applications, backup-then-forward is safer and much less work.

## Using the runner

```pascal
migrator := TDBMigrator.Create(connection);
try
  migrator.AppVersion := GetApplicationVersion(True);
  migrator.AddSQL(1, 'baseline', ['CREATE TABLE ...', 'CREATE INDEX ...']);
  migrator.AddSQL(2, 'add set colour', ['ALTER TABLE sets ADD COLUMN colour TEXT']);
  migrator.AddBaselineTable('sets', ['id', 'name', 'notes']);   // for adoption
  migrator.Run;   // raises EMigrationError on failure
finally
  migrator.Free;
end;
```

- `AddSQL(id, name, statements, foreignKeysOff)`: statements run one at a time, exactly as written (FireDAC parameter/macro processing is off).
- `AddResource(id, name, resourceName, foreignKeysOff)`: an embedded UTF-8 `.sql` script (RCDATA), run with `TFDScript`.
- `AddCode(id, name, proc, foreignKeysOff)`: a Pascal procedure; it must not commit or roll back.
- Properties: `AppVersion`, `BaselineId` (default 1), `BackupsToKeep` (default 5; 0 keeps all), `StrictChecksums` (default False: an edited migration is logged, not refused), `OnLog`, `LastBackupFile`.

### Adding a SeePDF migration

In `source\Migrations.pas`, add `AddMigration002` (copying the style of `AddMigration001`) and call it from `RegisterMigrations`. Never change migration 1.

## Implementation steps

1. ~~Create `DBMigration_Ops.pas` in DUnits12: step list, runner, `schema_migrations`, SQLite dialect (with `user_version` and `VACUUM INTO` backup), adoption check, callback for progress.~~ Done.
2. ~~Create `source\Migrations.pas` in SeePDF with migration 1 (the current `CreateTables` SQL, unchanged).~~ Done.
3. ~~In `Data.pas`, replace the `CreateTables` call with the runner; remove `CreateTables`.~~ Done: `DataModuleCreate` calls `UpgradeDatabase`, which shows the reason and stops the program if the upgrade fails.
4. Test on a copy of each PC's `content.db` (adoption), and on a fresh database.
5. DUnitX tests for `DBMigration_Ops`.
6. Later: MySQL dialect, Alembic adoption, and the MySQL project's switch-over.

## Decided

- The runner is a reusable unit in DUnits12, shared with the MySQL project; migrations run automatically when the application starts.
- Both a `schema_migrations` table and (SQLite) `PRAGMA user_version` are kept; `schema_migrations` is the record of truth.
- Migration 1 is the current schema, including `linking.defaultAudio`.
- Pre-upgrade backups go in the same folder as the database.

## Open decisions

- How many pre-upgrade backups to keep (implemented default: 5).
- For the MySQL project: whether the runner may run `mysqldump` itself, or whether the application must supply the backup.
