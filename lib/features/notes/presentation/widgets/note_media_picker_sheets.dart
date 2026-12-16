import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

void showNoteAudioOptionsSheet({
  required BuildContext context,
  required ThemeData Function(BuildContext) overlayThemeBuilder,
  required VoidCallback onRecordVoice,
  required VoidCallback onPickExternalAudio,
}) {
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Theme(
      data: overlayThemeBuilder(ctx),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Wrap(
            children: [
              const ListTile(
                title: Text(
                  'Ses Ekle',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              ListTile(
                leading: Icon(
                  Icons.mic,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
                title: const Text('Mikrofonla Yeni Ses Kaydet'),
                onTap: () {
                  Navigator.pop(ctx);
                  onRecordVoice();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.music_note,
                  color: Colors.blueAccent,
                ),
                title: const Text('Cihazdan Ses / MP3 Dosyası Seç'),
                subtitle: const Text('Müzik veya harici ses dosyaları'),
                onTap: () {
                  Navigator.pop(ctx);
                  onPickExternalAudio();
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showNoteImageOptionsSheet({
  required BuildContext context,
  required ThemeData Function(BuildContext) overlayThemeBuilder,
  required bool hasImages,
  required VoidCallback onPickGallery,
  required VoidCallback onPickCamera,
  required VoidCallback onClearAll,
}) {
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Theme(
      data: overlayThemeBuilder(ctx),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Wrap(
            children: [
              ListTile(
                title: Text(
                  hasImages ? 'Daha Fazla Fotoğraf Ekle' : 'Fotoğraf Ekle',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library,
                  color: Colors.blueAccent,
                ),
                title: const Text('Galeriden Seç (Çoklu Fotoğraf)'),
                onTap: () {
                  Navigator.pop(ctx);
                  onPickGallery();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt,
                  color: Colors.deepOrangeAccent,
                ),
                title: const Text('Kamerayla Yeni Çek'),
                onTap: () {
                  Navigator.pop(ctx);
                  onPickCamera();
                },
              ),
              if (hasImages)
                ListTile(
                  leading: const Icon(
                    Icons.delete_sweep_outlined,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Tüm Fotoğrafları Kaldır',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    onClearAll();
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showNoteVideoOptionsSheet({
  required BuildContext context,
  required ThemeData Function(BuildContext) overlayThemeBuilder,
  required VoidCallback onRecordCamera,
  required VoidCallback onPickGallery,
  required VoidCallback onPickFiles,
}) {
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Theme(
      data: overlayThemeBuilder(ctx),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Wrap(
            children: [
              const ListTile(
                title: Text(
                  'Video Ekle',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              if (!kIsWeb)
                ListTile(
                  leading: const Icon(
                    Icons.videocam,
                    color: Colors.redAccent,
                  ),
                  title: const Text('Kamerayla Video Kaydet'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onRecordCamera();
                  },
                ),
              ListTile(
                leading: const Icon(
                  Icons.video_library,
                  color: Colors.blueAccent,
                ),
                title: const Text('Galeriden Video Seç'),
                onTap: () {
                  Navigator.pop(ctx);
                  onPickGallery();
                },
              ),
              ListTile(
                leading: const Icon(Icons.folder_open, color: Colors.orange),
                title: const Text('Dosyadan Video Ekle (MP4, MOV...)'),
                onTap: () {
                  Navigator.pop(ctx);
                  onPickFiles();
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
