# SeePDF wishlist

Features wanted but not yet scheduled. Move an item to a "Completed" section (or delete it) once it lands.

Last updated: 2026-12-21

## Direction

The original requirement was to handle the many pages of printed or PDF music, string them together into sets, and provide tools to learn tunes by heart and keep notes on problem areas. Discovering Bagpipe Music Writer and the BWW format (item 7) suggests the project could grow well beyond a PDF set-list viewer. Items 6 and 7 are foundations for that growth.

## 1. Launch buttons as a drop-down panel

Replace the screen-centred launch form (`Menu.Form`) with a drop-down panel of vertical buttons. The panel opens directly under the hamburger button (`bMenu`, top left of `Main.Form`).

## 2. Expanded annotations button (top right of the main screen)

Extend the annotations button (`bAnnotate`) so it offers more than annotation editing:

- Annotations (current behaviour)
- Metronome
- Play linked audio
- Show note-name layer: a displayable layer of note names. A friend is writing a note-name extractor for PDFs, and this layer would display its output.

## 2a. Right-side toolbar layout

For each right-side toolbar (e.g. the annotation toolbar, `tbAnnotations`):

- The close button sits hard against the right edge of the screen.
- The tool buttons sit towards the centre of the screen.
- This leaves clear space between the close button and the right-most tool button.

## 3. Export / import

Export and import of:

- Scores
- Audio
- Sets
- Annotations
- Full backup and restore of the whole library

Export buttons go on Manage Scores, Manage Audio and Manage Sets, each opening an export preparation form that can create a new package or add to an existing one. Import (which first shows the package contents), Backup and Restore go on the main screen left menu. Packages use the `.pdl` extension and carry database-agnostic JSON metadata. A full backup is the database plus the files.

Plan (package format, export options, package viewer, conflict handling, backup and restore, phases): [Import-Export.md](Import-Export.md).

## 4. Multi-selection on select forms

Allow multiple rows to be selected on forms such as:

- Adding scores to a set (`SelectPDFs.Form`)
- Linking audio to a score (`SelectAudio.Form`)

## 5. Finish unfinished button click events

See [Placeholder-Buttons.md](Placeholder-Buttons.md) for the current list of stub and unwired buttons. At the time of writing these are the Manage Scores and Manage Audio deletes, the Manage Sets filter and in-form Accept/Cancel, and Play Audio repeat.

## 6. Database migration system

Replace the `CREATE TABLE IF NOT EXISTS` approach in `Data.pas` with a versioned migration runner (something like Entity Framework migrations or Alembic, but built for SQLite and FireDAC).

- A reusable runner unit in DUnits12 (`DBMigration_Ops.pas`), also intended to replace Alembic in a MySQL project, so upgrades run automatically when the application starts.
- Applied migrations recorded in a `schema_migrations` table, with SQLite's `PRAGMA user_version` kept in step.
- Numbered, never-edited migrations. Migration 1 is the current schema (including `linking.defaultAudio`).
- Existing databases are adopted and stamped, not rebuilt.
- Automatic backup (in the database folder) before upgrading, transactional apply, and a guard against opening a newer database with an older build.

Full design, SQLite caveats and open decisions: [Database-Migrations.md](Database-Migrations.md).

This is a prerequisite for the larger features below, which will need new tables.

## 7. Bagpipe Music Writer / BWW support

Bagpipe Music Writer (BMW) and its successors store Great Highland Bagpipe music in `.bww` files. A community specification exists: <https://github.com/andyrblank/bww-format-spec> (`SPEC.md` for `.bww`, `BWWM.md` for the `.bwwm` multi-part XML container, `bww-tokens.json` for machine-readable token tables, `examples/`). The spec is CC BY 4.0 and states that it may contain errors, so test against real files.

Ways BWW could be included, from smallest to largest:

1. **Catalogue BWW files.** Treat a `.bww` file like a PDF or audio entry (title, file hash, path, notes) and link it to a score. Needs only a new table, which depends on item 6.
2. **Read the header.** Parse title, composer/arranger, tune type and time signature from the BWW header lines to pre-fill the PDF/score entry when importing.
3. **Render BWW as a page.** Engrave the tune natively, or convert to MEI/LilyPond and render it, so a tune can be viewed alongside or instead of a scanned PDF.
4. **Playback.** Generate MIDI or synthesised audio from the notes. This could feed the metronome and the page-turn timing (item 2 and the existing audio page-turn tables).
5. **Learning tools.** With note data available, add tools for learning by heart: hide bars, show a bar at a time, loop a phrase, tempo ramps, and tag problem bars with practice notes.
6. **Note-name layer.** BWW already contains the notes, so the note-name layer in item 2 could draw on it, in addition to the PDF note-name extractor a friend is writing.

Open questions: whether to depend on an external library or write the parser in Delphi (the token tables are available as JSON), and how to display a BWW tune next to the annotation overlay.

## 8. Project rename

SeePDF is a working name. A candidate is **Pipes & Drums Library** (short forms *PD Library*, *PDL*), which matches the `.pdl` export extension.

The rename touches the exe and project file names, `PROGRAM_NAME` (and with it the `ProgramData` data folder holding `config.ini` and `content.db`) and the About box. The data-folder move is done by hand on each PC (currently three PCs), so no migration code is needed. See [Import-Export.md](Import-Export.md#project-name-and-file-extension).

## 9. Audio choice per set, or one audio file for a whole set

Today the play-audio tool bar remembers one audio choice per score (`scores.idLastAudio`), whether the score is opened on its own or from a set. Set items can already hold a specific score+audio link (`set_items.idLinking`), but the viewer does not use it when opening audio.

Possible future work:

- Remember a different audio file for a score when it is played within a set (per set item), so the same score can use one recording standalone and another in a given set.
- Let a set have a single audio file for the whole set (one continuous recording), rather than a sequence of per-score audio files. That would need a set-level audio link, playback that carries on across score changes, and probably page-turn schedules per set.
- Decide the order of precedence: set item audio, then set audio, then the score's remembered choice, then the default link.

Needs schema changes (new migration) and changes to the export/import package format.
