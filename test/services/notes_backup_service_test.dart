import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/data/datasources/local/note_file_storage.dart';
import 'package:foto_notlar/features/notes/domain/entities/note.dart';
import 'package:foto_notlar/services/notes_backup_service.dart';

void main() {
  late Directory filesDirectory;

  setUp(() async {
    filesDirectory = await Directory.systemTemp.createTemp(
      'foto-notlar-backup-test-',
    );
    NoteFileStorage.documentsDirectoryOverride = () async => filesDirectory;
  });

  tearDown(() async {
    NoteFileStorage.documentsDirectoryOverride = null;
    await filesDirectory.delete(recursive: true);
  });

  test(
    'round-trips notes and their attached files in encrypted backup',
    () async {
      final attachment = await NoteFileStorage.saveAttachment(
        'media/images',
        'png',
        'backup-source-image',
        [1, 2, 3, 4, 5],
      );
      final backgroundImage = await NoteFileStorage.saveAttachment(
        'app_settings/backgrounds',
        'png',
        'backup-source-background',
        [6, 7, 8, 9],
      );
      final note = Note(
        id: 'backup-note',
        title: 'Private note',
        content: 'Private note content',
        createdAt: DateTime(2025, 1, 2),
        updatedAt: DateTime(2025, 1, 3),
        imagesFilePaths: [attachment],
        backgroundImagePath: backgroundImage,
        coverThumbnailPath: attachment,
        textBlocks: [
          NoteTextBlock(
            id: 'backup-block',
            title: 'Details',
            content: '**Private markdown**',
            titleColorValue: 0xFF123456,
            textColorValue: 0xFF654321,
          ),
        ],
      );

      final backup = await NotesBackupService.createBackupBytes([
        note,
      ], 'correct horse battery');
      final result = await NotesBackupService.restoreBackupBytes(
        bytes: backup,
        password: 'correct horse battery',
        existingNotes: const [],
        mode: BackupImportMode.replace,
        saveNotes: (_) async {},
      );

      expect(result.notes, hasLength(1));
      final restored = result.notes.single;
      expect(restored.title, 'Private note');
      expect(restored.content, 'Private note content');
      expect(restored.textBlocks.single.title, 'Details');
      expect(restored.textBlocks.single.content, '**Private markdown**');
      expect(restored.textBlocks.single.titleColorValue, 0xFF123456);
      expect(restored.textBlocks.single.textColorValue, 0xFF654321);
      expect(restored.imagesFilePaths, hasLength(1));
      expect(restored.coverThumbnailPath, restored.imagesFilePaths.single);
      expect(restored.backgroundImagePath, isNot(backgroundImage));
      expect(
        await File(restored.backgroundImagePath!).readAsBytes(),
        [6, 7, 8, 9],
      );
      expect(await File(restored.imagesFilePaths.single).readAsBytes(), [
        1,
        2,
        3,
        4,
        5,
      ]);
    },
  );

  test(
    'rejects a wrong password and a modified asset without saving notes',
    () async {
      final attachment = await NoteFileStorage.saveAttachment(
        'media/images',
        'png',
        'backup-tamper-image',
        [10, 20, 30, 40],
      );
      final note = Note(
        id: 'protected-note',
        title: 'Protected',
        content: '',
        createdAt: DateTime(2025),
        updatedAt: DateTime(2025),
        imagesFilePaths: [attachment],
      );
      final backup = await NotesBackupService.createBackupBytes([
        note,
      ], 'correct horse battery');
      var saveCalls = 0;

      await expectLater(
        NotesBackupService.restoreBackupBytes(
          bytes: backup,
          password: 'wrong password',
          existingNotes: const [],
          mode: BackupImportMode.replace,
          saveNotes: (_) async {
            saveCalls++;
          },
        ),
        throwsA(isA<BackupWrongPasswordException>()),
      );

      final modifiedBackup = Uint8List.fromList(backup);
      modifiedBackup[modifiedBackup.length - 1] ^= 1;
      await expectLater(
        NotesBackupService.restoreBackupBytes(
          bytes: modifiedBackup,
          password: 'correct horse battery',
          existingNotes: const [],
          mode: BackupImportMode.replace,
          saveNotes: (_) async {
            saveCalls++;
          },
        ),
        throwsA(isA<InvalidBackupException>()),
      );

      expect(saveCalls, 0);
    },
  );
}
