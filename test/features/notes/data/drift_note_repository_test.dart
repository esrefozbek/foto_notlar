import 'dart:io';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/data/datasources/local/app_database.dart';
import 'package:foto_notlar/features/notes/data/datasources/local/note_file_storage.dart';
import 'package:foto_notlar/features/notes/data/repositories/drift_note_repository.dart';
import 'package:foto_notlar/features/notes/domain/entities/note.dart';

void main() {
  late AppDatabase database;
  late DriftNoteRepository repository;
  late Directory filesDirectory;

  setUp(() async {
    filesDirectory = await Directory.systemTemp.createTemp('foto-notlar-test-');
    NoteFileStorage.documentsDirectoryOverride = () async => filesDirectory;
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftNoteRepository(database);
  });

  tearDown(() async {
    await database.close();
    await filesDirectory.delete(recursive: true);
    NoteFileStorage.documentsDirectoryOverride = null;
  });

  test(
    'stores note text in a file and only persists its path in Drift',
    () async {
      final note = Note(
        id: 'text-note',
        title: 'Text',
        content: 'Stored outside SQLite',
        createdAt: DateTime(2025),
        updatedAt: DateTime(2025),
      );

      await repository.saveAll([note]);

      final stored = (await database.notesDao.getAll()).single;
      expect(stored.content, isEmpty);
      expect(stored.contentFilePath, isNotEmpty);
      expect(await File(stored.contentFilePath).readAsString(), note.content);

      final loaded = (await repository.getAll()).single;
      expect(loaded.content, note.content);
      expect(loaded.contentFilePath, stored.contentFilePath);
    },
  );

  test('replacing all notes can persist an empty list', () async {
    final note = Note(
      id: 'note-to-delete',
      title: 'Delete me',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    await repository.saveAll([note]);

    await repository.saveAll([]);

    expect(await repository.getAll(), isEmpty);
  });

  test('updates a note by id and reports missing notes', () async {
    final note = Note(
      id: 'editable-note',
      title: 'Before',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    await repository.saveAll([note]);

    final updated = await repository.updateById('editable-note', (target) {
      target.title = 'After';
    });
    final missing = await repository.updateById('missing', (target) {
      target.title = 'Unexpected';
    });

    expect(updated, isTrue);
    expect(missing, isFalse);
    expect((await repository.getAll()).single.title, 'After');
  });

  test('returns pinned notes before unpinned notes', () async {
    final earlierUnpinned = Note(
      id: 'unpinned',
      title: 'Unpinned',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2026),
    );
    final olderPinned = Note(
      id: 'pinned',
      title: 'Pinned',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
      isPinned: true,
    );
    await repository.saveAll([earlierUnpinned, olderPinned]);

    expect((await repository.getAll()).map((note) => note.id), [
      'pinned',
      'unpinned',
    ]);
  });

  test('keeps shared media until the last note reference is removed', () async {
    final sharedPath = await NoteFileStorage.saveAttachment(
      'media/images',
      'png',
      'shared-image',
      utf8.encode('shared image bytes'),
    );
    final source = Note(
      id: 'source',
      title: 'Source',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
      imagesFilePaths: [sharedPath],
    );
    await repository.saveAll([source]);
    final savedSource = (await repository.getAll()).single;

    final copy = Note(
      id: 'copy',
      title: 'Copy',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
      imagesFilePaths: [sharedPath],
    );
    await repository.saveAll([savedSource, copy]);
    await repository.saveAll([copy]);
    expect(await File(sharedPath).exists(), isTrue);

    await repository.saveAll([]);
    expect(await File(sharedPath).exists(), isFalse);
  });
}
