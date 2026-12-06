import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const _databaseName = 'foto_notlar_files';
const _objectStoreName = 'files';

Future<web.IDBDatabase>? _databaseFuture;

Future<web.IDBDatabase> _database() {
  return _databaseFuture ??= _openDatabase();
}

Future<web.IDBDatabase> _openDatabase() {
  final completer = Completer<web.IDBDatabase>();
  final request = web.window.indexedDB.open(_databaseName, 1);
  request.onupgradeneeded = ((web.Event _) {
    final database = request.result as web.IDBDatabase;
    if (!database.objectStoreNames.contains(_objectStoreName)) {
      database.createObjectStore(_objectStoreName);
    }
  }).toJS;
  request.onsuccess = ((web.Event _) {
    completer.complete(request.result as web.IDBDatabase);
  }).toJS;
  request.onerror = ((web.Event _) {
    completer.completeError(
      StateError('Could not open IndexedDB: ${request.error?.message}'),
    );
  }).toJS;
  return completer.future;
}

Future<void> writeBytes(String key, Uint8List bytes) async {
  final database = await _database();
  final transaction = database.transaction(_objectStoreName.toJS, 'readwrite');
  final completed = _transactionCompleted(transaction);
  transaction.objectStore(_objectStoreName).put(bytes.toJS, key.toJS);
  await completed;
}

Future<Uint8List> readBytes(String key) async {
  final database = await _database();
  final transaction = database.transaction(_objectStoreName.toJS, 'readonly');
  final completed = _transactionCompleted(transaction);
  final request = transaction.objectStore(_objectStoreName).get(key.toJS);
  final value = await _requestResult(request);
  await completed;
  if (value == null) {
    throw StateError('Stored media was not found in IndexedDB: $key');
  }
  return (value as JSUint8Array).toDart;
}

Future<void> deleteKeys(Iterable<String> keys) async {
  final keyList = keys.toList();
  if (keyList.isEmpty) return;

  final database = await _database();
  final transaction = database.transaction(_objectStoreName.toJS, 'readwrite');
  final completed = _transactionCompleted(transaction);
  final store = transaction.objectStore(_objectStoreName);
  for (final key in keyList) {
    store.delete(key.toJS);
  }
  await completed;
}

Future<String> createObjectUrl(String key) async {
  final bytes = await readBytes(key);
  return web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));
}

void revokeObjectUrl(String url) {
  web.URL.revokeObjectURL(url);
}

Future<bool> openFile(String key) async {
  final url = await createObjectUrl(key);
  web.window.open(url, '_blank');
  return true;
}

Future<JSAny?> _requestResult(web.IDBRequest request) {
  final completer = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) {
    completer.complete(request.result);
  }).toJS;
  request.onerror = ((web.Event _) {
    completer.completeError(
      StateError('IndexedDB request failed: ${request.error?.message}'),
    );
  }).toJS;
  return completer.future;
}

Future<void> _transactionCompleted(web.IDBTransaction transaction) {
  final completer = Completer<void>();
  transaction.oncomplete = ((web.Event _) {
    completer.complete();
  }).toJS;
  transaction.onabort = ((web.Event _) {
    completer.completeError(StateError('IndexedDB transaction was aborted.'));
  }).toJS;
  transaction.onerror = ((web.Event _) {
    completer.completeError(
      StateError('IndexedDB transaction failed: ${transaction.error?.message}'),
    );
  }).toJS;
  return completer.future;
}
