import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../domain/entities/note.dart';
import 'indexed_db_file_store_stub.dart'
    if (dart.library.js_interop) 'indexed_db_file_store_web.dart'
    as indexed_db;

const _webFilePrefix = 'indexeddb://';

typedef MediaFileFingerprint = ({int sizeBytes, String sha256});

class NoteFileStorage {
  @visibleForTesting
  static Future<Directory> Function()? documentsDirectoryOverride;
  static final Map<String, MediaFileFingerprint> _fingerprintCache = {};
  static final Map<MediaFileFingerprint, String> _pathByFingerprint = {};
  static final Map<String, int> _webFileSizeCache = {};

  static Future<String> saveNoteText(String noteId, String content) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    if (kIsWeb) {
      final key = _webPath('text', noteId, 'txt');
      await indexed_db.writeBytes(key, bytes);
      return key;
    }

    final directory = await _directory('text');
    final file = File(
      '${directory.path}${Platform.pathSeparator}${_safeId(noteId)}.txt',
    );
    if (await file.exists() && await file.readAsString() == content) {
      return file.path;
    }
    await _writeAtomically(file, bytes);
    return file.path;
  }

  static Future<String> saveAttachment(
    String category,
    String extension,
    String assetId,
    List<int> bytes,
  ) async {
    final normalizedExtension = _extension(extension, '');
    if (kIsWeb) {
      final key = _webPath(category, assetId, normalizedExtension);
      _forgetFingerprint(key);
      await indexed_db.writeBytes(key, Uint8List.fromList(bytes));
      _webFileSizeCache[key] = bytes.length;
      return key;
    }

    final directory = await _directory(category);
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '${_safeId(assetId)}'
      '${normalizedExtension.isEmpty ? '' : '.$normalizedExtension'}',
    );
    if (await file.exists()) return file.path;
    await _writeAtomically(file, bytes);
    return file.path;
  }

  static Future<String> saveAttachmentStream(
    String category,
    String extension,
    String assetId,
    Stream<List<int>> chunks,
  ) async {
    final normalizedExtension = _extension(extension, '');
    if (kIsWeb) {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in chunks) {
        bytes.add(chunk);
      }
      return saveAttachment(
        category,
        normalizedExtension,
        assetId,
        bytes.takeBytes(),
      );
    }

    final directory = await _directory(category);
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '${_safeId(assetId)}'
      '${normalizedExtension.isEmpty ? '' : '.$normalizedExtension'}',
    );
    if (await file.exists()) {
      throw FileSystemException(
        'A file already exists at the import path.',
        file.path,
      );
    }

    final temporary = File('${file.path}.tmp');
    final sink = temporary.openWrite();
    try {
      await sink.addStream(chunks);
      await sink.flush();
    } catch (error, stackTrace) {
      try {
        await sink.close();
      } catch (_) {}
      if (await temporary.exists()) await temporary.delete();
      Error.throwWithStackTrace(error, stackTrace);
    }
    await sink.close();
    await _replaceAtomically(temporary, file);
    return file.path;
  }

  static Future<String> importFile(
    String category,
    String extension,
    String assetId, {
    String? sourcePath,
    List<int>? bytes,
  }) async {
    if (kIsWeb || sourcePath == null || sourcePath.isEmpty) {
      if (bytes == null) {
        throw ArgumentError(
          'Media bytes are required when no file path exists.',
        );
      }
      return saveAttachment(category, extension, assetId, bytes);
    }

    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
        'Selected media file does not exist.',
        sourcePath,
      );
    }
    final normalizedExtension = _extension(extension, '');
    final directory = await _directory(category);
    final target = File(
      '${directory.path}${Platform.pathSeparator}'
      '${_safeId(assetId)}'
      '${normalizedExtension.isEmpty ? '' : '.$normalizedExtension'}',
    );
    if (await target.exists()) return target.path;

    final temporary = File('${target.path}.tmp');
    final sink = temporary.openWrite();
    await sink.addStream(source.openRead());
    await sink.flush();
    await sink.close();
    await _replaceAtomically(temporary, target);
    return target.path;
  }

  static Future<Uint8List> readBytes(String path) async {
    if (path.startsWith(_webFilePrefix)) {
      return indexed_db.readBytes(path);
    }
    return File(path).readAsBytes();
  }

  /// Copies a managed attachment under a user-selected filename while
  /// preserving its existing extension and leaving the source untouched.
  static Future<String> copyAttachmentWithName(
    String path,
    String requestedName,
  ) async {
    final normalizedPath = path.replaceAll('\\', '/');
    final sourceName = normalizedPath.split('/').last;
    final extensionIndex = sourceName.lastIndexOf('.');
    final extension = extensionIndex > 0
        ? sourceName.substring(extensionIndex)
        : '';
    var baseName = requestedName.trim();
    if (extension.isNotEmpty &&
        baseName.toLowerCase().endsWith(extension.toLowerCase())) {
      baseName = baseName.substring(0, baseName.length - extension.length);
    }
    baseName = _safeFileName(baseName);
    if (baseName.isEmpty) {
      throw ArgumentError.value(requestedName, 'requestedName');
    }
    final targetName = '$baseName$extension';

    if (path.startsWith(_webFilePrefix)) {
      final directoryEnd = path.lastIndexOf('/');
      final targetPath = '${path.substring(0, directoryEnd + 1)}$targetName';
      if (targetPath == path) return path;
      try {
        await indexed_db.readBytes(targetPath);
        throw FileSystemException(
          'Bu adla başka bir ek zaten var.',
          targetPath,
        );
      } on StateError {
        // The target key is unused; continue with a copy.
      }
      await indexed_db.writeBytes(targetPath, await indexed_db.readBytes(path));
      return targetPath;
    }

    final source = File(path);
    if (!await source.exists()) {
      throw FileSystemException('Ek dosyası bulunamadı.', path);
    }
    final target = File(
      '${source.parent.path}${Platform.pathSeparator}$targetName',
    );
    if (target.path == source.path) return path;
    if (await target.exists()) {
      throw FileSystemException(
        'Bu adla başka bir ek zaten var.',
        target.path,
      );
    }
    await source.copy(target.path);
    return target.path;
  }

  static Future<int> fileSize(String path) async {
    final cached = _fingerprintCache[path];
    if (cached != null) {
      if (path.startsWith(_webFilePrefix)) return cached.sizeBytes;
      if (await File(path).exists()) return cached.sizeBytes;
      _forgetFingerprint(path);
      throw FileSystemException('Stored media was not found.', path);
    }
    if (path.startsWith(_webFilePrefix)) {
      final cachedSize = _webFileSizeCache[path];
      if (cachedSize != null) return cachedSize;
      final size = (await indexed_db.readBytes(path)).length;
      _webFileSizeCache[path] = size;
      return size;
    }
    return File(path).length();
  }

  static Future<MediaFileFingerprint> fingerprintInput({
    String? sourcePath,
    List<int>? bytes,
  }) async {
    if (!kIsWeb && sourcePath != null && sourcePath.isNotEmpty) {
      final source = File(sourcePath);
      if (!await source.exists()) {
        throw FileSystemException(
          'Selected media file does not exist.',
          sourcePath,
        );
      }
      final digest = await sha256.bind(source.openRead()).first;
      return (sizeBytes: await source.length(), sha256: digest.toString());
    }
    if (bytes == null) {
      throw ArgumentError('Media bytes are required when no file path exists.');
    }
    return (sizeBytes: bytes.length, sha256: sha256.convert(bytes).toString());
  }

  static Future<MediaFileFingerprint> fingerprintPath(String path) async {
    final cached = _fingerprintCache[path];
    if (cached != null) return cached;

    late final MediaFileFingerprint fingerprint;
    if (path.startsWith(_webFilePrefix)) {
      final bytes = await indexed_db.readBytes(path);
      fingerprint = (
        sizeBytes: bytes.length,
        sha256: sha256.convert(bytes).toString(),
      );
    } else {
      final file = File(path);
      final size = await file.length();
      final digest = await sha256.bind(file.openRead()).first;
      fingerprint = (sizeBytes: size, sha256: digest.toString());
    }
    _fingerprintCache[path] = fingerprint;
    if (path.startsWith(_webFilePrefix)) {
      _webFileSizeCache[path] = fingerprint.sizeBytes;
    }
    _pathByFingerprint.putIfAbsent(fingerprint, () => path);
    return fingerprint;
  }

  static String? cachedPathForFingerprint(MediaFileFingerprint fingerprint) =>
      _pathByFingerprint[fingerprint];

  static void rememberFingerprint(
    String path,
    MediaFileFingerprint fingerprint,
  ) {
    final previous = _fingerprintCache[path];
    if (previous != null && previous != fingerprint) {
      if (_pathByFingerprint[previous] == path) {
        _pathByFingerprint.remove(previous);
      }
    }
    _fingerprintCache[path] = fingerprint;
    if (path.startsWith(_webFilePrefix)) {
      _webFileSizeCache[path] = fingerprint.sizeBytes;
    }
    _pathByFingerprint.putIfAbsent(fingerprint, () => path);
  }

  static void _forgetFingerprint(String path) {
    final fingerprint = _fingerprintCache.remove(path);
    _webFileSizeCache.remove(path);
    if (fingerprint != null && _pathByFingerprint[fingerprint] == path) {
      _pathByFingerprint.remove(fingerprint);
    }
  }

  static Future<String> readText(String path) async =>
      utf8.decode(await readBytes(path));

  static Future<void> persistNoteContent(Note note) async {
    if (note.textBlocks.isNotEmpty) {
      note.content = combineNoteTextBlocks(note.textBlocks);
    }
    note.contentFilePath = note.content.isEmpty
        ? ''
        : await saveNoteText(note.id, note.content);
  }

  static Set<String> pathsForNotes(Iterable<Note> notes) {
    return {
      for (final note in notes) ...[
        if (note.contentFilePath.isNotEmpty) note.contentFilePath,
        ...note.imagesFilePaths,
        if (note.backgroundImagePath?.isNotEmpty ?? false)
          note.backgroundImagePath!,
        ...note.audios.map((item) => item.filePath),
        ...note.documents.map((item) => item.filePath),
        ...note.videos.map((item) => item.filePath),
        ...note.videos.map((item) => item.thumbnailFilePath),
      ],
    }..remove('');
  }

  static Set<String> mediaPathsForNotes(Iterable<Note> notes) {
    return {
      for (final note in notes) ...[
        ...note.imagesFilePaths,
        if (note.backgroundImagePath?.isNotEmpty ?? false)
          note.backgroundImagePath!,
        ...note.audios.map((item) => item.filePath),
        ...note.documents.map((item) => item.filePath),
        ...note.videos.map((item) => item.filePath),
      ],
    }..remove('');
  }

  static Future<void> deleteUnreferenced(
    Set<String> previousPaths,
    Set<String> currentPaths,
  ) async {
    final unreferencedPaths = previousPaths.difference(currentPaths);
    if (kIsWeb) {
      await indexed_db.deleteKeys(
        unreferencedPaths.where((path) => path.startsWith(_webFilePrefix)),
      );
      for (final path in unreferencedPaths) {
        _forgetFingerprint(path);
      }
      return;
    }

    final documents = await _documentsDirectory();
    final managedRoots = ['text', 'media', 'pdf', 'documents', 'app_settings']
        .map(
          (folder) =>
              '${documents.path}${Platform.pathSeparator}$folder'
              '${Platform.pathSeparator}',
        )
        .toList();
    for (final path in unreferencedPaths) {
      if (managedRoots.any(path.startsWith)) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      _forgetFingerprint(path);
    }
  }

  static Future<String> createObjectUrl(String path) async {
    if (!kIsWeb || !path.startsWith(_webFilePrefix)) {
      throw ArgumentError.value(
        path,
        'path',
        'Expected a Web media reference.',
      );
    }
    return indexed_db.createObjectUrl(path);
  }

  static void releaseObjectUrl(String url) {
    if (kIsWeb) indexed_db.revokeObjectUrl(url);
  }

  static Future<bool> openFile(String path) async {
    if (!kIsWeb || !path.startsWith(_webFilePrefix)) return false;
    return indexed_db.openFile(path);
  }

  static Future<Directory> _directory(String folder) async {
    final documents = await _documentsDirectory();
    final parts = folder.split('/');
    var directory = documents;
    for (final part in parts) {
      directory = Directory('${directory.path}${Platform.pathSeparator}$part');
    }
    await directory.create(recursive: true);
    return directory;
  }

  static Future<Directory> _documentsDirectory() =>
      documentsDirectoryOverride?.call() ?? getApplicationDocumentsDirectory();

  static Future<void> _writeAtomically(File file, List<int> bytes) async {
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await _replaceAtomically(temporary, file);
  }

  static Future<void> _replaceAtomically(File temporary, File target) async {
    final backup = File('${target.path}.bak');
    if (await backup.exists()) await backup.delete();
    if (await target.exists()) await target.rename(backup.path);
    try {
      await temporary.rename(target.path);
      if (await backup.exists()) await backup.delete();
    } catch (_) {
      if (await backup.exists() && !await target.exists()) {
        await backup.rename(target.path);
      }
      rethrow;
    }
  }

  static String _webPath(String category, String id, String extension) {
    final safeExtension = extension.isEmpty ? '' : '.$extension';
    return '$_webFilePrefix$category/${_safeId(id)}$safeExtension';
  }

  static String _safeId(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static String _safeFileName(String value) {
    var safe = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (RegExp(r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
            caseSensitive: false)
        .hasMatch(safe)) {
      safe = '_$safe';
    }
    if (safe.length > 120) safe = safe.substring(0, 120).trim();
    return safe;
  }

  static String _extension(String extension, String fallback) {
    final sanitized = extension.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    return sanitized.isEmpty ? fallback : sanitized;
  }
}
