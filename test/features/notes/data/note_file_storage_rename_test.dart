import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/features/notes/data/datasources/local/note_file_storage.dart';

void main() {
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'foto-notlar-rename-test-',
    );
    NoteFileStorage.documentsDirectoryOverride = () async => tempDirectory;
  });

  tearDown(() async {
    NoteFileStorage.documentsDirectoryOverride = null;
    if (await tempDirectory.exists()) await tempDirectory.delete(recursive: true);
  });

  test('copies a media file using the requested name and preserves extension',
      () async {
    final mediaDirectory = Directory('${tempDirectory.path}${Platform.pathSeparator}media');
    await mediaDirectory.create(recursive: true);
    final source = File(
      '${mediaDirectory.path}${Platform.pathSeparator}opaque-id.pdf',
    );
    await source.writeAsBytes([1, 2, 3]);

    final renamedPath = await NoteFileStorage.copyAttachmentWithName(
      source.path,
      'Önemli belge',
    );

    expect(renamedPath, endsWith('Önemli belge.pdf'));
    expect(await File(renamedPath).readAsBytes(), [1, 2, 3]);
    expect(await source.readAsBytes(), [1, 2, 3]);
  });

  test('does not overwrite an existing attachment with the same name',
      () async {
    final mediaDirectory = Directory('${tempDirectory.path}${Platform.pathSeparator}media');
    await mediaDirectory.create(recursive: true);
    final source = File(
      '${mediaDirectory.path}${Platform.pathSeparator}opaque-id.jpg',
    );
    final existing = File(
      '${mediaDirectory.path}${Platform.pathSeparator}cover.jpg',
    );
    await source.writeAsBytes([1]);
    await existing.writeAsBytes([2]);

    await expectLater(
      NoteFileStorage.copyAttachmentWithName(source.path, 'cover'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await source.readAsBytes(), [1]);
    expect(await existing.readAsBytes(), [2]);
  });
}
