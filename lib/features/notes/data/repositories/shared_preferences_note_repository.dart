import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/note.dart';
import '../../domain/repositories/note_repository.dart';
import '../datasources/local/note_file_storage.dart';

class SharedPreferencesNoteRepository implements NoteRepository {
  static const String _storageKey = 'saved_photo_notes';

  @override
  Future<List<Note>> getAll() async {
    final preferences = await SharedPreferences.getInstance();
    final source = preferences.getString(_storageKey);
    if (source == null || source.trim().isEmpty) return [];

    final decoded = jsonDecode(source);
    if (decoded is! List) {
      throw const FormatException('Stored note data must be a JSON list.');
    }
    final notes = decoded
        .whereType<Map<String, dynamic>>()
        .map(Note.fromMap)
        .toList();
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
    final previousPaths = NoteFileStorage.pathsForNotes(await getAll());
    for (final note in notes) {
      await NoteFileStorage.persistNoteContent(note);
    }
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(notes.map((note) => note.toMap()).toList()),
    );
    if (!saved) {
      throw StateError('SharedPreferences could not save the notes.');
    }
    await NoteFileStorage.deleteUnreferenced(
      previousPaths,
      NoteFileStorage.pathsForNotes(notes),
    );
  }

  @override
  Future<void> saveOne(Note note) async {
    final notes = await getAll();
    final index = notes.indexWhere((item) => item.id == note.id);
    if (index == -1) {
      notes.insert(0, note);
    } else {
      notes[index] = note;
    }
    await saveAll(notes);
  }

  @override
  Future<bool> deleteById(String noteId) async {
    final notes = await getAll();
    final initialLength = notes.length;
    notes.removeWhere((item) => item.id == noteId);
    if (notes.length == initialLength) return false;
    await saveAll(notes);
    return true;
  }

  @override
  Future<bool> updateById(
    String noteId,
    void Function(Note note) update,
  ) async {
    final notes = await getAll();
    final index = notes.indexWhere((note) => note.id == noteId);
    if (index == -1) return false;

    update(notes[index]);
    await saveAll(notes);
    return true;
  }
}
