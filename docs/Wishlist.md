# PDLibrary wishlist

Features wanted but not yet done. Delete an item (or the finished part of it) once it lands, so this file only lists what is still to do.

Last updated: 2026-12-29

## Direction

The original requirement was to handle the many pages of printed or PDF music, string them together into sets, and provide tools to learn tunes by heart and keep notes on problem areas. Discovering Bagpipe Music Writer and the BWW format (item 6) suggests the project could grow well beyond a PDF set-list viewer. Items 5 and 6 are the start of that growth.

## 1. Full backup and restore

**Backup** and **Restore** buttons on the main screen left menu. A backup is a `.pdlbak` zip holding a consistent copy of the SQLite database (`VACUUM INTO`), every score and audio file under the configured folders, and a small `backup.json`. Restore replaces the current library, copies the current database aside first, checks the schema version (older backups are upgraded by the migration system, newer ones are refused) and reopens the database. On a new PC the Settings form should come up first so the Score and Audio folders can be set.

Full design: [Import-Export.md](Import-Export.md#full-backup-and-restore). The migration system it depends on is already in place.

Later: automatic backup (on exit or once a day, keeping the last *N*).

## 2. Export / import follow-ups

Export and import of scores, audio, sets and annotations work (see [Import-Export.md](Import-Export.md)). Still to do:

- Open a `.pdl` by dropping it on the main window, or double-clicking it in Explorer (file association). Import is currently only reached from the left menu.
- Per-item tick boxes on the import form, to import only part of a package. Today everything in the package is imported; the options only control conflicts.
- Bulk conflict choices by field (e.g. "always take incoming titles", "never overwrite my notes"), and a visual side-by-side preview of differing annotations.
- Annotations-only packages (markings or a tutor's corrections for a tune both people already have).
- Print / export a set as one combined PDF, with or without annotations.
- Move a whole library to a different Score or Audio folder. Settings currently refuses to change either folder once its table has entries.

## 3. Multi-selection on select forms

Allow multiple rows to be selected on forms such as:

- Adding scores to a set (`SelectPDFs.Form`)
- Linking audio to a score (`SelectAudio.Form`)

The recommended approach (a tick column with select all / none, reused by export) is described in [Import-Export.md](Import-Export.md).

## 4. Finish unfinished button click events

See [Placeholder-Buttons.md](Placeholder-Buttons.md) for the detail. Still open:

- Delete on Manage Scores (remove the row and its audio links, keep the files on disk, refuse if the score is in a set) and on Manage Audio (remove the row and its links, keep the file). Both handlers are empty.
- The Manage Sets filter button (`sbFilter`), which only clears its pressed state.
- Manage Sets in-form Accept / Cancel for item-notes editing (`Panel4`): wire them up, or remove the controls if that mode is no longer wanted.
- Repeat on the audio listen dialog (`PlayAudio.Form`, `sbRepeat`). Repeat already works on the main-screen audio tool bar.

`Placeholder-Buttons.md` itself is out of date in places and should be tidied when these are done.

## 5. Note-name layer

A displayable layer of note names on the score, reached from the right menu. A friend is writing a note-name extractor for PDFs, and this layer would display its output. The right-menu `bBWW` button is currently an empty placeholder (see item 6).

## 6. Bagpipe Music Writer / BWW support

Bagpipe Music Writer (BMW) and its successors store Great Highland Bagpipe music in `.bww` files. A community specification exists: <https://github.com/andyrblank/bww-format-spec> (`SPEC.md` for `.bww`, `BWWM.md` for the `.bwwm` multi-part XML container, `bww-tokens.json` for machine-readable token tables, `examples/`). The spec is CC BY 4.0 and states that it may contain errors, so test against real files.

Ways BWW could be included, from smallest to largest:

1. **Catalogue BWW files.** Treat a `.bww` file like a PDF or audio entry (title, file hash, path, notes) and link it to a score. Needs a new table and migration, and a `bww/` section in the `.pdl` package format.
2. **Read the header.** Parse title, composer/arranger, tune type and time signature from the BWW header lines to pre-fill the score entry when adding one.
3. **Render BWW as a page.** Engrave the tune natively, or convert to MEI/LilyPond and render it, so a tune can be viewed alongside or instead of a scanned PDF.
4. **Playback.** Generate MIDI or synthesised audio from the notes. This could feed the metronome and the page-turn timing (the existing audio page-turn tables).
5. **Learning tools.** With note data available, add tools for learning by heart: hide bars, show a bar at a time, loop a phrase, tempo ramps, and tag problem bars with practice notes.
6. **Note-name layer.** BWW already contains the notes, so the note-name layer (item 5) could draw on it, in addition to the PDF note-name extractor.

Open questions: whether to depend on an external library or write the parser in Delphi (the token tables are available as JSON), and how to display a BWW tune next to the annotation overlay.

## 7. Audio choice per set, or one audio file for a whole set

Today the play-audio tool bar remembers one audio choice per score (`scores.idLastAudio`), whether the score is opened on its own or from a set. Set items can already hold a specific score+audio link (`set_items.idLinking`), but the viewer does not use it when opening audio.

Possible future work:

- Remember a different audio file for a score when it is played within a set (per set item), so the same score can use one recording standalone and another in a given set.
- Let a set have a single audio file for the whole set (one continuous recording), rather than a sequence of per-score audio files. That would need a set-level audio link, playback that carries on across score changes, and probably page-turn schedules per set.
- Decide the order of precedence: set item audio, then set audio, then the score's remembered choice, then the default link.

Needs schema changes (new migration) and changes to the export/import package format.

## 8. Project rename: loose ends

The project is now PDLibrary (`PROGRAM_NAME`, the exe and the About box already say so). Remaining references to the old name:

- The window caption in `Main.Form` still reads "KED PDF Viewer" (it is set in `FormCreate` and again in `LoadPdfFile`).
- Check the repository folder, installer files and any text in the docs for the old names (SeePDF, KED PDF Viewer).

## 9. Housekeeping

- Remove unused code: `Menu.Form` (replaced by the left menu panel; it is still in the project but never created), `Opacity.Form` (no longer used), and the stray `ManagePDFs.Form.pas.truncated.bak` and `ManageAudio.Form.pas.truncated.bak` files in `source`.
- `SelectPDFs.Form` / `TfSelectPDF` still use the old "PDF" naming where the rest of the program says "score"; rename when convenient.
- Database migration runner (`DBMigration_Ops`, DUnits12): the MySQL dialect and automated tests are not done ([Database-Migrations.md](Database-Migrations.md)).

## 10. Database check for duplicate scores

A maintenance check, later, that lists score rows which share the same `scores.fileHash`, and rows which share the same `scores.path`. How the duplicates should then be merged or removed can be decided when the check is added.

Two catalogue rows can come to describe the same file in these ways:

- Adding a score whose PDF is already listed warns that the file is already in the catalogue, and still allows a second entry if the user confirms. The two rows then share both the hash and the path.
- A PDF can be replaced in Explorer with a copy of a file that another score already uses. Once `scores.fileHash` is refreshed to match the file now at `scores.path`, the two rows share the new hash. Their paths stay different if the files are two copies in different places, or become the same path if one file was overwritten with the other.
- A moved PDF is found again by its stored hash and `scores.path` is updated. If another row already points at that same file, both rows then share the path and the hash.
- An import, or a manual edit of the database, can also leave two rows with the same hash or the same path.

Until such a check exists, a refreshed hash that matches another score should not be treated as an error during ordinary use.
