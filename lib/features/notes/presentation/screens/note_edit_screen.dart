import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/note.dart';
import '../../data/datasources/local/note_file_storage.dart';
import '../../../../services/note_storage.dart';
import '../../../../widgets/audio_list_widget.dart';
import '../../../../widgets/document_list_widget.dart';
import '../../../../widgets/media_transfer_dialog.dart';
import '../../../../widgets/voice_recorder_dialog.dart';
import '../../../../widgets/video_list_widget.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../../../widgets/location_picker_widget.dart';
import '../../../../widgets/note_file_image.dart';
import '../../../../services/ai_service.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/media_thumbnail_service.dart';

class NoteEditScreen extends StatefulWidget {
  final Note? note;
  final List<Note> navigationNotes;

  const NoteEditScreen({
    super.key,
    this.note,
    this.navigationNotes = const [],
  });

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  final ImagePicker _picker = ImagePicker();

  final List<String> _imagesFilePaths = [];
  final List<AudioItem> _audios = [];
  final List<DocumentItem> _documents = [];
  final List<VideoItem> _videos = [];
  final List<Future<void>> _pendingVideoThumbnailTasks = [];

  late int _selectedColor;
  late String _selectedFont;
  LocationItem? _location;
  String? _coverThumbnailPath;
  DateTime? _reminderDateTime;
  bool _isSaving = false;
  bool _isNavigatingNotes = false;
  bool _isExiting = false;
  bool _showBackButton = false;
  String? _aiVisualSummary;
  String? _aiAudioTranscript;
  List<String> _aiKeywords = [];

  // ── Değişiklik tespiti için orijinal değerler ──
  late String _originalTitle;
  late String _originalContent;
  late int _originalColor;
  late String _originalFont;
  late List<String> _originalImagesFilePaths;
  late List<({String id, String name})> _originalAudioRefs;
  late List<({String id, String name})> _originalDocRefs;
  late List<({String id, String name})> _originalVideoRefs;
  LocationItem? _originalLocation;
  String? _originalCoverThumbnailPath;
  DateTime? _originalReminder;

  bool _locationsEqual(LocationItem? a, LocationItem? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.latitude == b.latitude &&
        a.longitude == b.longitude &&
        a.placeName == b.placeName &&
        a.address == b.address;
  }

  bool _imagesChanged() {
    if (_imagesFilePaths.length != _originalImagesFilePaths.length) return true;
    for (int i = 0; i < _imagesFilePaths.length; i++) {
      if (_imagesFilePaths[i] != _originalImagesFilePaths[i]) return true;
    }
    return false;
  }

  int get _imageCount => _imagesFilePaths.length;

  bool _audioRefsChanged() {
    if (_audios.length != _originalAudioRefs.length) return true;
    for (int i = 0; i < _audios.length; i++) {
      final orig = _originalAudioRefs[i];
      if (_audios[i].id != orig.id || _audios[i].name != orig.name) return true;
    }
    return false;
  }

  bool _docRefsChanged() {
    if (_documents.length != _originalDocRefs.length) return true;
    for (int i = 0; i < _documents.length; i++) {
      final orig = _originalDocRefs[i];
      if (_documents[i].id != orig.id || _documents[i].name != orig.name) {
        return true;
      }
    }
    return false;
  }

  bool _videoRefsChanged() {
    if (_videos.length != _originalVideoRefs.length) return true;
    for (int i = 0; i < _videos.length; i++) {
      final orig = _originalVideoRefs[i];
      if (_videos[i].id != orig.id || _videos[i].name != orig.name) return true;
    }
    return false;
  }

  Future<void> _regenerateVideoThumbnail(int index) async {
    final video = _videos[index];
    final task = _generateVideoThumbnail(video.id);
    _pendingVideoThumbnailTasks.add(task);
    await task;
    if (!mounted) return;
    if (video.thumbnailFilePath.isEmpty) {
      _showError(
        'Bu videonun önizlemesi oluşturulamadı. Video kullanılabilir.',
      );
    }
  }

  void _generateVideoThumbnailInBackground(String videoId) {
    _pendingVideoThumbnailTasks.add(_generateVideoThumbnail(videoId));
  }

  Future<void> _generateVideoThumbnail(String videoId) async {
    final videoIndex = _videos.indexWhere((video) => video.id == videoId);
    if (videoIndex == -1) return;
    final video = _videos[videoIndex];
    final path = await MediaThumbnailService.createVideoThumbnail(
      videoPath: video.filePath,
      videoId: video.id,
    );
    if (path.isEmpty) return;

    final currentIndex = _videos.indexWhere((item) => item.id == videoId);
    if (!mounted || currentIndex == -1) {
      await _deleteUnreferencedThumbnail(path);
      return;
    }

    setState(() {
      _videos[currentIndex].thumbnailFilePath = path;
      _coverThumbnailPath ??= path;
    });
  }

  Future<void> _deleteUnreferencedThumbnail(String path) async {
    try {
      final notes = await NoteStorage.loadNotes();
      await NoteFileStorage.deleteUnreferenced({
        path,
      }, NoteFileStorage.pathsForNotes(notes));
    } catch (error) {
      debugPrint('Unused video thumbnail could not be removed: $error');
    }
  }

  void _syncOriginalMediaSnapshots() {
    _originalImagesFilePaths = List<String>.from(_imagesFilePaths);
    _originalAudioRefs = _audios.map((a) => (id: a.id, name: a.name)).toList();
    _originalDocRefs = _documents.map((d) => (id: d.id, name: d.name)).toList();
    _originalVideoRefs = _videos.map((v) => (id: v.id, name: v.name)).toList();
  }

