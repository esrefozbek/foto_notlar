import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/data/datasources/local/note_file_storage.dart';
import 'package:foto_notlar/features/notes/domain/entities/note.dart';
import 'package:foto_notlar/services/media_import_service.dart';

void main() {
  late Directory filesDirectory;

  setUp(() async {
    filesDirectory = await Directory.systemTemp.createTemp(
      'foto-notlar-media-import-',
    );
    NoteFileStorage.documentsDirectoryOverride = () async => filesDirectory;
  });

  tearDown(() async {
    NoteFileStorage.documentsDirectoryOverride = null;
    await filesDirectory.delete(recursive: true);
  });

  test('reuses identical content already stored in another note', () async {
    const bytes = [1, 2, 3, 4];
    final existingPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'm4a',
      'existing-audio',
      bytes,
    );
    final existingNote = _note(
      'existing-note',
      audios: [
        AudioItem(
          id: 'existing-item',
          name: 'Original name.m4a',
          filePath: existingPath,
          durationSeconds: 0,
        ),
      ],
    );
    var storeCalls = 0;
    final service = MediaImportService(
      loadNotes: () async => [existingNote],
      storeFile: (category, extension, assetId, {sourcePath, bytes}) async {
        storeCalls++;
        return 'unexpected-new-path';
      },
    );

    final result = await service.importFile(
      'media/audio',
      'mp3',
      'second-audio',
      bytes: bytes,
    );

    expect(result.filePath, existingPath);
    expect(result.alreadyInCurrentNote, isFalse);
    expect(storeCalls, 0);
  });

  test('does not add identical content twice to the current note', () async {
    const bytes = [8, 9, 10];
    final existingPath = await NoteFileStorage.saveAttachment(
      'media/images',
      'jpg',
      'existing-image',
      bytes,
    );
    final service = MediaImportService(
      loadNotes: () async => const [],
      storeFile: (category, extension, assetId, {sourcePath, bytes}) async =>
          'unexpected-new-path',
    );

    final result = await service.importFile(
      'media/images',
      'png',
      'duplicate-image',
      bytes: bytes,
      currentNotePaths: [existingPath],
    );

    expect(result.filePath, existingPath);
    expect(result.alreadyInCurrentNote, isTrue);
  });

  test('reuses a newly imported file before its note is saved', () async {
    const bytes = [11, 12, 13];
    var storeCalls = 0;
    final service = MediaImportService(
      loadNotes: () async => const [],
      storeFile: (category, extension, assetId, {sourcePath, bytes}) async {
        storeCalls++;
        return NoteFileStorage.saveAttachment(
          category,
          extension,
          assetId,
          bytes!,
        );
      },
    );

    final first = await service.importFile(
      'media/audio',
      'm4a',
      'first-import',
      bytes: bytes,
    );
    final second = await service.importFile(
      'media/audio',
      'm4a',
      'second-import',
      bytes: bytes,
    );

    expect(await File(first.filePath).exists(), isTrue);
    expect(second.filePath, first.filePath);
    expect(second.alreadyInCurrentNote, isFalse);
    expect(storeCalls, 1);
  });

  test('keeps different content separate', () async {
    final existingPath = await NoteFileStorage.saveAttachment(
      'media/documents',
      'txt',
      'existing-document',
      [1, 2, 3],
    );
    final service = MediaImportService(
      loadNotes: () async => [
        _note(
          'existing-note',
          documents: [
            DocumentItem(
              id: 'existing-item',
              name: 'existing.txt',
              extension: 'txt',
              sizeBytes: 3,
              filePath: existingPath,
            ),
          ],
        ),
      ],
      storeFile: (category, extension, assetId, {sourcePath, bytes}) async =>
          'new-document-path',
    );

    final result = await service.importFile(
      'documents',
      'txt',
      'new-document',
      bytes: [1, 2, 4],
    );

    expect(result.filePath, 'new-document-path');
    expect(result.alreadyInCurrentNote, isFalse);
  });

  test('detects identical content during a note transfer', () async {
    const bytes = [21, 22, 23];
    final targetPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'm4a',
      'target-audio',
      bytes,
    );
    final incomingPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'mp3',
      'incoming-audio',
      bytes,
    );
    final service = MediaImportService(loadNotes: () async => const []);

    final hasDuplicate = await service.hasDuplicateContentInNote(
      targetNote: _note(
        'target-note',
        audios: [
          AudioItem(
            id: 'target-item',
            name: 'Audio',
            filePath: targetPath,
            durationSeconds: 0,
          ),
        ],
      ),
      incomingPaths: [incomingPath],
    );

    expect(hasDuplicate, isTrue);
  });

  test('allows a transfer when target content is different', () async {
    final targetPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'm4a',
      'target-different-audio',
      [31, 32, 33],
    );
    final incomingPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'm4a',
      'incoming-different-audio',
      [31, 32, 34],
    );
    final service = MediaImportService(loadNotes: () async => const []);

    final hasDuplicate = await service.hasDuplicateContentInNote(
      targetNote: _note(
        'target-note',
        audios: [
          AudioItem(
            id: 'target-item',
            name: 'Audio',
            filePath: targetPath,
            durationSeconds: 0,
          ),
        ],
      ),
      incomingPaths: [incomingPath],
    );

    expect(hasDuplicate, isFalse);
  });

  test('detects the same source path selected more than once', () async {
    final incomingPath = await NoteFileStorage.saveAttachment(
      'media/audio',
      'm4a',
      'repeated-source-audio',
      [41, 42, 43],
    );
    final service = MediaImportService(loadNotes: () async => const []);

    final hasDuplicate = await service.hasDuplicateContentInNote(
      targetNote: _note('target-note'),
      incomingPaths: [incomingPath, incomingPath],
    );

    expect(hasDuplicate, isTrue);
  });
}

Note _note(
  String id, {
  List<AudioItem> audios = const [],
  List<DocumentItem> documents = const [],
}) => Note(
  id: id,
  title: id,
  content: '',
  createdAt: DateTime(2025),
  updatedAt: DateTime(2025),
  audios: audios,
  documents: documents,
);
