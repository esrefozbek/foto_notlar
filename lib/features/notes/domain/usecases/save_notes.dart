import '../entities/note.dart';
import '../repositories/note_repository.dart';

class SaveNotes {
  const SaveNotes(this._repository);

  final NoteRepository _repository;

  Future<void> call(List<Note> notes) => _repository.saveAll(notes);
}
