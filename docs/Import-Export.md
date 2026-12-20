# Import / export (planning)

Status: **planning, not implemented.** Tracked as item 3 in [Wishlist.md](Wishlist.md).

Last updated: 2026-12-19

## Goals

Move music between installations (another PC, a bandmate) without duplicating files or losing work, and back up the whole library.

Things that can be exported:

| What | Contents |
|------|----------|
| PDF | The PDF file, its catalogue details and (optionally) its annotations |
| Audio | The audio file and its catalogue details |
| PDF + linked audio | The PDF, all linked audio files, the links (default flag, notes) and any audio page-turn schedules |
| Set | The set (name, notes, item order and item notes) plus every PDF and linked audio it uses |

A package can hold any mix of these: an export can be **added to an existing package** (see [Adding to an existing package](#adding-to-an-existing-package)).

Full backup and restore is a separate feature with its own file type; see [Full backup and restore](#full-backup-and-restore).

Database ids are local to one PC and are **never** exported. Items are identified by file hash (SHA-256, already stored as `fileHash`).

## Project name and file extension

SeePDF is a working name; the project is likely to be renamed **Pipes & Drums Library** (short forms *PD Library*, *PDL*). The rename and the data-folder move are handled manually (distribution is currently to three PCs under the author's control), so no automatic migration code is planned.

- Export packages use the extension **`.pdl`**, e.g. `Highland Set.pdl`.
- Full backups use a different extension (see [Full backup and restore](#full-backup-and-restore)), so a backup can never be mistaken for a sharing package.
- The manifest stores the app name and version that wrote it, so packages written before or after the rename are read the same way.

## Package format

A `.pdl` file is a zip file (Delphi's built-in `System.Zip`) containing:

```
manifest.json
pdf/<relative path as stored under the PDF folder>
audio/<relative path as stored under the Audio folder>
```

- One file is easy to e-mail, copy to USB or drop onto the program.
- Each file is included once, even if several items use it (keyed by hash).
- Parts excluded on the export preparation form are simply absent from the manifest or the zip.

### Database-agnostic metadata

`manifest.json` describes the music, not the database. It contains **no table names, column names or ids**, and nothing in it changes when the database schema changes.

- The JSON has its own **format version**, independent of the database schema version. A migration that splits a table or renames a column does not change the package format; only the code that maps between JSON and database changes.
- Two units keep the mapping in one place: a writer that reads the database and builds the JSON, and a reader that takes the JSON and writes the database. Everything else (preview, conflict handling) works on in-memory objects built from the JSON.
- Values are stored in their natural form, not their database encoding:
  - genre as its name (e.g. `"Strathspey"`), not the internal number;
  - instrument flags as JSON booleans;
  - page-turn points as an array of seconds;
  - dates in ISO 8601.
- Annotations are already their own versioned JSON (`version`, `pages`) in normalised page coordinates (0..1), independent of the database and of screen size. They are embedded in the manifest as-is.
- References between items use file hashes (a link is "score hash + audio hash"; a set item is a score hash, or a score hash + audio hash).

Outline of `manifest.json`:

- `format`, `formatVersion`, `appName`, `appVersion`, `created`, `modified`;
- `exports`: a list of export runs (date, source form, options chosen), so a package built in several steps records how it was made;
- `scores`: hash, relative path, file included (yes/no), title, alternate title, composer, genre, time signature, tempo, page count, notes, annotations (optional);
- `audio`: hash, relative path, file included (yes/no), title, alternate title, performer, instruments, notes;
- `links`: score hash, audio hash, notes, default flag, page-turn points;
- `sets`: name, notes, ordered items with item notes.

This works well for the current data and for planned additions: a new feature (e.g. BWW files) adds a new optional section; older programs ignore sections they do not know, and the format version only rises for changes an older reader could not safely ignore.

## Export

### Where the buttons go

- **Manage Scores:** **Export** button for the selected score(s).
- **Manage Audio:** **Export** button for the selected audio file(s).
- **Manage Sets:** **Export** button for the selected set(s).

Each Export button opens the export preparation form for its kind of item.

### Export preparation form

One shared form, configured by the calling Manage form. It shows what is about to be exported, lets the user choose what to include, and chooses the target file.

| Option | Scores | Audio | Sets | Default |
|--------|:----:|:-----:|:----:|---------|
| Include the files themselves (off = metadata only) | Yes | Yes | Yes | On |
| Include catalogue details (title, composer, notes, ...) | Yes | Yes | Yes | On |
| Include linked audio files | Yes | – | Yes | On |
| Include links (default flag, link notes) | Yes | Yes | Yes | On |
| Include page-turn schedules | Yes | – | Yes | On |
| Include my annotations | Yes | – | Yes | Off |
| Include set notes and item notes | – | – | Yes | On |

- **Target:** *New package* (asks for a file name) or *Add to existing package* (asks for an existing `.pdl` file, and shows its current contents).
- **Metadata only** (files switched off) is for PCs that already have the same music library. The package is tiny, and the import matches files by hash.
- **Annotations default to off**, because they are often personal practice notes. The last-used choices are remembered per kind (scores, audio, sets) in `config.ini`.
- A summary line updates as options change, e.g. "3 scores, 5 audio files, 2 sets, 48 MB".
- For audio exports, "include links" adds the link records only. The linked scores are not included, so the import can only restore a link when the score is already present.

### Adding to an existing package

Typical use: export one or more sets, then go to Manage Scores and add a few extra scores to the same file.

- The existing manifest is read and the new items are merged into it by hash. A file already in the package is not added again.
- If any selected item is already in the package, a **warning is shown before anything is changed**, listing the duplicates (e.g. "2 scores and 1 set are already in this package. Their details will be replaced with the current ones from this library."). Buttons: **Continue** and **Cancel**. Cancel leaves the package untouched.
- On Continue, each duplicate's metadata in the package is **overwritten** with the new export (the newer export wins). The file itself is not copied again, since the hash is unchanged.
- If an earlier run included a PDF as metadata only and this run includes the file, the file is added. The reverse (removing a file) does not happen: adding never removes anything.
- `System.Zip` cannot replace or delete an entry in place (and `manifest.json` must change), so the package is rewritten: copy the existing entries plus the new ones into a temporary file in the same folder, then replace the original. If anything fails, the original package is untouched.
- A package written by a newer format version is not modified; the user is told to export to a new package instead.

### Selecting several rows

FireMonkey's `TStringGrid` has no true multi-row selection. Options:

1. **Check-box column** (recommended). A tick column on the left, plus "select all / none". Touch-friendly, obvious, and survives scrolling and searching. Ties in with wishlist item 4 (multi-select on select forms), so build it once and reuse it.
2. Ctrl/Shift-click selection drawn by hand. Poor on a touch screen, and more code.

If nothing is ticked, Export uses the current row.

## Import

One **Import** button on the **main screen left menu**. Dropping a `.pdl` file onto the main window, or double-clicking one in Explorer, opens the same form.

### Examining a package

Import first opens the package in a **package viewer**, which changes nothing:

- Header: app and version that wrote it, created / last modified, and the list of export runs that built it.
- Tree or tabbed lists: sets (with their items in order), scores, audio files and links. Each row shows whether the file is included or metadata only, whether annotations are included, and the file size.
- Each row also shows its status against this library (see the table below), so the user can see at a glance what an import would do.
- Buttons: **Import…** (continues to the import choices) and **Close**.

The same viewer is reused by the export preparation form when *Add to existing package* is chosen, so the user can see what is already in the file.

### Item status

| Status | Meaning | Default action |
|--------|---------|----------------|
| New | Hash not in the catalogue | Import (copy file, add record) |
| Already present | Same hash already catalogued, same details | Reuse existing record; copy nothing |
| Present on disk only | Same hash found in the PDF/Audio folder but not catalogued | Catalogue the existing file; copy nothing |
| Not in package | Metadata-only entry, and the file is not on this PC | Skip (report it as missing) |
| Path clash | A *different* file already exists at the target path | Save as `name (2).pdf` |
| Details differ | Same file, different title/composer/notes etc. | Ask (see below) |
| Annotations differ | Same PDF, incoming annotations differ from mine | Ask (see below) |

### Conflicting details (file already on this PC)

When a PDF or audio file is already catalogued and the incoming title, composer, notes etc. differ, the user is asked **one item at a time**:

- The dialog shows the item, and only the fields that differ, side by side: *Mine* and *Incoming*.
- Buttons:
  - **Keep mine**
  - **Use incoming**
  - **Keep mine for all remaining**
  - **Use incoming for all remaining**
  - **Cancel import**
- The decision is **per item**: *Use incoming* takes all of that item's differing fields; *Keep mine* keeps all of them.
- A bulk choice can also be made up front in the package viewer: *Accept all incoming details*, or *Keep all my details*. Then no per-item questions are asked.
- Empty incoming fields never overwrite filled-in local fields.
- Later: bulk choices by field (e.g. "always take incoming titles", "never overwrite my notes").

### Incoming annotations for a PDF that already exists

Handled the same way, one PDF at a time, with "for all remaining" variants and an up-front bulk choice:

- **Ignore incoming** (keep mine unchanged).
- **Add incoming to mine.** Annotations are vector data in normalised page coordinates, so incoming strokes, shapes and text are appended to the matching pages. Items identical to an existing one (same type, page, position, content) are skipped, so importing the same package twice does not double them up.
- **Replace mine with incoming.**

Before *Add* or *Replace* changes anything, the existing annotations are copied to a small `annotation_history` table (added with the migration system), so either can be undone.

If the local PDF has no annotations, incoming annotations are simply applied (no question).

The dialog can show a page count summary for each side ("Mine: 12 marks on 4 pages; Incoming: 7 marks on 3 pages"). A visual side-by-side preview could come later.

### Links, sets and page turns

- Links are matched by (score hash, audio hash). The target's existing default audio stays default unless the score has none.
- Page-turn schedules travel with their link; existing schedules are kept unless the user chooses to replace them.
- Set name clash: import as `Name (imported)`, replace, or skip.

### Files and paths

- Files go into the same relative path under the target's configured PDF / Audio folder, creating sub-folders as needed.
- Files that were stored with an absolute path outside the source's folders go into an `Imported` sub-folder.
- After extraction, every file's hash is checked against the manifest; a mismatch rejects that item.

### Safety

- All database changes run in one transaction; files are extracted to a temporary folder and only moved into place when everything succeeds. On failure, nothing changes.
- Reject zip entries with `..` or absolute paths (protection against "zip slip").
- Refuse a package whose format version is newer than the program understands.
- Show a short report at the end (imported, reused, details updated, annotations added/replaced, skipped, renamed, missing).

## Full backup and restore

**Backup** and **Restore** buttons on the main screen left menu.

A full backup contains **only the database and the files**. Settings are not backed up: at present they are just the PDF and audio folder locations, which are chosen on the target PC anyway.

Unlike a `.pdl` package, a backup *does* contain the database itself. That is deliberate: a backup must restore everything exactly, including any table the JSON format does not (yet) describe. Because of this, backups use their own extension, **`.pdlbak`**, and are opened only by Restore, never by Import.

### Backup

A zip file containing:

- a consistent copy of the SQLite database, taken with `VACUUM INTO` (safe while the program has the database open);
- every PDF and audio file under the configured folders, in their relative paths (`pdf/...`, `audio/...`);
- a tiny `backup.json`: app name and version, database schema version, date, file counts.

Options:

- Destination folder, remembered in `config.ini`.
- **Database only** (fast, small) or **database and files** (complete).
- **Automatic backup** later: on exit or once a day, keeping the last *N* backups. This can share its "backup folder and how many to keep" settings with the database migration system's automatic pre-upgrade backup.

### Restore

- Replaces the current library with the backup.
- Before anything is touched, the current database is copied aside automatically, so a restore can itself be undone.
- The user confirms (or picks) the PDF and audio folders to restore into. On a new PC these may differ from the originals; the stored relative paths make that work.
- Restore checks the backup's schema version. An older backup is upgraded by the migration system after it is restored. A backup from a newer version is refused.
- The program reopens the database afterwards.

Merging two libraries is done with an ordinary `.pdl` export of everything (all sets, scores and audio ticked) and Import, not with Restore.

## Other ideas

- **Annotations-only export.** Share markings, practice notes or a tutor's corrections for a tune both people already have. Very small files (metadata only, annotations on).
- **Share a set with the band.** A set package is exactly what bandmates need before a performance.
- **Print/export a set as one combined PDF** (with or without annotations) for paper copies.
- **BWW files** (wishlist item 7) fit the same package format later (a `bww/` folder and a `bww` section in the manifest).

## Dependencies

- **Database migrations** ([Database-Migrations.md](Database-Migrations.md)), planned soon: needed for the `annotation_history` table, for upgrading restored backups, and for safe schema changes. Because `.pdl` packages are database-agnostic JSON, migrations never affect them; only the JSON-to-database mapping code changes.
- **Multi-select** (wishlist item 4): check-box column in the grids.

## Suggested phases

1. Database migration system (separate task, prerequisite).
2. Manifest JSON writer/reader; export preparation form (new package); package viewer; import of a single PDF with its linked audio; hash matching; Import button on the left menu.
3. Audio-only and set export/import; *add to existing package*; path clash handling; one-at-a-time details and annotation conflict dialogs with bulk options.
4. Full backup and restore (database only first, then database and files).
5. Check-box multi-select in Manage Scores / Audio / Sets.
6. Annotations-only packages, combined-PDF print export, `.pdl` file association and drag-and-drop import, automatic backups.

## Decided

- Package file extension: **`.pdl`**. Project rename and data-folder move are done manually.
- **Import**, **Backup** and **Restore** are on the main screen left menu. **Export** buttons are on Manage Scores, Manage Audio and Manage Sets.
- An **export preparation form** chooses what to include, and whether to create a new package or **add to an existing one**.
- Import starts with a **package viewer** that shows the contents without changing anything.
- Package metadata is **database-agnostic JSON**.
- Conflicting details and annotations are resolved **one item at a time**, with "for all remaining" and up-front bulk options. Details are decided **per item** (all differing fields together); bulk choices by field may come later. Annotation choices: **ignore**, **add to mine**, **replace mine**.
- Adding a duplicate to a `.pdl` shows a **warning first**; on Continue, the new export **overwrites** the existing metadata in the package.
- **Full backup** = SQLite database + referenced files only, no settings, in a **`.pdlbak`** file.

## Open questions

None at present.
