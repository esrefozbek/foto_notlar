import 'package:flutter/foundation.dart';
import 'package:ym_video_thumbnail/ym_video_thumbnail.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';

class MediaThumbnailService {
  static Future<String> createVideoThumbnail({
    required String videoPath,
    required String videoId,
  }) async {
    if (kIsWeb || videoPath.isEmpty) return '';

    try {
      final bytes = await VideoThumbnail.thumbnailData(
        video: videoPath,
        imageFormat: ImageFormat.jpeg,
        maxWidth: 480,
        quality: 72,
      );
      if (bytes == null || bytes.isEmpty) return '';
      return await NoteFileStorage.saveAttachment(
        'media/thumbnails',
        'jpg',
        '${videoId}_thumbnail',
        bytes,
      );
    } catch (error) {
      debugPrint('Video thumbnail could not be generated: $error');
      return '';
    }
  }
}
