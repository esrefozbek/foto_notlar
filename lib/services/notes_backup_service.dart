import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../features/notes/domain/entities/note.dart';

enum BackupImportMode { merge, replace }

class BackupRestoreResult {
  const BackupRestoreResult({
    required this.notes,
    required this.addedNotes,
    required this.skippedNotes,
    required this.replacedExistingNotes,
  });

  final List<Note> notes;
  final List<Note> addedNotes;
  final int skippedNotes;
  final bool replacedExistingNotes;
}

class BackupWrongPasswordException implements Exception {
  const BackupWrongPasswordException();
}

class InvalidBackupException implements Exception {
  const InvalidBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NotesBackupService {
  static const int minimumPasswordLength = 10;
  static const int _formatVersion = 1;
  static const int _kdfIterations = 600000;
  static const int _chunkSize = 1024 * 1024;
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _tagLength = 16;
  static const int _headerLength = 33;
  static const int _maximumManifestLength = 16 * 1024 * 1024;
  static const int _maximumNoteCount = 100000;
  static const int _maximumAssetCount = 100000;
  static const List<int> _magic = [70, 78, 79, 84, 69, 83, 66, 75];

  static final AesGcm _cipher = AesGcm.with256bits();
  static final Pbkdf2 _keyDerivation = Pbkdf2.hmacSha256(
    iterations: _kdfIterations,
    bits: 256,
  );

  static Future<Uint8List> createBackupBytes(
    List<Note> notes,
    String password,
  ) async {
    final output = BytesBuilder(copy: false);
    await _writeBackup(notes, password, output.add);
    return output.takeBytes();
  }

  static Future<String> createBackupFile(
    List<Note> notes,
    String password,
  ) async {
    if (kIsWeb) {
      throw UnsupportedError('Web backups must be exported as bytes.');
    }

    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'foto-notlar-${DateTime.now().millisecondsSinceEpoch}.fnbackup',
    );
    final sink = file.openWrite();
    try {
      await _writeBackup(notes, password, sink.add);
      await sink.flush();
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
    await sink.close();
    return file.path;
  }

  static Future<void> deleteTemporaryBackup(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  static Future<BackupRestoreResult> restoreBackupBytes({
    required Uint8List bytes,
    required String password,
    required List<Note> existingNotes,
    required BackupImportMode mode,
    required Future<void> Function(List<Note>) saveNotes,
  }) async {
    Future<Uint8List> readAt(int offset, int length) async {
      if (offset < 0 || length < 0 || offset + length > bytes.length) {
        throw const InvalidBackupException('Yedek dosyası eksik veya bozuk.');
      }
      return Uint8List.sublistView(bytes, offset, offset + length);
    }

    return _restore(
      totalLength: bytes.length,
      readAt: readAt,
      password: password,
      existingNotes: existingNotes,
      mode: mode,
      saveNotes: saveNotes,
    );
  }

  static Future<BackupRestoreResult> restoreBackupStream({
    required Stream<List<int>> chunks,
    required String password,
    required List<Note> existingNotes,
    required BackupImportMode mode,
    required Future<void> Function(List<Note>) saveNotes,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError('Web backups must be imported as bytes.');
    }

    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'foto-notlar-import-${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    final sink = file.openWrite();
    try {
      await sink.addStream(chunks);
      await sink.flush();
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
    await sink.close();

    try {
      return await restoreBackupFile(
        path: file.path,
        password: password,
        existingNotes: existingNotes,
        mode: mode,
        saveNotes: saveNotes,
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  static Future<BackupRestoreResult> restoreBackupFile({
    required String path,
    required String password,
    required List<Note> existingNotes,
    required BackupImportMode mode,
    required Future<void> Function(List<Note>) saveNotes,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const InvalidBackupException('Seçilen yedek dosyası bulunamadı.');
    }

    final totalLength = await file.length();
    final handle = await file.open();
    try {
      Future<Uint8List> readAt(int offset, int length) async {
        if (offset < 0 || length < 0 || offset + length > totalLength) {
          throw const InvalidBackupException('Yedek dosyası eksik veya bozuk.');
        }
        await handle.setPosition(offset);
        return _readFully(handle, length);
      }

      return await _restore(
        totalLength: totalLength,
        readAt: readAt,
        password: password,
        existingNotes: existingNotes,
        mode: mode,
        saveNotes: saveNotes,
      );
    } finally {
      await handle.close();
    }
  }

  static Future<void> _writeBackup(
    List<Note> notes,
    String password,
    void Function(List<int>) write,
  ) async {
    if (password.length < minimumPasswordLength) {
      throw ArgumentError(
        'Yedek parolası en az $minimumPasswordLength karakter olmalıdır.',
      );
    }

    final assetPaths = _referencedPaths(notes).toList();
    final assetIds = <String, String>{};
    final assets = <_BackupAsset>[];
    for (var index = 0; index < assetPaths.length; index++) {
      final path = assetPaths[index];
      final id = 'asset-${index.toString().padLeft(8, '0')}';
      final size = await _assetSize(path);
      assetIds[path] = id;
      assets.add(
        _BackupAsset(id: id, size: size, extension: _extensionFromPath(path)),
      );
    }

    final manifest = <String, Object?>{
      'format': 'foto_notlar_backup',
      'version': _formatVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'notes': notes.map((note) => _portableNote(note, assetIds)).toList(),
      'assets': assets.map((asset) => asset.toMap()).toList(),
    };
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    if (manifestBytes.length > _maximumManifestLength) {
      throw const InvalidBackupException(
        'Not metaverisi yedek dosyası için çok büyük.',
      );
    }

    final salt = _secureRandomBytes(_saltLength);
    final header = _createHeader(salt);
    final secretKey = await _deriveKey(password, salt);
    write(header);

    final manifestNonce = _cipher.newNonce();
    final encryptedManifest = await _cipher.encrypt(
      manifestBytes,
      secretKey: secretKey,
      nonce: manifestNonce,
      aad: _manifestAad(header),
    );
    write(_uint32(manifestBytes.length));
    write(manifestNonce);
    write(encryptedManifest.cipherText);
    write(encryptedManifest.mac.bytes);

    for (var assetIndex = 0; assetIndex < assets.length; assetIndex++) {
      await _writeAsset(
        path: assetPaths[assetIndex],
        asset: assets[assetIndex],
        assetIndex: assetIndex,
        header: header,
        secretKey: secretKey,
        write: write,
      );
    }
  }

  static Future<void> _writeAsset({
    required String path,
    required _BackupAsset asset,
    required int assetIndex,
    required Uint8List header,
    required SecretKey secretKey,
    required void Function(List<int>) write,
  }) async {
    Future<void> encryptChunk(Uint8List clearText, int chunkIndex) async {
      final nonce = _cipher.newNonce();
      final box = await _cipher.encrypt(
        clearText,
        secretKey: secretKey,
        nonce: nonce,
        aad: _assetAad(header, assetIndex, chunkIndex, asset.size),
      );
      write(nonce);
      write(box.cipherText);
      write(box.mac.bytes);
    }

    if (kIsWeb) {
      final bytes = await NoteFileStorage.readBytes(path);
      if (bytes.length != asset.size) {
        throw FileSystemException('Yedeklenirken dosya değişti.', path);
      }
      var offset = 0;
      var chunkIndex = 0;
      while (offset < bytes.length) {
        final end = min(offset + _chunkSize, bytes.length);
        await encryptChunk(
          Uint8List.sublistView(bytes, offset, end),
          chunkIndex++,
        );
        offset = end;
      }
      return;
    }

    final file = File(path);
    final handle = await file.open();
    try {
      if (await file.length() != asset.size) {
        throw FileSystemException('Yedeklenirken dosya değişti.', path);
      }
      var remaining = asset.size;
      var chunkIndex = 0;
      while (remaining > 0) {
        final length = min(_chunkSize, remaining);
        final chunk = await _readFully(handle, length, path: path);
        await encryptChunk(chunk, chunkIndex++);
        remaining -= chunk.length;
      }
      if ((await handle.read(1)).isNotEmpty) {
        throw FileSystemException('Yedeklenirken dosya değişti.', path);
      }
    } finally {
      await handle.close();
    }
  }

  static Future<BackupRestoreResult> _restore({
    required int totalLength,
    required Future<Uint8List> Function(int, int) readAt,
    required String password,
    required List<Note> existingNotes,
    required BackupImportMode mode,
    required Future<void> Function(List<Note>) saveNotes,
  }) async {
    if (totalLength < _headerLength + 4 + _nonceLength + _tagLength) {
      throw const InvalidBackupException('Bu dosya tanınan bir yedek değil.');
    }
    if (password.isEmpty) {
      throw const BackupWrongPasswordException();
    }

    final header = await readAt(0, _headerLength);
    final salt = _validateHeader(header);
    final secretKey = await _deriveKey(password, salt);

    var offset = _headerLength;
    final manifestLength = _readUint32(await readAt(offset, 4));
    offset += 4;
    if (manifestLength > _maximumManifestLength) {
      throw const InvalidBackupException(
        'Yedek dosyasının manifesti izin verilen boyutu aşıyor.',
      );
    }

    final manifestNonce = await readAt(offset, _nonceLength);
    offset += _nonceLength;
    final manifestCipherText = await readAt(offset, manifestLength);
    offset += manifestLength;
    final manifestMac = Mac(await readAt(offset, _tagLength));
    offset += _tagLength;

    late final List<int> manifestBytes;
    try {
      manifestBytes = await _cipher.decrypt(
        SecretBox(manifestCipherText, nonce: manifestNonce, mac: manifestMac),
        secretKey: secretKey,
        aad: _manifestAad(header),
      );
    } on SecretBoxAuthenticationError {
      throw const BackupWrongPasswordException();
    }

    final manifest = _parseManifest(manifestBytes);
    final expectedLength = _expectedFileLength(offset, manifest.assets);
    if (expectedLength != totalLength) {
      throw const InvalidBackupException(
        'Yedek dosyasının uzunluğu beklenenle eşleşmiyor.',
      );
    }

    final existingIds = existingNotes.map((note) => note.id).toSet();
    final incomingNotes = manifest.notes;
    final addedNotes = mode == BackupImportMode.replace
        ? incomingNotes
        : incomingNotes
              .where((note) => !existingIds.contains(note.id))
              .toList();
    final skippedNotes = incomingNotes.length - addedNotes.length;
    final referencedAssetIds = _assetIdsForNotes(addedNotes);
    final stagedPaths = <String>{};
    final restoredPaths = <String, String>{};

    try {
      for (
        var assetIndex = 0;
        assetIndex < manifest.assets.length;
        assetIndex++
      ) {
        final asset = manifest.assets[assetIndex];
        final chunks = _decryptAsset(
          asset: asset,
          assetIndex: assetIndex,
          startOffset: offset,
          readAt: readAt,
          header: header,
          secretKey: secretKey,
        );
        offset += _encryptedAssetLength(asset.size);

        if (referencedAssetIds.contains(asset.id)) {
          final path = await NoteFileStorage.saveAttachmentStream(
            'media/imported',
            asset.extension,
            '${DateTime.now().microsecondsSinceEpoch}_$assetIndex',
            chunks,
          );
          stagedPaths.add(path);
          restoredPaths['backup-asset://${asset.id}'] = path;
        } else {
          await for (final _ in chunks) {
            // Authenticate assets belonging to skipped duplicate notes too.
          }
        }
      }

      if (offset != totalLength) {
        throw const InvalidBackupException(
          'Yedek dosyası beklenmedik veri içeriyor.',
        );
      }

      for (final note in addedNotes) {
        _restoreNotePaths(note, restoredPaths);
      }

      final resultNotes = mode == BackupImportMode.replace
          ? addedNotes
          : [...existingNotes, ...addedNotes];
      if (addedNotes.isNotEmpty || mode == BackupImportMode.replace) {
        await saveNotes(resultNotes);
      }

      return BackupRestoreResult(
        notes: resultNotes,
        addedNotes: addedNotes,
        skippedNotes: skippedNotes,
        replacedExistingNotes:
            mode == BackupImportMode.replace && existingNotes.isNotEmpty,
      );
    } catch (_) {
      if (stagedPaths.isNotEmpty) {
        await NoteFileStorage.deleteUnreferenced(stagedPaths, {});
      }
      rethrow;
    }
  }

  static Stream<Uint8List> _decryptAsset({
    required _BackupAsset asset,
    required int assetIndex,
    required int startOffset,
    required Future<Uint8List> Function(int, int) readAt,
    required Uint8List header,
    required SecretKey secretKey,
  }) async* {
    var offset = startOffset;
    var remaining = asset.size;
    var chunkIndex = 0;
    while (remaining > 0) {
      final clearLength = min(_chunkSize, remaining);
      final nonce = await readAt(offset, _nonceLength);
      offset += _nonceLength;
      final cipherText = await readAt(offset, clearLength);
      offset += clearLength;
      final mac = Mac(await readAt(offset, _tagLength));
      offset += _tagLength;

      try {
        final clearText = await _cipher.decrypt(
          SecretBox(cipherText, nonce: nonce, mac: mac),
          secretKey: secretKey,
          aad: _assetAad(header, assetIndex, chunkIndex, asset.size),
        );
        if (clearText.length != clearLength) {
          throw const InvalidBackupException(
            'Yedek dosyasındaki bir dosyanın boyutu geçersiz.',
          );
        }
        yield Uint8List.fromList(clearText);
      } on SecretBoxAuthenticationError {
        throw const InvalidBackupException(
          'Yedek dosyası bozuk veya değiştirilmiş.',
        );
      }
      remaining -= clearLength;
      chunkIndex++;
    }
  }

  static _BackupManifest _parseManifest(List<int> bytes) {
    late final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const InvalidBackupException('Yedek manifesti geçersiz.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'foto_notlar_backup' ||
        decoded['version'] != _formatVersion ||
        decoded['notes'] is! List ||
        decoded['assets'] is! List) {
      throw const InvalidBackupException(
        'Yedek biçimi desteklenmiyor veya bozuk.',
      );
    }

    final rawNotes = decoded['notes'] as List;
    final rawAssets = decoded['assets'] as List;
    if (rawNotes.length > _maximumNoteCount ||
        rawAssets.length > _maximumAssetCount) {
      throw const InvalidBackupException(
        'Yedek çok fazla not veya dosya içeriyor.',
      );
    }

    final notes = <Note>[];
    final noteIds = <String>{};
    final referencedIds = <String>{};
    try {
      for (final rawNote in rawNotes) {
        if (rawNote is! Map<String, dynamic> ||
            rawNote['content'] is! String ||
            rawNote['id'] is! String ||
            (rawNote['id'] as String).isEmpty) {
          throw const InvalidBackupException('Yedekte geçersiz not var.');
        }
        final note = Note.fromMap(rawNote);
        if (!noteIds.add(note.id)) {
          throw const InvalidBackupException(
            'Yedekte aynı kimliğe sahip birden fazla not var.',
          );
        }
        note.content = rawNote['content'] as String;
        note.ensureLegacyTextBlock();
        _collectAssetIds(note, referencedIds);
        notes.add(note);
      }
    } on InvalidBackupException {
      rethrow;
    } catch (_) {
      throw const InvalidBackupException('Yedekteki not verisi geçersiz.');
    }

    final assets = <_BackupAsset>[];
    final assetIds = <String>{};
    for (final rawAsset in rawAssets) {
      if (rawAsset is! Map<String, dynamic> ||
          rawAsset['id'] is! String ||
          rawAsset['size'] is! int ||
          rawAsset['extension'] is! String) {
        throw const InvalidBackupException('Yedekte geçersiz dosya kaydı var.');
      }
      final id = rawAsset['id'] as String;
      final size = rawAsset['size'] as int;
      final extension = rawAsset['extension'] as String;
      if (!RegExp(r'^asset-[0-9]{8}$').hasMatch(id) ||
          size < 0 ||
          extension.length > 12 ||
          (extension.isNotEmpty &&
              !RegExp(r'^[a-zA-Z0-9]+$').hasMatch(extension)) ||
          !assetIds.add(id)) {
        throw const InvalidBackupException('Yedekte geçersiz dosya kaydı var.');
      }
      assets.add(_BackupAsset(id: id, size: size, extension: extension));
    }

    if (!setEquals(referencedIds, assetIds)) {
      throw const InvalidBackupException(
        'Notlarla dosyalar arasındaki bağlantılar geçersiz.',
      );
    }
    return _BackupManifest(notes: notes, assets: assets);
  }

  static Map<String, dynamic> _portableNote(
    Note note,
    Map<String, String> assetIds,
  ) {
    final map = jsonDecode(jsonEncode(note.toMap())) as Map<String, dynamic>;
    map['content'] = note.content;
    map['contentFilePath'] = '';
    String portablePath(String path) {
      if (path.isEmpty) return '';
      final id = assetIds[path];
      if (id == null) {
        throw const InvalidBackupException(
          'Not dosyalarından biri yedeğe eklenemedi.',
        );
      }
      return 'backup-asset://$id';
    }

    map['imagesFilePaths'] = (map['imagesFilePaths'] as List)
        .cast<String>()
        .map(portablePath)
        .toList();
    for (final item in (map['audios'] as List).cast<Map<String, dynamic>>()) {
      item['filePath'] = portablePath(item['filePath'] as String);
    }
    for (final item
        in (map['documents'] as List).cast<Map<String, dynamic>>()) {
      item['filePath'] = portablePath(item['filePath'] as String);
    }
    for (final item in (map['videos'] as List).cast<Map<String, dynamic>>()) {
      item['filePath'] = portablePath(item['filePath'] as String);
      item['thumbnailFilePath'] = portablePath(
        item['thumbnailFilePath'] as String,
      );
    }
    final cover = map['coverThumbnailPath'] as String?;
    final backgroundImage = map['backgroundImagePath'] as String?;
    if (backgroundImage != null) {
      map['backgroundImagePath'] = portablePath(backgroundImage);
    }
    if (cover != null) map['coverThumbnailPath'] = portablePath(cover);
    return map;
  }

  static void _restoreNotePaths(Note note, Map<String, String> restoredPaths) {
    String localPath(String path) {
      if (path.isEmpty) return '';
      final restored = restoredPaths[path];
      if (restored == null) {
        throw const InvalidBackupException(
          'Yedek dosyalarından biri geri yüklenemedi.',
        );
      }
      return restored;
    }

    note.contentFilePath = '';
    if (note.backgroundImagePath != null) {
      note.backgroundImagePath = localPath(note.backgroundImagePath!);
    }
    note.imagesFilePaths = note.imagesFilePaths.map(localPath).toList();
    for (final audio in note.audios) {
      audio.filePath = localPath(audio.filePath);
    }
    for (final document in note.documents) {
      document.filePath = localPath(document.filePath);
    }
    for (final video in note.videos) {
      video.filePath = localPath(video.filePath);
      video.thumbnailFilePath = localPath(video.thumbnailFilePath);
    }
    if (note.coverThumbnailPath != null) {
      note.coverThumbnailPath = localPath(note.coverThumbnailPath!);
    }
  }

  static Iterable<String> _referencedPaths(Iterable<Note> notes) sync* {
    final paths = <String>{};
    for (final note in notes) {
      paths.addAll(note.imagesFilePaths.where((path) => path.isNotEmpty));
      final cover = note.coverThumbnailPath;
      if (cover != null && cover.isNotEmpty) paths.add(cover);
      final background = note.backgroundImagePath;
      if (background != null && background.isNotEmpty) paths.add(background);
      paths.addAll(
        note.audios
            .map((item) => item.filePath)
            .where((path) => path.isNotEmpty),
      );
      paths.addAll(
        note.documents
            .map((item) => item.filePath)
            .where((path) => path.isNotEmpty),
      );
      for (final video in note.videos) {
        if (video.filePath.isNotEmpty) paths.add(video.filePath);
        if (video.thumbnailFilePath.isNotEmpty) {
          paths.add(video.thumbnailFilePath);
        }
      }
    }
    yield* paths;
  }

  static void _collectAssetIds(Note note, Set<String> result) {
    void addPath(String path) {
      if (path.isEmpty) return;
      const prefix = 'backup-asset://';
      if (!path.startsWith(prefix)) {
        throw const InvalidBackupException(
          'Yedekte geçersiz bir dosya yolu var.',
        );
      }
      final id = path.substring(prefix.length);
      if (!RegExp(r'^asset-[0-9]{8}$').hasMatch(id)) {
        throw const InvalidBackupException(
          'Yedekte geçersiz bir dosya yolu var.',
        );
      }
      result.add(id);
    }

    for (final path in note.imagesFilePaths) {
      addPath(path);
    }
    if (note.backgroundImagePath != null) {
      addPath(note.backgroundImagePath!);
    }
    for (final audio in note.audios) {
      addPath(audio.filePath);
    }
    for (final document in note.documents) {
      addPath(document.filePath);
    }
    for (final video in note.videos) {
      addPath(video.filePath);
      addPath(video.thumbnailFilePath);
    }
    if (note.coverThumbnailPath != null) {
      addPath(note.coverThumbnailPath!);
    }
  }

  static Set<String> _assetIdsForNotes(Iterable<Note> notes) {
    final ids = <String>{};
    for (final note in notes) {
      _collectAssetIds(note, ids);
    }
    return ids;
  }

  static Future<int> _assetSize(String path) async {
    if (kIsWeb) return (await NoteFileStorage.readBytes(path)).length;
    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('Yedeklenecek dosya bulunamadı.', path);
    }
    return file.length();
  }

  static String _extensionFromPath(String path) {
    final fileName = path.split(RegExp(r'[/\\]')).last;
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) return '';
    final extension = fileName.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{1,12}$').hasMatch(extension) ? extension : '';
  }

  static Uint8List _createHeader(List<int> salt) {
    final header = Uint8List(_headerLength);
    header.setRange(0, _magic.length, _magic);
    header[8] = _formatVersion;
    ByteData.sublistView(header).setUint32(9, _kdfIterations, Endian.big);
    header.setRange(13, 13 + _saltLength, salt);
    ByteData.sublistView(header).setUint32(29, _chunkSize, Endian.big);
    return header;
  }

  static Uint8List _validateHeader(Uint8List header) {
    if (!listEquals(header.sublist(0, _magic.length), _magic) ||
        header[8] != _formatVersion ||
        ByteData.sublistView(header).getUint32(9, Endian.big) !=
            _kdfIterations ||
        ByteData.sublistView(header).getUint32(29, Endian.big) != _chunkSize) {
      throw const InvalidBackupException(
        'Yedek biçimi desteklenmiyor veya bozuk.',
      );
    }
    return Uint8List.sublistView(header, 13, 13 + _saltLength);
  }

  static Future<SecretKey> _deriveKey(String password, List<int> salt) =>
      _keyDerivation.deriveKeyFromPassword(password: password, nonce: salt);

  static List<int> _manifestAad(List<int> header) => [...header, 77];

  static List<int> _assetAad(
    List<int> header,
    int assetIndex,
    int chunkIndex,
    int assetSize,
  ) => [
    ...header,
    70,
    ..._uint32(assetIndex),
    ..._uint32(chunkIndex),
    ..._uint64(assetSize),
  ];

  static Uint8List _uint32(int value) {
    final bytes = ByteData(4)..setUint32(0, value, Endian.big);
    return bytes.buffer.asUint8List();
  }

  static Uint8List _uint64(int value) {
    final bytes = ByteData(8)..setUint64(0, value, Endian.big);
    return bytes.buffer.asUint8List();
  }

  static int _readUint32(Uint8List bytes) =>
      ByteData.sublistView(bytes).getUint32(0, Endian.big);

  static int _encryptedAssetLength(int size) {
    if (size == 0) return 0;
    final chunks = (size + _chunkSize - 1) ~/ _chunkSize;
    return size + chunks * (_nonceLength + _tagLength);
  }

  static int _expectedFileLength(int offset, List<_BackupAsset> assets) {
    for (final asset in assets) {
      offset += _encryptedAssetLength(asset.size);
    }
    return offset;
  }

  static Uint8List _secureRandomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Future<Uint8List> _readFully(
    RandomAccessFile handle,
    int length, {
    String? path,
  }) async {
    final result = Uint8List(length);
    var offset = 0;
    while (offset < length) {
      final chunk = await handle.read(length - offset);
      if (chunk.isEmpty) {
        if (path != null) {
          throw FileSystemException('Dosya beklenenden kısa.', path);
        }
        throw const InvalidBackupException('Yedek dosyası eksik veya bozuk.');
      }
      result.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    return result;
  }
}

class _BackupAsset {
  const _BackupAsset({
    required this.id,
    required this.size,
    required this.extension,
  });

  final String id;
  final int size;
  final String extension;

  Map<String, Object> toMap() => {
    'id': id,
    'size': size,
    'extension': extension,
  };
}

class _BackupManifest {
  const _BackupManifest({required this.notes, required this.assets});

  final List<Note> notes;
  final List<_BackupAsset> assets;
}
