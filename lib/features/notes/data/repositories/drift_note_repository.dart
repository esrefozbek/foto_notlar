import '../../domain/entities/note.dart';
import '../../domain/repositories/note_repository.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/note_file_storage.dart';

class DriftNoteRepository implements NoteRepository {
  const DriftNoteRepository(this._database);

  final AppDatabase _database;

  Future<void> exportSqliteDatabaseTo(String destination) =>
      _database.exportSqliteDatabaseTo(destination);

  @override
  Future<List<Note>> getAll() async {
    final notes = await _database.notesDao.getAll();
    for (final note in notes) {
      if (note.contentFilePath.isNotEmpty) {
        note.content = await NoteFileStorage.readText(note.contentFilePath);
      }
      note.ensureLegacyTextBlock();
    }
    return notes;
  }

  @override
  Future<void> saveAll(List<Note> notes) async {
    final previousNotes = await _database.notesDao.getAll();
    final previousPaths = NoteFileStorage.pathsForNotes(previousNotes);
    for (final note in notes) {
      await NoteFileStorage.persistNoteContent(note);
    }
    await _database.notesDao.replaceAll(notes);
    await NoteFileStorage.deleteUnreferenced(
      previousPaths,
      NoteFileStorage.pathsForNotes(notes),
    );
  }

  @override
  Future<void> saveOne(Note note) async {
    await NoteFileStorage.persistNoteContent(note);
    await _database.notesDao.saveOne(note);
  }

  @override
  Future<bool> deleteById(String noteId) async {
    final allBefore = await _database.notesDao.getAll();
    final deleted = await _database.notesDao.deleteById(noteId);
    if (!deleted) return false;
    final remaining = allBefore.where((note) => note.id != noteId).toList();
    await NoteFileStorage.deleteUnreferenced(
      NoteFileStorage.pathsForNotes(allBefore),
      NoteFileStorage.pathsForNotes(remaining),
    );
    return true;
  }

  @override
  Future<bool> updateById(
    String noteId,
    void Function(Note note) update,
  ) async {
    final notes = await _database.notesDao.getAll();
    final index = notes.indexWhere((note) => note.id == noteId);
    if (index == -1) return false;

    final note = notes[index];
    if (note.contentFilePath.isNotEmpty) {
      note.content = await NoteFileStorage.readText(note.contentFilePath);
    }
    note.ensureLegacyTextBlock();
    final previousPaths = NoteFileStorage.pathsForNotes(notes);
    update(note);
    await NoteFileStorage.persistNoteContent(note);
    await _database.notesDao.saveOne(note);
    notes[index] = note;
    await NoteFileStorage.deleteUnreferenced(
      previousPaths,
      NoteFileStorage.pathsForNotes(notes),
    );
    return true;
  }
}
