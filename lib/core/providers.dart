import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/notes/domain/entities/note.dart';
import '../services/app_theme_controller.dart';
import '../services/note_storage.dart';

/// Central Riverpod providers for the app.
///
/// Migration status: `main.dart` is wrapped in [ProviderScope];
/// `PhotoNotesApp` watches [appThemeControllerProvider], `ArchiveScreen`
/// consumes [notesProvider], and `HomeScreen` loads notes through
/// [notesProvider] and routes pin/archive/delete/add/edit/duplicate/reorder
/// mutations through its notifier. Backup import/export and read-only helper
/// scans still use [NoteStorage] directly. Migrate one step at a time and
/// verify with `flutter analyze` after each step.

/// Wraps the existing [AppThemeController] singleton so widgets can watch it
/// from Riverpod without duplicating the palette logic.
final appThemeControllerProvider = ChangeNotifierProvider<AppThemeController>(
  (ref) => AppThemeController.instance,
);

/// Single source of truth for the note list.
///
/// Uses [NoteStorage]'s static API (the repository itself is platform-selected
/// inside NoteStorage: Drift on native, SharedPreferences on web).
final notesProvider = AsyncNotifierProvider<NotesNotifier, List<Note>>(
  NotesNotifier.new,
);

class NotesNotifier extends AsyncNotifier<List<Note>> {
  @override
  Future<List<Note>> build() => NoteStorage.loadNotes();

  /// Reload all notes from storage.
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(NoteStorage.loadNotes);
  }

  /// Persist a single note, then refresh the list.
  Future<void> save(Note note) async {
    await NoteStorage.saveNote(note);
    await refresh();
  }

  /// Persist the full list (reorder, duplicate, quick insert), then refresh.
  Future<bool> saveAll(List<Note> notes) async {
    final saved = await NoteStorage.saveNotes(notes);
    if (saved) await refresh();
    return saved;
  }

  /// Delete a note by id, then refresh the list.
  Future<bool> delete(String noteId) async {
    final deleted = await NoteStorage.deleteNoteById(noteId);
    if (deleted) await refresh();
    return deleted;
  }

  /// Apply an update to one note by id, then refresh the list.
  ///
  /// NOTE: Named `updateNote`, not `update`: Riverpod's [AsyncNotifier] base
  /// class already declares `update(...)`, so using the same name causes an
  /// "invalid override" compile error.
  Future<bool> updateNote(
    String noteId,
    void Function(Note note) mutate,
  ) async {
    final updated = await NoteStorage.updateNoteById(noteId, mutate);
    if (updated) await refresh();
    return updated;
  }
}

/// Current search query. Screens can watch this instead of local `setState`.
final searchQueryProvider = StateProvider<String>((ref) => '');
