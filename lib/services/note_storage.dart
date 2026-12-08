import 'package:flutter/foundation.dart';

import '../features/notes/data/datasources/local/app_database.dart';
import '../features/notes/data/repositories/drift_note_repository.dart';
import '../features/notes/data/repositories/shared_preferences_note_repository.dart';
import '../features/notes/domain/entities/note.dart';
import '../features/notes/domain/repositories/note_repository.dart';
import '../features/notes/domain/usecases/get_notes.dart';
import '../features/notes/domain/usecases/save_notes.dart';
import '../features/notes/domain/usecases/update_note_by_id.dart';

class NoteStorage {
  static Future<NoteRepository>? _repositoryFuture;
  static Future<void> _writeQueue = Future<void>.value();

  static Future<void> initialize() async {
    await _getRepository();
  }

  static Future<List<Note>> loadNotes() async {
    final repository = await _getRepository();
    return GetNotes(repository)();
  }

  static Future<bool> saveNotes(List<Note> notes) {
    return _synchronized(() async {
      final repository = await _getRepository();
      await SaveNotes(repository)(notes);
      return true;
    });
  }

  static Future<void> saveNote(Note note) {
    return _synchronized(() async {
      final repository = await _getRepository();
      await repository.saveOne(note);
    });
  }

  static Future<bool> deleteNoteById(String noteId) {
    return _synchronized(() async {
      final repository = await _getRepository();
      return repository.deleteById(noteId);
    });
  }

  static Future<void> exportSqliteDatabaseTo(String destination) {
    return _synchronized(() async {
      final repository = await _getRepository();
      if (repository is! DriftNoteRepository) {
        throw UnsupportedError(
          'SQLite export is unavailable for this storage platform.',
        );
      }
      await repository.exportSqliteDatabaseTo(destination);
    });
  }

  static Future<T?> updateNotes<T>(T? Function(List<Note>) update) {
    return _synchronized(() async {
      final repository = await _getRepository();
      final notes = await GetNotes(repository)();
      final result = update(notes);
      if (result == null) return null;
      await SaveNotes(repository)(notes);
      return result;
    });
  }

  static Future<bool> updateNoteById(
    String noteId,
    void Function(Note note) update,
  ) {
    return _synchronized(() async {
      final repository = await _getRepository();
      return UpdateNoteById(repository)(noteId, update);
    });
  }

  static Future<NoteRepository> _getRepository() {
    return _repositoryFuture ??= _createRepository();
  }

  static Future<NoteRepository> _createRepository() async {
    if (kIsWeb) return SharedPreferencesNoteRepository();

    final database = AppDatabase();
    return DriftNoteRepository(database);
  }

  static Future<T> _synchronized<T>(Future<T> Function() action) {
    final operation = _writeQueue.then((_) => action());
    _writeQueue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Note storage write failed: $error');
      },
    );
    return operation;
  }
}
