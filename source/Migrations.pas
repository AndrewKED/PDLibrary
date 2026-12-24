unit Migrations;

//  Numbered database migrations for PDLibrary, run by DBMigration_Ops at start-up.
//
//  Never edit a migration once released: add a new one at the end of
//  RegisterMigrations, with the next id. See docs\Database-Migrations.md.

interface

uses
  FireDAC.Comp.Client;

procedure MigrateDatabase(AConnection: TFDConnection);

implementation

uses
  App_Ops, DBMigration_Ops;

//***************************************************************************
//
// OPERATION : Migration 1: the baseline schema, as created by
//             TDataModule1.CreateTables before migrations were introduced
//             (including linking.defaultAudio), except that audio.bagpipes
//             is named as the program and existing databases have it
//             (CreateTables wrongly said "pipes").
//
//             Existing databases are adopted at this version rather than
//             running it, provided they have the baseline tables and
//             columns listed in AddBaseline.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure AddMigration001(AMigrator: TDBMigrator);
begin
  AMigrator.AddSQL(1, 'baseline', [
    // Pieces / scores / PDFs
    'CREATE TABLE IF NOT EXISTS scores (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'title TEXT NOT NULL CHECK (length(trim(title)) > 0),' +
    'alternateTitle TEXT,' +
    'fileHash TEXT NOT NULL CHECK (length(trim(fileHash)) > 0),' +
    'timeSignature TEXT,' +
    'path TEXT NOT NULL CHECK (length(trim(path)) > 0),' +
    'genre INTEGER CHECK (genre IS NULL OR genre >= 0),' +
    'composer TEXT,' +
    'pageCount INTEGER CHECK (pageCount IS NULL OR pageCount >= 0),' +
    'notes TEXT,' +
    'annotations TEXT,' +
    'tempo TEXT' +
    ')',

    // Audio files
    'CREATE TABLE IF NOT EXISTS audio (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'title TEXT NOT NULL CHECK (length(trim(title)) > 0),' +
    'fileHash TEXT NOT NULL CHECK (length(trim(fileHash)) > 0),' +
    'path TEXT NOT NULL CHECK (length(trim(path)) > 0),' +
    'alternateTitle TEXT,' +
    'performer TEXT,' +
    'chanter BOOLEAN,' +
    'bagpipes BOOLEAN,' +
    'drums BOOLEAN,' +
    'harmonies BOOLEAN,' +
    'otherInstruments BOOLEAN,' +
    'notes TEXT' +
    ')',

    // Score / audio linkage
    'CREATE TABLE IF NOT EXISTS linking (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'idScore INTEGER NOT NULL,' +
    'idAudio INTEGER NOT NULL,' +
    'notes TEXT,' +
    'defaultAudio INTEGER,' +
    'FOREIGN KEY (idScore) REFERENCES scores (id) ON DELETE RESTRICT,' +
    'FOREIGN KEY (idAudio) REFERENCES audio (id) ON DELETE RESTRICT,' +
    'UNIQUE (idScore, idAudio)' +
    ')',

    // One page-turn schedule per score/audio link
    'CREATE TABLE IF NOT EXISTS audio_page_turns (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'idLinking INTEGER NOT NULL,' +
    'FOREIGN KEY (idLinking) REFERENCES linking (id) ON DELETE CASCADE,' +
    'UNIQUE (idLinking)' +
    ')',

    // Timed page-turn points within a schedule (seconds into the audio)
    'CREATE TABLE IF NOT EXISTS audio_page_turn_points (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'idAudioPageTurn INTEGER NOT NULL,' +
    'turnTime REAL NOT NULL CHECK (turnTime >= 0),' +
    'FOREIGN KEY (idAudioPageTurn) REFERENCES audio_page_turns (id) ' +
    'ON DELETE CASCADE' +
    ')',

    // Sets
    'CREATE TABLE IF NOT EXISTS sets (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'name TEXT NOT NULL CHECK (length(trim(name)) > 0),' +
    'notes TEXT' +
    ')',

    // Set items: either a score, or a score+audio link
    'CREATE TABLE IF NOT EXISTS set_items (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'idSet INTEGER NOT NULL,' +
    'idScore INTEGER,' +
    'idLinking INTEGER,' +
    'itemOrder INTEGER NOT NULL CHECK (itemOrder >= 0),' +
    'notes TEXT,' +
    'FOREIGN KEY (idSet) REFERENCES sets (id) ON DELETE CASCADE,' +
    'FOREIGN KEY (idScore) REFERENCES scores (id) ON DELETE RESTRICT,' +
    'FOREIGN KEY (idLinking) REFERENCES linking (id) ON DELETE RESTRICT,' +
    'CHECK (' +
    '  (idScore IS NOT NULL AND idLinking IS NULL) OR ' +
    '  (idScore IS NULL AND idLinking IS NOT NULL)' +
    '),' +
    'UNIQUE (idSet, itemOrder)' +
    ')',

    'CREATE INDEX IF NOT EXISTS ix_scores_fileHash ON scores (fileHash)',
    'CREATE INDEX IF NOT EXISTS ix_scores_title ON scores (title COLLATE NOCASE)',
    'CREATE INDEX IF NOT EXISTS ix_audio_fileHash ON audio (fileHash)',
    'CREATE INDEX IF NOT EXISTS ix_audio_title ON audio (title COLLATE NOCASE)',
    'CREATE INDEX IF NOT EXISTS ix_linking_idScore ON linking (idScore)',
    'CREATE INDEX IF NOT EXISTS ix_linking_idAudio ON linking (idAudio)',
    'CREATE INDEX IF NOT EXISTS ix_audio_page_turn_points_parent ' +
    'ON audio_page_turn_points (idAudioPageTurn, turnTime)',
    'CREATE INDEX IF NOT EXISTS ix_set_items_idSet ON set_items (idSet, itemOrder)',
    'CREATE INDEX IF NOT EXISTS ix_sets_name ON sets (name COLLATE NOCASE)'
  ]);
