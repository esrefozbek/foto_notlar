import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../models/note.dart';

class DocumentService {
  /// Belgeyi cihazdaki ilgili varsayılan programla açar (PDF okuyucu, Excel, Word vb.)
  static Future<String?> openDocument(DocumentItem doc) async {
    try {
      if (kIsWeb) {
        final opened = await NoteFileStorage.openFile(doc.filePath);
        return opened ? null : 'Dosya referansı web depolamasında bulunamadı.';
      }

      if (doc.filePath.isEmpty) {
        return 'Belge dosyasının yolu bulunamadı.';
      }
      final result = await OpenFilex.open(doc.filePath);
      if (result.type != ResultType.done) {
        return result.message;
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}
