import '../entities/note.dart';
import '../repositories/note_repository.dart';

class UpdateNoteById {
  const UpdateNoteById(this._repository);

  final NoteRepository _repository;

  Future<bool> call(String noteId, void Function(Note note) update) =>
      _repository.updateById(noteId, update);
}
