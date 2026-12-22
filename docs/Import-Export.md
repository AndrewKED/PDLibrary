# Import / export (planning)

Status: **export and import implemented** (import first version 2026-12-21, untested against real packages). Remaining work (backup and restore, follow-ups) is tracked as items 1 and 2 in [Wishlist.md](Wishlist.md).

Last updated: 2026-12-21

## Goals

Move music between installations (another PC, a bandmate) without duplicating files or losing work, and back up the whole library.

Items that can be exported:

| What | Contents |
|------|----------|
| Score file + linked audio | The score file (PDF or BWW, in future), its catalogue details and annotations, all linked audio files, the links (default flag, notes) and any audio page-turn schedules |
| Audio | The audio file and its catalogue details |
| Set | The set (name, guid, notes, item order and item notes) plus every score and linked audio it uses |

A package can hold any mix of these: an export can be **added to an existing package** (see [Adding to an existing package](#adding-to-an-existing-package)).

Full backup and restore is a separate feature with its own file type; see [Full backup and restore](#full-backup-and-restore).

Database ids are local to one PC. Scores and audio are identified by file hash (SHA-256, already stored as `fileHash`), both when adding to a package and on import. Sets are identified by a GUID (`sets.guid`, added by database migration 2), both when adding to a package and on import. A new set gets its GUID when it is added. All databases are known to be on migration 2.

## Project name and file extension

The project is named **Pipes & Drums Library** (short forms *PD Library*, *PDL*).

- Export packages use the extension **`.pdl`**, e.g. `Highland Set.pdl`.
- Full backups use a different extension (see [Full backup and restore](#full-backup-and-restore)), so a backup can never be mistaken for a sharing package.
- The manifest stores the app name and version that wrote it.

## Package format

A `.pdl` file is a zip file (Delphi's built-in `System.Zip`) containing:

```
manifest.json
score/<relative path as stored under the Score folder>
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
- `library`: the originating library, `guid` and `name`. Each installation has a library GUID, created on first start and kept in `config.ini` under `[Library] Guid`; the name is `[Library] Name`, set on the Settings form. Adding to a package keeps its original `library`.;
- `exports`: a list of export runs (date, source form, library that added it, options chosen), so a package built in several steps records how it was made and by whom;
- `scores`: hash, relative path, zip entry (`file`), file included (yes/no), title, alternate title, composer, genre, time signature, tempo, page count, notes, annotations (optional);
- `audio`: hash, relative path, zip entry (`file`), file included (yes/no), title, alternate title, performer, instruments, notes;
- `links`: score hash, audio hash, notes, default flag, page-turn points;
- `sets`: GUID, name, notes, ordered items with item notes.

Every section can hold any number of differing item types (scores, audio, and sets) from several export runs.

This works well for the current data and for planned additions: a new feature adds a new optional section; older programs ignore sections they do not know, and the format version only rises for changes an older reader could not safely ignore.

## Export

### Where the buttons go

- **Manage Scores:** **Export** button for the selected score item(s).
- **Manage Audio:** **Export** button for the selected audio items(s).
- **Manage Sets:** **Export** button for the selected set item(s).

Each Export button opens the export preparation form for its kind of item.

### Export preparation form

The three export item types (Scores, Audio and Sets) present familiar selection forms (similar to their management forms) with grids adding an "include" column, with checkboxes, to the usual view. 
Searching and filtering may be carried out on these screens. Selected items not currently shown on the grid (due to altered filtering, for example) are still deemed to be selected.
A "Select-all" button (also managed by Ctrl-A keyboard operation) will select all items in the current grid (including those off-screen).
A "Remove-all" button will clear the selection of all items, whether visible on the grid or not.

Clicking accept will open a File Save dialog (last-used location should be remembered in config.ini), to permit selection of a new file/location or 
to select an existing file for appending.

All aspects of the selected item are added to the package e.g. score will add all metadata, all annotations and all linked audio (each with their own metadata)
There will be no further options/prompts after the destination package filename has been selected.

- **Target:** *New package* (asks for a file name) or *Add to existing package* (asks for an existing `.pdl` file, and shows its current contents).
- A summary/status line updates as selections are made, e.g. "3 scores, 5 audio files, 2 sets, 48 MB".

### Adding to an existing package

Typical use: exporting different item types in a single package file.

Status: **implemented** (2026-12-21). Choosing an existing `.pdl` in the Export save dialog asks "Add the selected items to it?".

- The existing manifest is read and the new items are merged into it. "The same item" means: 
  - scores : same score file hash;
  - audio : same audio file hash;
  - sets : same `guid` (case-insensitive);

A replaced item keeps its position; new items are appended. A file already in the package is not added again. A new file whose zip name is taken by a different file is stored as `name (2).ext`.
- If any selected item is already in the package, a **warning is shown before anything is changed**, listing the duplicates (e.g. "2 scores and 1 set are already in this package. Their details will be replaced with the current ones from this library."). Buttons: **Continue** and **Cancel**. Cancel leaves the package untouched.
- On Continue, each duplicate's metadata in the package is **overwritten** with the new export (the newer export wins). The file itself is not copied again, since the hash is unchanged.
- `System.Zip` cannot replace or delete an entry in place (and `manifest.json` must change), so the package is rewritten: copy the existing entries plus the new ones into a temporary file in the same folder, then replace the original. If anything fails, the original package is untouched.
- A package written by a newer format version is not modified; the user is told to export to a new package instead.

### Selecting several rows

FireMonkey's `TStringGrid` has no true multi-row selection. Options:

1. **Check-box column** (recommended). A tick column on the left, plus "select all / none". Touch-friendly, obvious, and survives scrolling and searching. Ties in with wishlist item 3 (multi-select on select forms), so build it once and reuse it.
2. Ctrl/Shift-click selection drawn by hand. Poor on a touch screen, and more code.
3. See selection notes above.

If nothing is ticked, Export uses the current row.

## Import

`Export` is a directive in Delphi, so the export units are `Pdl.Select` and `Pdl.Package`. `Import` is not reserved, so the import units are `Import.Form`, `Import.Prompt` (the question dialogs) and `Pdl.Importer` (the engine, no UI).

One **Import** button on the **main screen left menu**. It opens a file dialog filtered to `*.pdl` (starting in the last-used package folder, `[Files] Package Dir` in `config.ini`, shared with Export), then the import form. Dropping a `.pdl` file onto the main window, or double-clicking one in Explorer, is **not yet implemented**.

Implemented behaviour (first version):

- One form: package contents and status (top), import options (bottom), Accept / Cancel. Everything in the package is imported; there are no per-item tick boxes.
- Options: *details differ* (ask for each item / keep mine / use incoming), *annotations differ* (ask for each score / ignore / add / replace), and *replace my page-turn schedules*.
- A local value that is empty is filled from the package silently; an incoming empty value never overwrites. Only two non-empty, different values are a conflict. Instrument flags only ever switch on.
- Genre is matched by name against the built-in tune types; an unknown name becomes *Other*.
- Every score and audio item must have its file in the package. A missing file, a missing hash or an unsafe path means the package has been altered or damaged: the viewer says so, lists the problems, and Accept is disabled. A file whose hash does not match the manifest is found during the import and cancels the whole import (nothing changes).
- A catalogued item whose file is missing on this PC gets its file restored from the package.
- Set items whose score is not in the library are skipped and reported.

### Examining a package

Import first opens the package in a **package viewer**, which changes nothing:

- Header: originating library (name and GUID), app and version that wrote it, created / last modified, and the list of export runs that built it (each with the library that added it).
- TMemo detailing each item included in the package.
  - Scores : Name of score and name(s) of linked audio
  - Audio : Name of audio
  - Sets : Name of set, names of scores (in order) and name(s) of linked audio
- Each row also shows its status against this library (see the table below), so the user can see at a glance what an import would do.
- Buttons: **Import…** (continues to the import choices) and **Close**.

The same viewer may be used in export perparation, to view the contents of an existing package, before deciding whether it might be appended to.

### Item status

| Status | Meaning | Default action |
|--------|---------|----------------|
| New | Item hash/GUID not in the catalogue. If a file with the same hash is already at the target path it is catalogued and nothing is copied | Import (copy file/s, add record/s) |
| Already present | Same item hash/GUID already catalogued, same details | Reuse existing record; copy nothing |
| Path clash | A *different* file already exists at the target path | Save as `name (2).pdf` |
| Details differ | Same file, different title/composer/notes etc. | Ask (see below) |
| Annotations differ | Same score file, incoming annotations differ from mine | Ask (see below) |

### Conflicting details (file already on this PC)

When a score or audio file is already catalogued and the incoming title, composer, notes etc. differ, the user is asked **one item at a time**:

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

### Incoming annotations for a score that already exists

Handled the same way, one score at a time, with "for all remaining" variants and an up-front bulk choice:

- **Ignore incoming** (keep mine unchanged).
- **Add incoming to mine.** Annotations are vector data in normalised page coordinates, so incoming strokes, shapes and text are appended to the matching pages. Items identical to an existing one (same type, page, position, content) are skipped, so importing the same package twice does not double them up.
- **Replace mine with incoming.**

Before *Add* or *Replace* changes anything, the existing annotations are copied to a small `annotation_history` table (added with the migration system), so either can be undone.

If the local score has no annotations, incoming annotations are simply applied (no question).

The dialog can show a page count summary for each side ("Mine: 12 marks on 4 pages; Incoming: 7 marks on 3 pages"). A visual side-by-side preview could come later.

### Links, sets and page turns

- Links are matched by (score hash, audio hash). The target's existing default audio stays default unless the score has none.
- Page-turn schedules travel with their link; existing schedules are kept unless the user chooses to replace them.
- Sets are matched by **GUID**, not by name, so a renamed set is still recognised. An imported new set keeps its GUID, so a later import of the same set matches it. A set with the same name but a different GUID is a name clash: import as `Name (imported)`, replace, or skip.

### Files and paths

- Files go into the same relative path under the target's configured Score / Audio folder, creating sub-folders as needed.
- Every catalogued file lies inside the configured Score / Audio folder, and the manifest holds only the path relative to that folder, so local folder paths never leave the PC.
- To keep it that way, Settings refuses to change the Score folder while the `scores` table has entries, and the Audio folder while the `audio` table has entries. Moving a library to a new folder is a possible future feature.
- If a file is nevertheless outside its folder, export stops with an error naming the file.
- Inside the package, score files are under `score/` and audio under `audio/`. The manifest's `file` field names the entry.
- After extraction, every file's hash is checked against the manifest; a mismatch cancels the whole import.

### Safety

- All database changes run in one transaction; files are extracted to a temporary folder and only moved into place when everything succeeds. On failure, nothing changes.
- Reject zip entries with `..` or absolute paths (protection against "zip slip"); such a package is treated as damaged.
- Refuse a package whose format version is newer than the program understands.
- Show a short report at the end (imported, reused, details updated, annotations added/replaced, skipped, renamed).

## Full backup and restore

**Backup** and **Restore** buttons on the main screen left menu.

A full backup contains **only the database and the files**. Settings are not backed up: at present they are just the local settings for the host PC/user anyway.

Unlike a `.pdl` package, a backup *does* contain the database itself. That is deliberate: a backup must restore everything exactly, including any table the JSON format does not (yet) describe. Because of this, backups use their own extension, **`.pdlbak`**, and are opened only by Restore, never by Import.

### Backup

A zip file containing:

- a consistent copy of the SQLite database, taken with `VACUUM INTO` (safe while the program has the database open);
- every score and audio file under the configured folders, in their relative paths (`score/...`, `audio/...`);
- a tiny `backup.json`: app name and version, database schema version, date, file counts.

Options:

- Destination folder, remembered in `config.ini`.
- **Automatic backup** later: on exit or once a day, keeping the last *N* backups. This can share its "backup folder and how many to keep" settings with the database migration system's automatic pre-upgrade backup.

### Restore

- Replaces the current library with the backup.
- Before anything is touched, the current database is copied aside automatically, so a restore can itself be undone.
- On a new PC, the Settings form should pop-up first, so that scores and audio folders may be correctly set. Relative paths make imports work.
- Restore checks the backup's schema version. An older backup is upgraded by the migration system after it is restored. A backup from a newer version is refused.
- The program reopens the database afterwards.

Merging two libraries is done with an ordinary `.pdl` export of everything (all sets, scores and audio ticked) and Import, not with Restore.

## Other ideas

- **Annotations-only export.** Share markings, practice notes or a tutor's corrections for a tune both people already have. Very small files (metadata only, annotations on).
- **Share a set with the band.** A set package is exactly what bandmates need before a performance.
- **Print/export a set as one combined PDF** (with or without annotations) for paper copies.
- **BWW files** (wishlist item 6) fit the same package format later (a `bww/` folder, a `bww` section in the manifest, or simply identification by way of the file extension i.e. .pdf or .bww).

## Dependencies

- **Database migrations** ([Database-Migrations.md](Database-Migrations.md)), existing: needed for the `annotation_history` table, for upgrading restored backups, and for safe schema changes. Because `.pdl` packages are database-agnostic JSON, migrations never affect them; only the JSON-to-database mapping code changes.
- **Multi-select** (wishlist item 3): check-box column in the grids.

## Suggested phases

1. Database migration system (separate task, prerequisite).
2. Manifest JSON writer/reader; export preparation form (new package); package viewer; import of a single score file with its linked audio file/s; hash matching; Import button on the left menu.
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
