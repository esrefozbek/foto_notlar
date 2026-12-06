import '../entities/note.dart';

abstract interface class NoteRepository {
  Future<List<Note>> getAll();

  Future<void> saveAll(List<Note> notes);

  Future<bool> updateById(String noteId, void Function(Note note) update);
}
