import 'dart:io';
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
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

  test(
    'stores multiple text block bodies and restores their aggregate',
    () async {
      final note = Note(
        id: 'multi-block-note',
        title: 'Several sections',
        content: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        textBlocks: [
          NoteTextBlock(id: 'one', title: 'One', content: 'First body'),
          NoteTextBlock(id: 'two', title: 'Two', content: 'Second body'),
        ],
      );

      await repository.saveAll([note]);

      final loaded = (await repository.getAll()).single;
      expect(loaded.textBlocks.map((block) => block.title), ['One', 'Two']);
      expect(loaded.content, 'One\n\nFirst body\n\nTwo\n\nSecond body');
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

  test('exports a readable snapshot of the current SQLite database', () async {
    final note = Note(
      id: 'exported-note',
      title: 'Exported note',
      content: '',
      createdAt: DateTime(2025),
      updatedAt: DateTime(2025),
    );
    await database.notesDao.replaceAll([note]);
    final destination =
        '${filesDirectory.path}${Platform.pathSeparator}export.sqlite';

    await database.exportSqliteDatabaseTo(destination);
    final previousWarningSetting =
        driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    late final AppDatabase exportedDatabase;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    try {
      exportedDatabase = AppDatabase(NativeDatabase(File(destination)));
    } finally {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases =
          previousWarningSetting;
    }
    try {
      expect(
        (await exportedDatabase.notesDao.getAll()).single.title,
        note.title,
      );
    } finally {
      await exportedDatabase.close();
    }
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

  test('saveOne and deleteById manage a single note without touching others', () async {
    final first = Note(
      id: 'note-1',
      title: 'First',
      content: 'First body',
      createdAt: DateTime(2025, 1, 1),
      updatedAt: DateTime(2025, 1, 1),
    );
    final second = Note(
      id: 'note-2',
      title: 'Second',
      content: 'Second body',
      createdAt: DateTime(2025, 1, 2),
      updatedAt: DateTime(2025, 1, 2),
    );

    await repository.saveOne(first);
    await repository.saveOne(second);
    final loaded = await repository.getAll();
    expect(loaded.map((n) => n.id), containsAll(['note-1', 'note-2']));

    expect(await repository.deleteById('note-1'), isTrue);
    expect(await repository.deleteById('missing'), isFalse);
    final remaining = await repository.getAll();
    expect(remaining.map((n) => n.id).toList(), ['note-2']);
  });
}
