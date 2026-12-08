import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../../domain/entities/note.dart' as entity;

part 'app_database.g.dart';

@DataClassName('NoteRow')
class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isPinned => boolean()();
  IntColumn get orderIndex => integer()();
  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Notes], daos: [NotesDao])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'foto_notlar'));

  Future<void> exportSqliteDatabaseTo(String destination) async {
    await exclusively(() async {
      await customStatement('VACUUM INTO ?;', [destination]);
    });
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      // Never drop and recreate user data as a migration fallback. This
      // database starts at schema version 2; add explicit, incremental
      // migrations here for every later schemaVersion change.
    },
  );
}

@DriftAccessor(tables: [Notes])
class NotesDao extends DatabaseAccessor<AppDatabase> with _$NotesDaoMixin {
  NotesDao(super.db);

  Future<List<entity.Note>> getAll() async {
    final rows =
        await (select(notes)..orderBy([
              (note) => OrderingTerm.desc(note.isPinned),
              (note) => OrderingTerm.asc(note.orderIndex),
              (note) => OrderingTerm.desc(note.updatedAt),
            ]))
            .get();
    return rows.map((row) => entity.Note.fromJson(row.payload)).toList();
  }

  Future<void> replaceAll(List<entity.Note> noteList) async {
    await attachedDatabase.transaction(() async {
      final retainedIds = noteList.map((note) => note.id).toSet();
      if (retainedIds.isEmpty) {
        await delete(notes).go();
        return;
      }
      final existingRows = {
        for (final row in await select(notes).get()) row.id: row,
      };
      await (delete(notes)..where((note) => note.id.isNotIn(retainedIds))).go();
      final changedNotes = noteList.where((note) {
        final existing = existingRows[note.id];
        if (existing == null) return true;
        return existing.title != note.title ||
            existing.content != note.contentFilePath ||
            existing.createdAt != note.createdAt ||
            existing.updatedAt != note.updatedAt ||
            existing.isPinned != note.isPinned ||
            existing.orderIndex != note.orderIndex ||
            existing.payload != note.toJson();
      }).toList();
      if (changedNotes.isEmpty) return;
      await batch((batch) {
        batch.insertAll(
          notes,
          changedNotes.map(_toCompanion),
          mode: InsertMode.insertOrReplace,
        );
      });
    });
  }

  Future<void> saveOne(entity.Note note) async {
    await into(notes).insertOnConflictUpdate(_toCompanion(note));
  }

  Future<bool> deleteById(String noteId) async {
    final deletedCount = await (delete(
      notes,
    )..where((note) => note.id.equals(noteId))).go();
    return deletedCount > 0;
  }

  NotesCompanion _toCompanion(entity.Note note) => NotesCompanion.insert(
    id: note.id,
    title: note.title,
    content: note.contentFilePath,
    createdAt: note.createdAt,
    updatedAt: note.updatedAt,
    isPinned: note.isPinned,
    orderIndex: note.orderIndex,
    payload: note.toJson(),
  );
}