end; // AddMigration001

//***************************************************************************
//
// OPERATION : Migration 2: give each set a GUID, used to recognise the same
//             set in an export package and on import (the name can differ
//             or change).
//
//             Existing rows are left NULL rather than given random GUIDs,
//             so that the same set on different PCs can be given the same
//             GUID by hand. New sets get one when they are added.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure AddMigration002(AMigrator: TDBMigrator);
begin
  AMigrator.AddSQL(2, 'add sets.guid', [
    'ALTER TABLE sets ADD COLUMN guid TEXT',
    'CREATE UNIQUE INDEX IF NOT EXISTS ix_sets_guid ' +
    'ON sets (guid COLLATE NOCASE) WHERE guid IS NOT NULL'
  ]);
end; // AddMigration002

//***************************************************************************
//
// OPERATION : Migration 3: keep prior score annotations before an import
//             adds to or replaces them, so the change can be undone.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure AddMigration003(AMigrator: TDBMigrator);
begin
  AMigrator.AddSQL(3, 'add annotation_history', [
    'CREATE TABLE IF NOT EXISTS annotation_history (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'idScore INTEGER NOT NULL,' +
    'savedAt TEXT NOT NULL,' +
    'reason TEXT,' +
    'annotations TEXT,' +
    'FOREIGN KEY (idScore) REFERENCES scores (id) ON DELETE CASCADE' +
    ')',
    'CREATE INDEX IF NOT EXISTS ix_annotation_history_idScore ' +
    'ON annotation_history (idScore, id)'
  ]);
end; // AddMigration003