  bool get _hasChanges {
    if (_titleController.text.trim() != _originalTitle) return true;
    if (_contentController.text.trim() != _originalContent) return true;
    if (_selectedColor != _originalColor) return true;
    if (_selectedFont != _originalFont) return true;
    if (_imagesChanged()) return true;
    if (_audioRefsChanged()) return true;
    if (_docRefsChanged()) return true;
    if (_videoRefsChanged()) return true;
    if (widget.note != null) {
      for (final video in _videos) {
        final originals = widget.note!.videos.where(
          (item) => item.id == video.id,
        );
        if (originals.isNotEmpty &&
            originals.first.thumbnailFilePath != video.thumbnailFilePath) {
          return true;
        }
      }
    }
    if (_coverThumbnailPath != _originalCoverThumbnailPath) return true;
    if (!_locationsEqual(_location, _originalLocation)) return true;
    if (_reminderDateTime != _originalReminder) return true;
    return false;
  }

  // Font seçenekleri
  static const List<Map<String, String>> _fontOptions = [
    {'key': 'default', 'label': 'Varsayılan', 'sample': 'Aa'},
    {'key': 'serif', 'label': 'Kitap / Serif', 'sample': 'Aa'},
    {'key': 'monospace', 'label': 'Daktilo / Kod', 'sample': 'Aa'},
    {'key': 'cursive', 'label': 'El Yazısı', 'sample': 'Aa'},
    {'key': 'rounded', 'label': 'Modern', 'sample': 'Aa'},
  ];

