import 'dart:typed_data';

Future<void> writeBytes(String key, Uint8List bytes) async {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}

Future<Uint8List> readBytes(String key) async {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}

Future<void> deleteKeys(Iterable<String> keys) async {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}

Future<String> createObjectUrl(String key) async {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}

void revokeObjectUrl(String url) {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}

Future<bool> openFile(String key) async {
  throw UnsupportedError('IndexedDB file storage is only available on Web.');
}