//***************************************************************************
//
// OPERATION : Migration 4: remember, per score, the linked audio file last
//             chosen on the play-audio tool bar.
//
//             NULL means "use the default linked audio". The value is a
//             local preference: it is not exported, and it is ignored when
//             the audio is no longer linked to the score.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure AddMigration004(AMigrator: TDBMigrator);
begin
  AMigrator.AddSQL(4, 'add scores.idLastAudio', [
    'ALTER TABLE scores ADD COLUMN idLastAudio INTEGER'
  ]);
end; // AddMigration004

//***************************************************************************
//
// OPERATION : Migration 5: remember, per score, the metronome settings last
//             used with it (beats per minute, and stress every X beats).
//
//             NULL means the metronome has not been used with the score;
//             the metronome then keeps its current settings. Like
//             idLastAudio, these are local preferences and are not exported.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure AddMigration005(AMigrator: TDBMigrator);
begin
  AMigrator.AddSQL(5, 'add scores metronome settings', [
    'ALTER TABLE scores ADD COLUMN metronomeTempo INTEGER',
    'ALTER TABLE scores ADD COLUMN metronomeStressEvery INTEGER'
  ]);
end; // AddMigration005

//***************************************************************************
//
// OPERATION : Describe the baseline tables and columns that a database
//             created before migrations must have, to be adopted at
//             migration 1.
//
// I/P       : AMigrator : TDBMigrator - Migrator to configure.
//
// O/P       : None
//
//***************************************************************************
procedure AddBaseline(AMigrator: TDBMigrator);
begin
  AMigrator.BaselineId := 1;
  AMigrator.AddBaselineTable('scores', ['id', 'title', 'alternateTitle',
    'fileHash', 'timeSignature', 'path', 'genre', 'composer', 'pageCount',
    'notes', 'annotations', 'tempo']);
  AMigrator.AddBaselineTable('audio', ['id', 'title', 'fileHash', 'path',
    'alternateTitle', 'performer', 'chanter', 'bagpipes', 'drums', 'harmonies',
    'otherInstruments', 'notes']);
  AMigrator.AddBaselineTable('linking', ['id', 'idScore', 'idAudio', 'notes',
    'defaultAudio']);
  AMigrator.AddBaselineTable('audio_page_turns', ['id', 'idLinking']);
  AMigrator.AddBaselineTable('audio_page_turn_points', ['id',
    'idAudioPageTurn', 'turnTime']);
  AMigrator.AddBaselineTable('sets', ['id', 'name', 'notes']);
  AMigrator.AddBaselineTable('set_items', ['id', 'idSet', 'idScore',
    'idLinking', 'itemOrder', 'notes']);
end; // AddBaseline

//***************************************************************************
//
// OPERATION : Register every migration, in order.
//
// I/P       : AMigrator : TDBMigrator - Migrator to register with.
//
// O/P       : None
//
//***************************************************************************
procedure RegisterMigrations(AMigrator: TDBMigrator);
begin
  AddMigration001(AMigrator);
  AddMigration002(AMigrator);
  AddMigration003(AMigrator);
  AddMigration004(AMigrator);
  AddMigration005(AMigrator);
  // Add new migrations here: AddMigration006(AMigrator); ...
end; // RegisterMigrations

//***************************************************************************
//
// OPERATION : Bring the PDLibrary database up to the latest schema version.
//
//             Called once at start-up, straight after connecting. Raises
//             EMigrationError if the database cannot be upgraded or was
//             created by a newer version of the program.
//
// I/P       : AConnection : TFDConnection - Open connection to content.db.
//
// O/P       : None
//
//***************************************************************************
procedure MigrateDatabase(AConnection: TFDConnection);
var
  migrator: TDBMigrator;

begin
  migrator := TDBMigrator.Create(AConnection);
  try
    migrator.AppVersion := GetApplicationVersion(True);
    RegisterMigrations(migrator);
    AddBaseline(migrator);
    migrator.Run;
  finally
    migrator.Free;
  end; // try
end; // MigrateDatabase

end. // Migrations