  static String? _flutterFontFamily(String key) {
    switch (key) {
      case 'serif':
        return 'Georgia';
      case 'monospace':
        return 'RobotoMono';
      case 'cursive':
        return 'DancingScript';
      case 'rounded':
        return 'Nunito';
      default:
        return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadBackButtonPreference();
    _titleController = TextEditingController(text: widget.note?.title ?? '');
    _contentController = TextEditingController(
      text: widget.note?.content ?? '',
    );
    _selectedColor = widget.note?.colorValue ?? 0xFFFFFFFF;
    _selectedFont = widget.note?.fontFamily ?? 'default';
    _location = widget.note?.location;
    _coverThumbnailPath = widget.note?.coverThumbnailPath;
    _reminderDateTime = widget.note?.reminderDateTime;

    if (widget.note != null) {
      _imagesFilePaths.addAll(widget.note!.imagesFilePaths);
      _audios.addAll(widget.note!.audios.map((a) => a.copyWith()));
      _documents.addAll(widget.note!.documents.map((d) => d.copyWith()));
      _videos.addAll(widget.note!.videos.map((v) => v.copyWith()));
      // Mevcut AI verilerini yükle
      _aiVisualSummary = widget.note!.aiVisualSummary;
      _aiAudioTranscript = widget.note!.aiAudioTranscript;
      _aiKeywords = List<String>.from(widget.note!.aiKeywords);
    }

    // Orijinal değerleri kaydet
    _originalTitle = _titleController.text.trim();
    _originalContent = _contentController.text.trim();
    _originalColor = _selectedColor;
    _originalFont = _selectedFont;
    _syncOriginalMediaSnapshots();
    _originalLocation = _location;
    _originalCoverThumbnailPath = _coverThumbnailPath;
    _originalReminder = _reminderDateTime;
  }

  Future<void> _loadBackButtonPreference() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showBackButton =
          preferences.getBool('show_note_editor_back_button') ?? false;
    });
  }

  Future<void> _toggleBackButtonPreference() async {
    final nextValue = !_showBackButton;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('show_note_editor_back_button', nextValue);
    if (!mounted) return;
    setState(() => _showBackButton = nextValue);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  // ── Değişiklik günlüğü oluştur ──
  List<ChangeLogEntry> _buildChangeLogs() {
    final existing = List<ChangeLogEntry>.from(widget.note?.changeLogs ?? []);
    final changes = <String>[];
    final now = DateTime.now();

    if (_titleController.text.trim() != _originalTitle) {
      changes.add('Başlık değiştirildi');
    }
    if (_contentController.text.trim() != _originalContent) {
      changes.add('İçerik güncellendi');
    }
    if (_selectedColor != _originalColor) changes.add('Renk değiştirildi');
    if (_selectedFont != _originalFont) changes.add('Font değiştirildi');

    final origImgCount = _originalImagesFilePaths.length;
    if (_imageCount > origImgCount) {
      changes.add('${_imageCount - origImgCount} fotoğraf eklendi');
    } else if (_imageCount < origImgCount) {
      changes.add('${origImgCount - _imageCount} fotoğraf silindi');
    } else if (_imagesChanged()) {
      changes.add('Fotoğraflar güncellendi');
    }

    final origAudioCount = _originalAudioRefs.length;
    if (_audios.length > origAudioCount) {
      changes.add('${_audios.length - origAudioCount} ses eklendi');
    } else if (_audios.length < origAudioCount) {
      changes.add('${origAudioCount - _audios.length} ses silindi');
    } else if (_audioRefsChanged()) {
      changes.add('Ses kayıtları güncellendi');
    }

    final origDocCount = _originalDocRefs.length;
    if (_documents.length > origDocCount) {
      changes.add('${_documents.length - origDocCount} belge eklendi');
    } else if (_documents.length < origDocCount) {
      changes.add('${origDocCount - _documents.length} belge silindi');
    } else if (_docRefsChanged()) {
      changes.add('Belgeler güncellendi');
    }

    final origVideoCount = _originalVideoRefs.length;
    if (_videos.length > origVideoCount) {
      changes.add('${_videos.length - origVideoCount} video eklendi');
    } else if (_videos.length < origVideoCount) {
      changes.add('${origVideoCount - _videos.length} video silindi');
    } else if (_videoRefsChanged()) {
      changes.add('Videolar güncellendi');
    }

    if (!_locationsEqual(_location, _originalLocation)) {
      if (_location == null) {
        changes.add('Konum kaldırıldı');
      } else if (_originalLocation == null) {
        changes.add('Konum eklendi');
      } else {
        changes.add('Konum güncellendi');
      }
    }
    if (_reminderDateTime != _originalReminder) {
      if (_reminderDateTime != null) {
        changes.add(
          'Alarm kuruldu (${DateFormat('d MMM HH:mm', 'tr_TR').format(_reminderDateTime!)})',
        );
      } else {
        changes.add('Alarm kaldırıldı');
      }
    }

    if (changes.isNotEmpty) {
      existing.insert(
        0,
        ChangeLogEntry(timestamp: now, description: changes.join(', ')),
      );
    }

    // Maksimum 50 kayıt tut
    return existing.take(50).toList();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // SES İŞLEMLERİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _recordVoiceNote() async {
    final result = await showDialog<VoiceRecordingResult>(
      context: context,
      builder: (_) => const VoiceRecorderDialog(),
    );
    if (result != null) {
      final audioId = 'audio_${DateTime.now().microsecondsSinceEpoch}';
      final filePath = await NoteFileStorage.importFile(
        'media/audio',
        'm4a',
        audioId,
        sourcePath: result.filePath,
        bytes: result.bytes,
      );
      setState(() {
        _audios.add(
          AudioItem(
            id: audioId,
            name: 'Ses Kaydı ${_audios.length + 1}',
            filePath: filePath,
            durationSeconds: result.durationSeconds,
          ),
        );
      });
    }
  }

  Future<void> _pickExternalAudioFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'wma', 'flac'],
      );
      if (files.isNotEmpty) {
        for (final file in files) {
          final audioId =
              'audio_${DateTime.now().microsecondsSinceEpoch}_${file.name}';
          final extension =
              file.extension ??
              (file.name.contains('.') ? file.name.split('.').last : 'm4a');
          final filePath = await NoteFileStorage.importFile(
            'media/audio',
            extension,
            audioId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: kIsWeb || file.path == null
                ? await file.readAsBytes()
                : null,
          );
          setState(() {
            _audios.add(
              AudioItem(
                id: audioId,
                name: file.name,
                filePath: filePath,
                durationSeconds: 0,
                isExternalFile: true,
              ),
            );
          });
        }
      }
    } catch (e) {
      if (mounted) _showError('Ses dosyası seçilirken hata: $e');
    }
  }

  void _showAudioOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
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
                leading: const Icon(Icons.mic, color: Colors.deepPurple),
                title: const Text('Mikrofonla Yeni Ses Kaydet'),
                onTap: () {
                  Navigator.pop(ctx);
                  _recordVoiceNote();
                },
              ),
              ListTile(
                leading: const Icon(Icons.music_note, color: Colors.blueAccent),
                title: const Text('Cihazdan Ses / MP3 Dosyası Seç'),
                subtitle: const Text('Müzik veya harici ses dosyaları'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickExternalAudioFile();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // BELGE İŞLEMLERİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickDocuments() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
          'txt',
          'csv',
          'pptx',
          'ppt',
        ],
      );
      if (files.isNotEmpty) {
        for (final file in files) {
          final ext =
              file.extension ??
              (file.name.contains('.') ? file.name.split('.').last : 'file');
          final bytes = kIsWeb || file.path == null
              ? await file.readAsBytes()
              : null;
          final size = (await file.length()) ?? bytes?.length ?? 0;
          final documentId =
              'doc_${DateTime.now().microsecondsSinceEpoch}_${file.name}';
          final isPdf = ext.toLowerCase() == 'pdf';
          final filePath = await NoteFileStorage.importFile(
            isPdf ? 'pdf' : 'documents',
            ext,
            documentId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: bytes,
          );
          setState(() {
            _documents.add(
              DocumentItem(
                id: documentId,
                name: file.name,
                extension: ext.toLowerCase(),
                sizeBytes: size,
                filePath: filePath,
              ),
            );
          });
        }
      }
    } catch (e) {
      if (mounted) _showError('Belge seçilirken hata: $e');
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // FOTOĞRAF İŞLEMLERİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickMultipleImages() async {
    try {
      final pickedFiles = await _picker.pickMultiImage(
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (pickedFiles.isNotEmpty) {
        for (final file in pickedFiles) {
          final imageId = 'image_${DateTime.now().microsecondsSinceEpoch}';
          final extension = file.name.contains('.')
              ? file.name.split('.').last
              : 'jpg';
          final filePath = await NoteFileStorage.importFile(
            'media/images',
            extension,
            imageId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: kIsWeb ? await file.readAsBytes() : null,
          );
          setState(() {
            _imagesFilePaths.add(filePath);
          });
        }
      }
    } catch (e) {
      if (mounted) _showError('Fotoğraf seçilirken hata: $e');
    }
  }

  Future<void> _pickCameraImage() async {
    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (pickedFile != null) {
        final imageId = 'image_${DateTime.now().microsecondsSinceEpoch}';
        final filePath = await NoteFileStorage.importFile(
          'media/images',
          'jpg',
          imageId,
          sourcePath: kIsWeb ? null : pickedFile.path,
          bytes: kIsWeb ? await pickedFile.readAsBytes() : null,
        );
        setState(() {
          _imagesFilePaths.add(filePath);
        });
      }
    } catch (e) {
      if (mounted) _showError('Kameradan fotoğraf çekilirken hata: $e');
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Wrap(
            children: [
              ListTile(
                title: Text(
                  _imagesFilePaths.isEmpty
                      ? 'Fotoğraf Ekle'
                      : 'Daha Fazla Fotoğraf Ekle',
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
                  _pickMultipleImages();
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
                  _pickCameraImage();
                },
              ),
              if (_imagesFilePaths.isNotEmpty)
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
                    setState(() {
                      _imagesFilePaths.clear();
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // VİDEO İŞLEMLERİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickVideoFromGallery() => _pickVideoFiles(fromGallery: true);

  Future<void> _pickVideoFromCamera() async {
    try {
      final file = await _picker.pickVideo(source: ImageSource.camera);
      if (file != null) await _addVideoFile(file.path, file.name);
    } catch (e) {
      if (mounted) _showError('Video kaydedilirken hata: $e');
    }
  }

  Future<void> _pickVideoFromFiles() => _pickVideoFiles(fromGallery: false);

  Future<void> _pickVideoFiles({required bool fromGallery}) async {
    try {
      final files = await FilePicker.pickFiles(
        type: fromGallery ? FileType.video : FileType.custom,
        allowedExtensions: fromGallery
            ? null
            : ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp'],
      );
      if (files.isNotEmpty) {
        for (final f in files) {
          final bytes = kIsWeb || f.path == null ? await f.readAsBytes() : null;
          final size = (await f.length()) ?? bytes?.length ?? 0;
          if (kIsWeb && size > 4 * 1024 * 1024) {
            if (mounted) {
              _showError(
                'Web tarayıcısında video sınırı 4 MB\'dir (Tarayıcı hafıza kotası). Android uygulamasında sınır yoktur.',
              );
            }
            continue;
          }
          final videoId =
              'video_${DateTime.now().microsecondsSinceEpoch}_${f.name}';
          final extension =
              f.extension ??
              (f.name.contains('.') ? f.name.split('.').last : 'mp4');
          final filePath = await NoteFileStorage.importFile(
            'media/video',
            extension,
            videoId,
            sourcePath: kIsWeb ? null : f.path,
            bytes: bytes,
          );
          setState(() {
            _videos.add(
              VideoItem(
                id: videoId,
                name: f.name,
                filePath: filePath,
                sizeBytes: size,
              ),
            );
          });
          _generateVideoThumbnailInBackground(videoId);
        }
      }
    } catch (e) {
      if (mounted) _showError('Video dosyası seçilirken hata: $e');
    }
  }

  Future<void> _addVideoFile(String path, String name) async {
    try {
      final file = XFile(path);
      final bytes = kIsWeb ? await file.readAsBytes() : null;
      final videoId = 'video_${DateTime.now().microsecondsSinceEpoch}';
      final extension = name.contains('.') ? name.split('.').last : 'mp4';
      final filePath = await NoteFileStorage.importFile(
        'media/video',
        extension,
        videoId,
        sourcePath: kIsWeb ? null : path,
        bytes: bytes,
      );
      final size = await file.length();
      setState(() {
        _videos.add(
          VideoItem(
            id: videoId,
            name: name,
            filePath: filePath,
            sizeBytes: size,
          ),
        );
      });
      _generateVideoThumbnailInBackground(videoId);
    } catch (e) {
      if (mounted) _showError('Video eklenirken hata: $e');
    }
  }

  void _showVideoOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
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
                  leading: const Icon(Icons.videocam, color: Colors.redAccent),
                  title: const Text('Kamerayla Video Kaydet'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickVideoFromCamera();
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
                  _pickVideoFromGallery();
                },
              ),
              ListTile(
                leading: const Icon(Icons.folder_open, color: Colors.orange),
                title: const Text('Dosyadan Video Ekle (MP4, MOV...)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickVideoFromFiles();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseCoverThumbnail() async {
    final candidates = <String>[
      ..._imagesFilePaths,
      ..._videos
          .map((video) => video.thumbnailFilePath)
          .where((path) => path.isNotEmpty),
    ];
    if (candidates.isEmpty) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Not kapağını seç'),
        content: SizedBox(
          width: 360,
          child: GridView.builder(
            shrinkWrap: true,
            itemCount: candidates.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final path = candidates[index];
              final isSelected =
                  path == _coverThumbnailPath ||
                  (_coverThumbnailPath == null &&
                      path ==
                          (_imagesFilePaths.isNotEmpty
                              ? _imagesFilePaths.first
                              : candidates.first));
              return InkWell(
                onTap: () => Navigator.pop(dialogContext, path),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: NoteFileImage(path: path, fit: BoxFit.cover),
                    ),
                    if (isSelected)
                      const Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.check_circle, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('İptal'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) {
      setState(() => _coverThumbnailPath = selected);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // MEDYA AKTARIMI — BUG DÜZELTİLDİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _transferMedia({
    required String mediaType,
    required String mediaName,
    required Function(Note targetNote) onAddToTarget,
    required VoidCallback onRemoveFromCurrent,
  }) async {
    final result = await showDialog<MediaTransferResult>(
      context: context,
      builder: (_) => MediaTransferDialog(
        currentNoteId: widget.note?.id,
        mediaType: mediaType,
        mediaName: mediaName,
      ),
    );

    if (result == null) return;

    // Hedef notu storage'dan taze yükle
    final allNotes = await NoteStorage.loadNotes();
    final targetIndex = allNotes.indexWhere((n) => n.id == result.targetNoteId);

    if (targetIndex == -1) {
      if (mounted) _showError('Hedef not bulunamadı.');
      return;
    }

    final targetNote = allNotes[targetIndex];

    // Önce hedefe ekle
    onAddToTarget(targetNote);
    targetNote.updatedAt = DateTime.now();

    // TAŞIMA ise mevcut nottan da sil
    if (result.isMove) {
      if (mounted) {
        setState(onRemoveFromCurrent);
        _syncOriginalMediaSnapshots();
      }
    }

    // Mevcut notu da allNotes içinde güncelle (eğer kayıtlı bir notsa)
    if (widget.note != null) {
      final currentIndex = allNotes.indexWhere((n) => n.id == widget.note!.id);
      if (currentIndex != -1) {
        allNotes[currentIndex].title = _titleController.text.trim();
        allNotes[currentIndex].content = _contentController.text.trim();
        allNotes[currentIndex].imagesFilePaths = List.from(_imagesFilePaths);
        allNotes[currentIndex].audios = List.from(_audios);
        allNotes[currentIndex].documents = List.from(_documents);
        allNotes[currentIndex].videos = List.from(_videos);
        allNotes[currentIndex].colorValue = _selectedColor;
        allNotes[currentIndex].fontFamily = _selectedFont;
        allNotes[currentIndex].location = _location;
        allNotes[currentIndex].reminderDateTime = _reminderDateTime;
        allNotes[currentIndex].updatedAt = DateTime.now();
      }
    }

    // Hedef ve mevcut notu storage'a kaydet
    final saved = await NoteStorage.saveNotes(allNotes);

    if (mounted) {
      if (!saved) {
        _showError(
          'Medya aktarılamadı! Depolama alanı yetersiz veya tarayıcı kotası aşıldı.',
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.isMove
                ? '$mediaName → "${targetNote.title}" notuna taşındı.'
                : '$mediaName → "${targetNote.title}" notuna kopyalandı.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  void _transferImage(int index) {
    final path = _imagesFilePaths[index];
    _transferMedia(
      mediaType: 'Fotoğraf',
      mediaName: 'Fotoğraf ${index + 1}',
      onAddToTarget: (target) {
        if (!target.imagesFilePaths.contains(path)) {
          target.imagesFilePaths.add(path);
        }
      },
      onRemoveFromCurrent: () => _imagesFilePaths.removeAt(index),
    );
  }

  void _removeImage(int index) => _imagesFilePaths.removeAt(index);

  // ──────────────────────────────────────────────────────────────────────────
  // FOTOĞRAF TAM EKRAN
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _openFullScreenImage(int initialIndex) async {
    final pageController = PageController(initialPage: initialIndex);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          var currentIndex = initialIndex;
          return StatefulBuilder(
            builder: (context, setDialogState) => Dialog(
              backgroundColor: Colors.black.withValues(alpha: 0.95),
              insetPadding: EdgeInsets.zero,
              child: SizedBox.expand(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PageView.builder(
                      controller: pageController,
                      itemCount: _imageCount,
                      onPageChanged: (index) {
                        setDialogState(() => currentIndex = index);
                      },
                      itemBuilder: (context, index) => InteractiveViewer(
                        key: ValueKey(_imagesFilePaths[index]),
                        minScale: 1,
                        maxScale: 4,
                        child: NoteFileImage(
                          path: _imagesFilePaths[index],
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 20,
                      right: 20,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.drive_file_move_outlined,
                              color: Colors.white,
                              size: 26,
                            ),
                            tooltip: 'Başka Nota Kopyala / Taşı',
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              _transferImage(currentIndex);
                            },
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 28,
                            ),
                            onPressed: () => Navigator.pop(dialogContext),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 30,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${currentIndex + 1} / $_imageCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (currentIndex > 0)
                      Positioned(
                        left: 10,
                        child: IconButton(
                          icon: const Icon(
                            Icons.chevron_left,
                            color: Colors.white,
                            size: 40,
                          ),
                          onPressed: () => pageController.previousPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          ),
                        ),
                      ),
                    if (currentIndex < _imageCount - 1)
                      Positioned(
                        right: 10,
                        child: IconButton(
                          icon: const Icon(
                            Icons.chevron_right,
                            color: Colors.white,
                            size: 40,
                          ),
                          onPressed: () => pageController.nextPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      pageController.dispose();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // FONT SEÇİCİ
  // ──────────────────────────────────────────────────────────────────────────
  void _showFontPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Yazı Tipi Seç',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 12),
              ..._fontOptions.map((opt) {
                final isSelected = _selectedFont == opt['key'];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.deepPurple
                          : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      opt['sample']!,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? Colors.white : Colors.black87,
                        fontFamily: _flutterFontFamily(opt['key']!),
                      ),
                    ),
                  ),
                  title: Text(
                    opt['label']!,
                    style: TextStyle(
                      fontFamily: _flutterFontFamily(opt['key']!),
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected ? Colors.deepPurple : Colors.black87,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.deepPurple,
                        )
                      : null,
                  onTap: () {
                    setState(() => _selectedFont = opt['key']!);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // KONUM
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickLocation() async {
    final result = await showDialog<LocationItem>(
      context: context,
      builder: (_) => LocationPickerDialog(initialLocation: _location),
    );
    if (result != null) {
      setState(() => _location = result);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // ALARM & HATIRLATICI
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickAlarm() async {
    final picked = await AlarmService.showAlarmPicker(
      context,
      currentReminder: _reminderDateTime,
    );

    if (picked != null) {
      if (picked.year == 1970) {
        setState(() => _reminderDateTime = null);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Hatırlatıcı alarmı kaldırıldı.')),
          );
        }
      } else {
        setState(() => _reminderDateTime = picked);
        if (mounted) {
          final formatted = DateFormat(
            'd MMMM yyyy, HH:mm',
            'tr_TR',
          ).format(picked);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Alarm kuruldu: $formatted ⏰'),
              backgroundColor: Colors.amber.shade900,
            ),
          );
        }
      }
    }
  }

  // ── Arka Planda AI Analizi (Kaydetme sonrası notları günceller) ──────────
  void _runAiAnalysisInBackground(Note note) {
    AiService.analyzeNote(note)
        .then((result) async {
          await NoteStorage.updateNoteById(note.id, (target) {
            target.aiVisualSummary = result.visualSummary;
            target.aiAudioTranscript = result.audioTranscript;
            target.aiKeywords = result.keywords;
          });
          debugPrint(
            '✅ AI analizi tamamlandı: ${note.title} → ${result.keywords.take(5)}',
          );
        })
        .catchError((e) {
          debugPrint('⚠️ AI analizi hatası: $e');
        });
  }

  Future<void> _navigateToAdjacentNote(double velocity) async {
    if (_isSaving ||
        _isNavigatingNotes ||
        widget.note == null ||
        widget.navigationNotes.length < 2) {
      return;
    }

    final currentIndex = widget.navigationNotes.indexWhere(
      (note) => note.id == widget.note!.id,
    );
    if (currentIndex == -1) return;

    final nextIndex = currentIndex + (velocity < 0 ? 1 : -1);
    if (nextIndex < 0 || nextIndex >= widget.navigationNotes.length) return;

    _isNavigatingNotes = true;
    try {
      await _saveNote(nextNoteId: widget.navigationNotes[nextIndex].id);
    } catch (error) {
      debugPrint('Could not navigate to adjacent note: $error');
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isNavigatingNotes = false;
        });
        _showError('Not kaydedilemediği için geçiş yapılamadı.');
      }
    }
  }

  void _handleNoteSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() > 350) {
      _navigateToAdjacentNote(velocity);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // KAYDET — sadece değişiklik varsa updatedAt güncellenir
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _saveNote({String? nextNoteId}) async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty &&
        content.isEmpty &&
        _imageCount == 0 &&
        _audios.isEmpty &&
        _documents.isEmpty &&
        _videos.isEmpty) {
      if (nextNoteId != null && mounted) {
        setState(() => _isNavigatingNotes = false);
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Boş not kaydedilemez!')));
      return;
    }

    setState(() => _isSaving = true);
    await Future.wait(_pendingVideoThumbnailTasks);
    if (!mounted) return;

    final now = DateTime.now();
    final changed = _hasChanges;

    final noteToSave = Note(
      id: widget.note?.id ?? now.millisecondsSinceEpoch.toString(),
      title: title.isEmpty ? 'Başlıksız Not' : title,
      content: content,
      createdAt: widget.note?.createdAt ?? now,
      // Değişiklik yoksa eski tarihi koru
      updatedAt: changed ? now : (widget.note?.updatedAt ?? now),
      imagesFilePaths: _imagesFilePaths,
      coverThumbnailPath: _coverThumbnailPath,
      audios: _audios,
      documents: _documents,
      videos: _videos,
      colorValue: _selectedColor,
      fontFamily: _selectedFont,
      isPinned: widget.note?.isPinned ?? false,
      orderIndex: widget.note?.orderIndex ?? 0,
      location: _location,
      changeLogs: changed
          ? _buildChangeLogs()
          : (widget.note?.changeLogs ?? []),
      reminderDateTime: _reminderDateTime,
      aiVisualSummary: _aiVisualSummary,
      aiAudioTranscript: _aiAudioTranscript,
      aiKeywords: _aiKeywords,
    );

    // 1. Doğrudan yerel JSON veritabanına kaydet (Öncelikli & Atomik)
    final freshNotes = await NoteStorage.loadNotes();
    final existingIndex = freshNotes.indexWhere((n) => n.id == noteToSave.id);
    if (existingIndex != -1) {
      noteToSave.orderIndex = freshNotes[existingIndex].orderIndex;
      noteToSave.isPinned = freshNotes[existingIndex].isPinned;
      freshNotes[existingIndex] = noteToSave;
    } else {
      noteToSave.orderIndex = 0;
      for (final n in freshNotes) {
        n.orderIndex++;
      }
      freshNotes.insert(0, noteToSave);
    }
    await NoteStorage.saveNotes(freshNotes);

    // 2. Eğer medya değişmişse arka planda AI analizi başlat
    if (changed &&
        (noteToSave.hasImages || noteToSave.hasAudio || noteToSave.hasVideos)) {
      _runAiAnalysisInBackground(noteToSave);
    }

    // Alarmı ayarla veya iptal et
    if (_reminderDateTime != null &&
        _reminderDateTime!.isAfter(DateTime.now())) {
      await AlarmService.scheduleAlarm(noteToSave);
    } else if (_reminderDateTime == null &&
        widget.note?.reminderDateTime != null) {
      await AlarmService.cancelAlarm(noteToSave.id);
    }

    if (!mounted) return;

    if (nextNoteId != null) {
      final targetIndex = freshNotes.indexWhere(
        (note) => note.id == nextNoteId,
      );
      if (targetIndex == -1) {
        setState(() {
          _isSaving = false;
          _isNavigatingNotes = false;
        });
        _showError('Geçilecek not bulunamadı.');
        return;
      }

      final navigationNotes = List<Note>.from(widget.navigationNotes);
      final currentNavigationIndex = navigationNotes.indexWhere(
        (note) => note.id == noteToSave.id,
      );
      if (currentNavigationIndex != -1) {
        navigationNotes[currentNavigationIndex] = noteToSave;
      }
      unawaited(
        Navigator.pushReplacement<Note, Note>(
          context,
          MaterialPageRoute(
            builder: (_) => NoteEditScreen(
              note: freshNotes[targetIndex],
              navigationNotes: navigationNotes,
            ),
          ),
        ),
      );
      return;
    }

    if (mounted) {
      Navigator.pop(context, noteToSave);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // DEĞİŞİKLİK GÜNLÜĞÜ DİALOGU
  // ──────────────────────────────────────────────────────────────────────────
  void _showChangeLog() {
    final logs = widget.note?.changeLogs ?? [];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.history_rounded, color: Colors.deepPurple),
            SizedBox(width: 8),
            Text('Değişiklik Geçmişi', style: TextStyle(fontSize: 17)),
          ],
        ),
        content: SizedBox(
          width: 350,
          child: logs.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Henüz kayıtlı değişiklik yok.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: logs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final log = logs[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.deepPurple,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DateFormat(
                                    'd MMM yyyy, HH:mm',
                                    'tr_TR',
                                  ).format(log.timestamp),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  log.description,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ── Çıkışta Kaydedilmemiş Değişiklik Kontrolü ──
  Future<bool> _showExitConfirmationDialog() async {
    // 1. Zaten boş bir yeni notsa veya değişiklik yoksa direkt çık
    final isNewEmpty =
        widget.note == null &&
        _titleController.text.trim().isEmpty &&
        _contentController.text.trim().isEmpty &&
        _imageCount == 0 &&
        _audios.isEmpty &&
        _documents.isEmpty &&
        _videos.isEmpty;

    if (isNewEmpty || !_hasChanges) {
      return true;
    }

    // 2. Değişiklik varsa kullanıcıya sor
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.save_outlined, color: Colors.amber),
            SizedBox(width: 8),
            Text(
              'Değişiklikleri Kaydet?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'Kaydedilmemiş değişiklikleriniz var. Çıkmadan önce kaydetmek ister misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Vazgeç', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text(
              'Kaydetmeden Çık',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );

    if (action == 'save') {
      await _saveNote();
      return false; // _saveNote kendi içinde zaten Navigator.pop(context, noteToSave) yapıyor
    } else if (action == 'discard') {
      return true; // Değişiklikleri yok sayarak çık
    }
    return false; // Vazgeç / diyalog dışına tıklandı
  }

  Future<void> _handleExit() async {
    final shouldPop = await _showExitConfirmationDialog();
    if (shouldPop && mounted) {
      setState(() => _isExiting = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // BUILD
  // ──────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final backgroundColor = Color(_selectedColor);
    final isDark =
        ThemeData.estimateBrightnessForColor(backgroundColor) ==
        Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final hintColor = isDark ? Colors.white60 : Colors.black45;
    final fontFamily = _flutterFontFamily(_selectedFont);

    final dateText = widget.note != null
        ? 'Son düzenleme: ${DateFormat('d MMMM yyyy, HH:mm', 'tr_TR').format(widget.note!.updatedAt)}'
        : 'Oluşturulma: ${DateFormat('d MMMM yyyy, HH:mm', 'tr_TR').format(DateTime.now())}';

    return PopScope(
      canPop: _isExiting || _isSaving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleExit();
      },
      child: Scaffold(
        backgroundColor: backgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: textColor,
          automaticallyImplyLeading: false,
          leading: _showBackButton
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Geri',
                  onPressed: _handleExit,
                )
              : null,
          title: Text(
            widget.note == null ? 'Yeni Not' : 'Notu Düzenle',
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
          ),
          actions: [
            // Sık kullanılan eylemler araç çubuğunda kalır.
            IconButton(
              icon: Icon(
                _reminderDateTime != null
                    ? Icons.alarm_on_rounded
                    : Icons.alarm_add_rounded,
                color: _reminderDateTime != null ? Colors.amber.shade800 : null,
              ),
              tooltip: _reminderDateTime != null
                  ? 'Alarm: ${DateFormat('d MMM HH:mm', 'tr_TR').format(_reminderDateTime!)}'
                  : 'Alarm / Hatırlatıcı Kur',
              onPressed: _pickAlarm,
            ),
            PopupMenuButton<String>(
              tooltip: 'Diğer işlemler',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                switch (action) {
                  case 'location':
                    _pickLocation();
                    break;
                  case 'history':
                    _showChangeLog();
                    break;
                  case 'video':
                    _showVideoOptions();
                    break;
                  case 'document':
                    _pickDocuments();
                    break;
                  case 'audio':
                    _showAudioOptions();
                    break;
                  case 'image':
                    _showImagePickerOptions();
                    break;
                  case 'toggleBackButton':
                    _toggleBackButtonPreference();
                    break;
                  case 'cover':
                    _chooseCoverThumbnail();
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'location',
                  child: ListTile(
                    leading: Icon(
                      _location != null
                          ? Icons.location_on_rounded
                          : Icons.location_off_outlined,
                    ),
                    title: Text(
                      _location != null
                          ? 'Konumu düzenle / kaldır'
                          : 'Konum ekle',
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (widget.note != null)
                  const PopupMenuItem(
                    value: 'history',
                    child: ListTile(
                      leading: Icon(Icons.history_rounded),
                      title: Text('Değişiklik geçmişi'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                PopupMenuItem(
                  value: 'toggleBackButton',
                  child: ListTile(
                    leading: const Icon(Icons.arrow_back_rounded),
                    title: const Text('Geri okunu göster'),
                    trailing: Icon(
                      _showBackButton
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (_imagesFilePaths.isNotEmpty ||
                    _videos.any((video) => video.thumbnailFilePath.isNotEmpty))
                  const PopupMenuItem(
                    value: 'cover',
                    child: ListTile(
                      leading: Icon(Icons.photo_size_select_actual_outlined),
                      title: Text('Not kapağını seç'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                const PopupMenuItem(
                  value: 'video',
                  child: ListTile(
                    leading: Icon(Icons.videocam_outlined),
                    title: Text('Video ekle'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'document',
                  child: ListTile(
                    leading: Icon(Icons.attach_file_rounded),
                    title: Text('Belge ekle'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'audio',
                  child: ListTile(
                    leading: Icon(Icons.mic_none_outlined),
                    title: Text('Ses kaydı ve müzik'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'image',
                  child: ListTile(
                    leading: Icon(Icons.add_photo_alternate_outlined),
                    title: Text('Fotoğraf ekle'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
            IconButton(
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 28),
              tooltip: 'Kaydet',
              onPressed: _isSaving ? null : _saveNote,
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Ana içerik
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd:
                      widget.note != null && widget.navigationNotes.length > 1
                      ? _handleNoteSwipe
                      : null,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20.0,
                      vertical: 12.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      // ── Fotoğraf Şeridi ──
                      if (_imageCount > 0) ...[
                        SizedBox(
                          height: 210,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _imageCount + 1,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              if (index == _imageCount) {
                                return InkWell(
                                  onTap: _showImagePickerOptions,
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    width: 140,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.05,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.grey.withValues(
                                          alpha: 0.4,
                                        ),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.add_a_photo_outlined,
                                          size: 36,
                                          color: hintColor,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Fotoğraf Ekle',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: hintColor,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              return Stack(
                                children: [
                                  GestureDetector(
                                    onTap: () => _openFullScreenImage(index),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: NoteFileImage(
                                        path: _imagesFilePaths[index],
                                        width: 210,
                                        height: 210,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 8,
                                    left: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.65,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '${index + 1} / $_imageCount',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.6,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: IconButton(
                                            icon: const Icon(
                                              Icons.drive_file_move_outlined,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                            tooltip: 'Başka Nota Aktar',
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(),
                                            onPressed: () =>
                                                _transferImage(index),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.6,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: IconButton(
                                            icon: const Icon(
                                              Icons.close,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                            tooltip: 'Bu Fotoğrafı Sil',
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(),
                                            onPressed: () => setState(
                                              () => _removeImage(index),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Ses Kayıtları ──
                      if (_audios.isNotEmpty) ...[
                        AudioListWidget(
                          audios: _audios,
                          onDelete: (idx) =>
                              setState(() => _audios.removeAt(idx)),
                          onRename: (idx, newName) =>
                              setState(() => _audios[idx].name = newName),
                          onTransfer: (idx) {
                            final item = _audios[idx];
                            _transferMedia(
                              mediaType: 'Ses Dosyası',
                              mediaName: item.name,
                              onAddToTarget: (t) =>
                                  t.audios.add(item.copyWith()),
                              onRemoveFromCurrent: () => _audios.removeAt(idx),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Belgeler ──
                      if (_documents.isNotEmpty) ...[
                        DocumentListWidget(
                          documents: _documents,
                          onDelete: (idx) =>
                              setState(() => _documents.removeAt(idx)),
                          onTransfer: (idx) {
                            final doc = _documents[idx];
                            _transferMedia(
                              mediaType: 'Belge',
                              mediaName: doc.name,
                              onAddToTarget: (t) =>
                                  t.documents.add(doc.copyWith()),
                              onRemoveFromCurrent: () =>
                                  _documents.removeAt(idx),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Videolar ──
                      if (_videos.isNotEmpty) ...[
                        VideoListWidget(
                          videos: _videos,
                          onGenerateThumbnail: _regenerateVideoThumbnail,
                          onDelete: (idx) =>
                              setState(() => _videos.removeAt(idx)),
                          onRename: (idx, newName) =>
                              setState(() => _videos[idx].name = newName),
                          onTransfer: (idx) {
                            final vid = _videos[idx];
                            _transferMedia(
                              mediaType: 'Video',
                              mediaName: vid.name,
                              onAddToTarget: (t) =>
                                  t.videos.add(vid.copyWith()),
                              onRemoveFromCurrent: () => _videos.removeAt(idx),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Konum Kartı ──
                      if (_location != null) ...[
                        _buildLocationCard(),
                        const SizedBox(height: 16),
                      ],

                      // ── Alarm / Hatırlatıcı Kartı ──
                      if (_reminderDateTime != null) ...[
                        _buildAlarmCard(),
                        const SizedBox(height: 16),
                      ],

                      // ── Tarih + Geçmiş ──
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dateText,
                              style: TextStyle(fontSize: 12, color: hintColor),
                            ),
                          ),
                          if (widget.note != null &&
                              (widget.note!.changeLogs.isNotEmpty))
                            GestureDetector(
                              onTap: _showChangeLog,
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.history_rounded,
                                    size: 14,
                                    color: hintColor,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${widget.note!.changeLogs.length} değişiklik',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: hintColor,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // ── Başlık ──
                      TextField(
                        controller: _titleController,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                          fontFamily: fontFamily,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Başlık',
                          hintStyle: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: hintColor,
                          ),
                          border: InputBorder.none,
                        ),
                      ),
                      const Divider(height: 24, thickness: 1),

                      // ── İçerik ──
                      TextField(
                        controller: _contentController,
                        maxLines: null,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.6,
                          color: textColor,
                          fontFamily: fontFamily,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Notunuzu buraya yazın...',
                          hintStyle: TextStyle(fontSize: 16, color: hintColor),
                          border: InputBorder.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

              // ── Alt Araç Çubuğu: Font + Renk ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor.withValues(alpha: 0.95),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Font seçici butonu
                    InkWell(
                      onTap: _showFontPicker,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.text_fields_rounded,
                              size: 18,
                              color: Colors.deepPurple,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _fontOptions.firstWhere(
                                (f) => f['key'] == _selectedFont,
                              )['label']!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.deepPurple,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Renk paleti butonu (Word-style)
                    InkWell(
                      onTap: () async {
                        final picked = await showDialog<int>(
                          context: context,
                          builder: (_) => WordColorPickerDialog(
                            selectedColor: _selectedColor,
                          ),
                        );
                        if (picked != null) {
                          setState(() => _selectedColor = picked);
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.palette_outlined,
                              size: 18,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: Color(_selectedColor),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.grey.shade400),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_drop_down,
                              size: 16,
                              color: Colors.grey,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Konum Kartı Widget ──
  Widget _buildLocationCard() {
    final loc = _location!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.green,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.location_on_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${loc.latitude.toStringAsFixed(5)}, ${loc.longitude.toStringAsFixed(5)}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.edit_location_alt_outlined,
              size: 20,
              color: Colors.green,
            ),
            onPressed: _pickLocation,
            tooltip: 'Konumu Düzenle',
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
            onPressed: () => setState(() => _location = null),
            tooltip: 'Konumu Kaldır',
          ),
        ],
      ),
    );
  }

  // ── Alarm Kartı Widget ──
  Widget _buildAlarmCard() {
    final reminder = _reminderDateTime!;
    final isExpired = reminder.isBefore(DateTime.now());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isExpired
            ? Colors.grey.withValues(alpha: 0.1)
            : Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpired
              ? Colors.grey.withValues(alpha: 0.3)
              : Colors.amber.shade700.withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isExpired ? Colors.grey.shade600 : Colors.amber.shade800,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.alarm_on_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isExpired
                          ? 'Alarm Süresi Doldu'
                          : 'Alarm / Hatırlatıcı Kuruldu',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isExpired
                            ? Colors.grey.shade700
                            : Colors.amber.shade900,
                      ),
                    ),
                    if (!isExpired) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade800,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'AKTİF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat(
                    'd MMMM yyyy, EEEE - HH:mm',
                    'tr_TR',
                  ).format(reminder),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isExpired ? Colors.grey.shade600 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar_rounded, size: 20),
            color: isExpired ? Colors.grey : Colors.amber.shade900,
            tooltip: 'Alarmı Değiştir',
            onPressed: _pickAlarm,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
            tooltip: 'Alarmı Kaldır',
            onPressed: () => setState(() => _reminderDateTime = null),
          ),
        ],
      ),
    );
  }
}
