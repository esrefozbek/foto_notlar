import '../entities/note.dart';

abstract interface class NoteRepository {
  Future<List<Note>> getAll();

  Future<void> saveAll(List<Note> notes);

  Future<void> saveOne(Note note);

  Future<bool> deleteById(String noteId);

  Future<bool> updateById(String noteId, void Function(Note note) update);
}
