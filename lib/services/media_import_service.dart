import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../features/notes/domain/entities/note.dart';
import 'note_storage.dart';

typedef MediaFileImporter = Future<String> Function(
  String category,
  String extension,
  String assetId, {
  String? sourcePath,
  List<int>? bytes,
});

class MediaImportResult {
  const MediaImportResult({
    required this.filePath,
    required this.alreadyInCurrentNote,
  });

  final String filePath;
  final bool alreadyInCurrentNote;
}

class MediaImportService {
  MediaImportService({
    Future<List<Note>> Function()? loadNotes,
    MediaFileImporter? storeFile,
  }) : _loadNotes = loadNotes ?? NoteStorage.loadNotes,
       _storeFile = storeFile ?? NoteFileStorage.importFile;

  final Future<List<Note>> Function() _loadNotes;
  final MediaFileImporter _storeFile;
  Future<void> _importQueue = Future<void>.value();

  Future<MediaImportResult> importFile(
    String category,
    String extension,
    String assetId, {
    String? sourcePath,
    List<int>? bytes,
    Iterable<String> currentNotePaths = const [],
  }) {
    return _synchronized(() async {
      final fingerprint = await NoteFileStorage.fingerprintInput(
        sourcePath: sourcePath,
        bytes: bytes,
      );
      final currentPaths = currentNotePaths
          .where((path) => path.isNotEmpty)
          .toSet();
      final cachedPath = NoteFileStorage.cachedPathForFingerprint(fingerprint);
      final storedPaths = NoteFileStorage.mediaPathsForNotes(
        await _loadNotes(),
      );
      final candidates = <String>[
        ...currentPaths,
        if (cachedPath != null && !currentPaths.contains(cachedPath))
          cachedPath,
        ...storedPaths.where((path) => !currentPaths.contains(path)),
      ];

      for (final path in candidates) {
        try {
          if (await NoteFileStorage.fileSize(path) != fingerprint.sizeBytes) {
            continue;
          }
          final existing = await NoteFileStorage.fingerprintPath(path);
          if (existing.sha256 == fingerprint.sha256) {
            return MediaImportResult(
              filePath: path,
              alreadyInCurrentNote: currentPaths.contains(path),
            );
          }
        } on FileSystemException catch (error) {
          debugPrint('Could not inspect stored media at $path: $error');
        } on StateError catch (error) {
          debugPrint('Could not inspect stored media at $path: $error');
        }
      }

      final path = await _storeFile(
        category,
        extension,
        assetId,
        sourcePath: sourcePath,
        bytes: bytes,
      );
      NoteFileStorage.rememberFingerprint(path, fingerprint);
      return MediaImportResult(filePath: path, alreadyInCurrentNote: false);
    });
  }

  Future<bool> hasDuplicateContentInNote({
    required Note targetNote,
    required Iterable<String> incomingPaths,
  }) async {
    final incomingPathList = incomingPaths
        .where((path) => path.isNotEmpty)
        .toList();
    final paths = incomingPathList.toSet();
    if (paths.length != incomingPathList.length) return true;

    final incomingFingerprints = <MediaFileFingerprint>{};
    for (final path in paths) {
      if (!incomingFingerprints.add(
        await NoteFileStorage.fingerprintPath(path),
      )) {
        return true;
      }
    }

    final targetPaths = NoteFileStorage.mediaPathsForNotes([targetNote]);
    if (paths.any(targetPaths.contains)) return true;

    final incomingSizes = incomingFingerprints
        .map((fingerprint) => fingerprint.sizeBytes)
        .toSet();
    for (final path in targetPaths) {
      if (!incomingSizes.contains(await NoteFileStorage.fileSize(path))) {
        continue;
      }
      if (incomingFingerprints.contains(
        await NoteFileStorage.fingerprintPath(path),
      )) {
        return true;
      }
    }
    return false;
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final operation = _importQueue.then((_) => action());
    _importQueue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Media import failed: $error');
      },
    );
    return operation;
  }
}

final mediaImportService = MediaImportService();
