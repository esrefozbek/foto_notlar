import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../features/notes/domain/entities/note.dart';

/// Notları ve nota bağlı dosyaları (fotoğraf, ses, belge, video) sistem
/// paylaşım menüsü üzerinden paylaşır.
///
/// Web'de dosyalar IndexedDB'de tutulduğu için önce baytlar okunur; diğer
/// platformlarda doğrudan dosya yolu kullanılır.
class NoteShareService {
  const NoteShareService._();

  /// Verilen dosya yollarını ve/veya düz metni paylaşır.
  ///
  /// [names] ile dosya yolu -> görünen ad eşlemesi verilebilir; paylaşımda
  /// rastgele depo adı yerine kullanıcıya anlamlı gelen ad kullanılır.
  static Future<void> share({
    required BuildContext context,
    List<String> paths = const [],
    String? text,
    String? subject,
    Map<String, String>? names,
  }) async {
    final trimmedText = text?.trim();
    if (paths.isEmpty && (trimmedText == null || trimmedText.isEmpty)) return;
    final shareOrigin = _sharePositionOrigin(context);

    try {
      final files = <XFile>[];
      for (final path in paths) {
        try {
          files.add(await _xFileForPath(path, preferredName: names?[path]));
        } catch (_) {
          // Eksik/okunamayan dosyayı atla; kalanlar paylaşılsın.
        }
      }
      await SharePlus.instance.share(
        ShareParams(
          files: files.isEmpty ? null : files,
          text: trimmedText,
          subject: subject ?? 'Foto Notlar',
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (_) {
      // Paylaşım sayfası açılamazsa (ör. masaüstü tarayıcı) metni veya
      // dosya adlarını panoya kopyalayıp kullanıcıya haber verelim.
      final fallback = trimmedText != null && trimmedText.isNotEmpty
          ? trimmedText
          : paths
                .map(
                  (path) => fileNameForPath(path, preferredName: names?[path]),
                )
                .join('\n');
      await Clipboard.setData(ClipboardData(text: fallback));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              paths.isEmpty
                  ? 'Paylaşım açılamadı; metin panoya kopyalandı.'
                  : 'Paylaşım açılamadı; dosya adları panoya kopyalandı.',
            ),
          ),
        );
      }
    }
  }

  /// Notun tamamını paylaşır: başlık, metin bölümleri, konumlar ve tüm
  /// medya dosyaları tek paylaşımda gönderilir.
  static Future<void> shareNote(BuildContext context, Note note) async {
    final paths = <String>[];
    final names = <String, String>{};

    for (final path in note.imagesFilePaths) {
      if (path.trim().isNotEmpty) {
        paths.add(path);
        final displayName = note.imageDisplayNames[path]?.trim();
        if (displayName != null && displayName.isNotEmpty) {
          names[path] = displayName;
        }
      }
    }
    for (final audio in note.audios) {
      if (audio.filePath.trim().isEmpty) continue;
      paths.add(audio.filePath);
      names[audio.filePath] = audio.name;
    }
    for (final document in note.documents) {
      if (document.filePath.trim().isEmpty) continue;
      paths.add(document.filePath);
      names[document.filePath] = document.name;
    }
    for (final video in note.videos) {
      if (video.filePath.trim().isEmpty) continue;
      paths.add(video.filePath);
      names[video.filePath] = video.name;
    }

    final uniquePaths = <String>[];
    for (final path in paths) {
      if (!uniquePaths.contains(path)) uniquePaths.add(path);
    }

    final text = noteAsText(note);
    await share(
      context: context,
      paths: uniquePaths,
      names: names,
      text: text.isEmpty ? null : text,
      subject: note.title.trim().isEmpty ? 'Foto Notlar' : note.title.trim(),
    );
  }

  /// Notun metinsel içeriğini paylaşılabilir düz metne çevirir.
  static String noteAsText(Note note) {
    final parts = <String>[];
    final title = note.title.trim();
    if (title.isNotEmpty) parts.add(title);

    if (note.textBlocks.isNotEmpty) {
      for (final block in note.textBlocks) {
        final blockTitle = block.title.trim();
        final blockContent = block.content.trim();
        final blockText = [
          if (blockTitle.isNotEmpty) blockTitle,
          if (blockContent.isNotEmpty) blockContent,
        ].join('\n');
        if (blockText.isNotEmpty) parts.add(blockText);
      }
    } else if (note.content.trim().isNotEmpty) {
      parts.add(note.content.trim());
    }

    for (final loc in note.locations) {
      parts.add(locationText(loc));
    }

    return parts.join('\n\n');
  }

  static String locationText(LocationItem loc) {
    return <String>[
      if (loc.placeName?.trim().isNotEmpty == true) loc.placeName!.trim(),
      if (loc.address?.trim().isNotEmpty == true) loc.address!.trim(),
      loc.googleMapsUri.toString(),
    ].join('\n');
  }

  static Future<XFile> _xFileForPath(
    String path, {
    String? preferredName,
  }) async {
    final name = fileNameForPath(path, preferredName: preferredName);
    final mimeType = mimeTypeForPath(path);
    if (kIsWeb) {
      final bytes = await NoteFileStorage.readBytes(path);
      return XFile.fromData(bytes, name: name, mimeType: mimeType);
    }
    return XFile(path, name: name, mimeType: mimeType);
  }

  static String fileNameForPath(String path, {String? preferredName}) {
    final normalized = path.replaceAll('\\', '/');
    final storedName = normalized.split('/').last.trim();
    final fallback = storedName.isEmpty || storedName.contains(':')
        ? 'dosya'
        : storedName;
    final preferred = preferredName?.trim();
    if (preferred == null || preferred.isEmpty) return fallback;
    final dot = fallback.lastIndexOf('.');
    final extension = dot == -1 ? '' : fallback.substring(dot + 1);
    if (extension.isEmpty ||
        preferred.toLowerCase().endsWith('.$extension'.toLowerCase())) {
      return preferred;
    }
    return '$preferred.$extension';
  }

  static String mimeTypeForPath(String path) {
    final normalized = path.replaceAll('\\', '/').toLowerCase();
    final ext = normalized.contains('.') ? normalized.split('.').last : '';
    const types = <String, String>{
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'bmp': 'image/bmp',
      'heic': 'image/heic',
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'ogg': 'audio/ogg',
      'opus': 'audio/opus',
      'flac': 'audio/flac',
      'mp4': 'video/mp4',
      'm4v': 'video/x-m4v',
      'mov': 'video/quicktime',
      'mkv': 'video/x-matroska',
      'webm': 'video/webm',
      'avi': 'video/x-msvideo',
      'pdf': 'application/pdf',
      'doc': 'application/msword',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'txt': 'text/plain',
      'csv': 'text/csv',
      'rtf': 'application/rtf',
      'zip': 'application/zip',
      'json': 'application/json',
    };
    return types[ext] ?? 'application/octet-stream';
  }

  static Rect? _sharePositionOrigin(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}
