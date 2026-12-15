import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart' as markdown;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts_lite.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../domain/entities/note.dart';
import '../../data/datasources/local/note_file_storage.dart';
import '../../../../services/note_storage.dart';
import '../../../../services/app_background_service.dart';
import '../../../../widgets/ai_activity_indicator.dart';
import '../../../../widgets/ai_glow_border.dart';
import '../../../../widgets/ai_animation_studio.dart';
import '../../../../widgets/bottom_bar_shadow_studio.dart';
import '../../../../widgets/ai_settings_dialog.dart';
import '../../../../widgets/ai_item_analysis_dialog.dart';
import '../../../../widgets/ai_indexed_badge.dart';
import '../../../../widgets/glass_popup_menu.dart';
import '../../../../widgets/rename_item_dialog.dart';
import '../../../../widgets/audio_list_widget.dart';
import '../../../../widgets/document_list_widget.dart';
import '../../../../widgets/media_transfer_dialog.dart';
import '../../../../widgets/voice_recorder_dialog.dart';
import '../../../../widgets/frosted_glass_settings_dialog.dart';
import '../../../../widgets/video_list_widget.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../../../widgets/location_picker_widget.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/app_background_image_layer.dart';
import '../../../../widgets/background_display_settings_dialog.dart';
import '../../../../services/location_service.dart';
import '../../../../widgets/note_file_image.dart';
import '../../../../widgets/selection_indicator.dart';
import '../../../../services/ai_service.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/media_import_service.dart';
import '../../../../services/media_thumbnail_service.dart';
import '../../../../services/note_share_service.dart';
import '../../../../services/photo_shadow_controller.dart';
import '../widgets/note_appearance_dialogs.dart';
import '../widgets/photo_size_sheet.dart';
import '../widgets/note_font_picker.dart';
import '../widgets/text_block_style_dialog.dart';

class NoteEditScreen extends StatefulWidget {
  final Note? note;
  final List<Note> navigationNotes;

  /// Ana sayfadaki "Konum" hızlı ekleme seçeneğinden gelindiğinde,
  /// editörün hazır konumla açılmasını sağlar.
  final LocationItem? initialLocation;

  const NoteEditScreen({
    super.key,
    this.note,
    this.navigationNotes = const [],
    this.initialLocation,
  });

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

void _prependChangeLog(List<ChangeLogEntry> logs, ChangeLogEntry entry) {
  logs.insert(0, entry);
  if (logs.length > 50) {
    logs.removeRange(50, logs.length);
  }
}

enum _SelectableMediaType { image, audio, document, video, location, textBlock }

extension _SelectableMediaTypeX on _SelectableMediaType {
  /// Dosya yolu olan türler; içerik tekrar kontrolünde kullanılır.
  bool get isFileBacked =>
      this == _SelectableMediaType.image ||
      this == _SelectableMediaType.audio ||
      this == _SelectableMediaType.document ||
      this == _SelectableMediaType.video;
}

enum _NoteSearchKind {
  title,
  textBlock,
  image,
  audio,
  document,
  video,
  location,
}

extension on _NoteSearchKind {
  IconData get icon => switch (this) {
    _NoteSearchKind.title => Icons.title_rounded,
    _NoteSearchKind.textBlock => Icons.notes_rounded,
    _NoteSearchKind.image => Icons.photo_outlined,
    _NoteSearchKind.audio => Icons.audiotrack_rounded,
    _NoteSearchKind.document => Icons.description_outlined,
    _NoteSearchKind.video => Icons.videocam_outlined,
    _NoteSearchKind.location => Icons.location_on_outlined,
  };
}

class _NoteSearchResult {
  const _NoteSearchResult({
    required this.kind,
    required this.id,
    required this.label,
    required this.snippet,
  });

  final _NoteSearchKind kind;
  final String id;
  final String label;
  final String snippet;

  IconData get icon => kind.icon;
}

typedef _SelectedMedia = ({_SelectableMediaType type, String id});

class _NoteEditScreenState extends State<NoteEditScreen> {
  late TextEditingController _titleController;
  final ImagePicker _picker = ImagePicker();
  final List<NoteTextBlock> _textBlocks = [];
  final Map<String, TextEditingController> _blockTitleControllers = {};
  final Map<String, TextEditingController> _blockContentControllers = {};
  final Map<String, FocusNode> _blockContentFocusNodes = {};
  final Set<String> _previewBlockIds = {};
  final Map<String, GlobalKey> _textBlockKeys = {};
  final GlobalKey _textBlocksSectionKey = GlobalKey();
  final GlobalKey _photosSectionKey = GlobalKey();
  final GlobalKey _audiosSectionKey = GlobalKey();
  final GlobalKey _documentsSectionKey = GlobalKey();
  final GlobalKey _videosSectionKey = GlobalKey();
  final GlobalKey _locationsSectionKey = GlobalKey();
  String? _searchHighlightBlockId;
  final stt.SpeechToText _speechToText = stt.SpeechToText();
  bool _speechInitialized = false;
  bool _isTranscribing = false;
  String? _transcriptionBlockId;
  String _transcriptionPrefix = '';
  String _transcriptionSuffix = '';
  String _transcriptionSpacerBefore = '';
  bool _isReorderingTextBlocks = false;
  late bool _isPinned;

  final List<String> _imagesFilePaths = [];
  final Map<String, String> _imageDisplayNames = {};
  final Set<String> _pendingRenamedMediaPaths = {};
  final List<AudioItem> _audios = [];
  final List<DocumentItem> _documents = [];
  final List<VideoItem> _videos = [];
  final List<Future<void>> _pendingVideoThumbnailTasks = [];
  final Set<_SelectedMedia> _selectedMedia = {};

  late int _selectedColor;
  int? _selectedPageTextColor;
  int? _textSectionsHeaderColorValue;
  late double _textSectionsHeaderFontSize;
  late String _selectedFont;
  final List<LocationItem> _locations = [];
  String? _coverThumbnailPath;
  String? _backgroundImagePath;
  bool _hideAppBackground = false;
  double _noteBackgroundOpacity = 0.18;
  String _noteBackgroundFit = 'cover';
  String _noteBackgroundAlignment = 'center';
  late BackgroundDisplaySettings _noteBackgroundDisplaySettings;
  bool _hasCustomNoteBackgroundAppearance = false;
  DateTime? _reminderDateTime;
  bool _isSaving = false;
  bool _isAiIndexing = false;
  bool _aiReanalyzing = false;
  bool _isTestingAiConnection = false;
  bool _isLoadingPageFont = false;
  bool _isNavigatingNotes = false;
  bool _isExiting = false;
  bool _showBackButton = false;
  double _bottomToolbarOpacity = 0.94;
  double _bottomToolbarShadow = 0.18;
  int? _bottomToolbarColorValue;
  int _photoWidth = 210;
  int _photoHeight = 210;

  /// Nota özel fotoğraf ölçüsü; `null` ise genel tercih geçerlidir.
  int? _notePhotoWidth;
  int? _notePhotoHeight;

  /// Video bölümünün düzeni: `list` (dikey) veya `strip` (yatay şerit).
  String _videoLayout = 'list';
  String? _aiVisualSummary;
  String? _aiAudioTranscript;
  List<String> _aiKeywords = [];
  String? _aiEngine;
  final Map<String, AiItemAnalysis> _aiItemAnalyses = {};
  final Set<String> _aiItemsInProgress = {};
  late List<ChangeLogEntry> _changeLogs;

  /// Diskte karşılığı olan not. Yeni notta ilk "Kaydet"e kadar `null`'dır.
  /// Kaydetmeden (editörden çıkmadan) kaydettiğimizde burada güncellenir;
  /// AI gibi diske yazan işlemler `widget.note` yerine buna bakar.
  Note? _persistedNote;

  // ── Değişiklik tespiti için orijinal değerler ──
  late String _originalTitle;
  late String _originalTextBlocksSnapshot;
  late int _originalColor;
  int? _originalPageTextColor;
  int? _originalTextSectionsHeaderColorValue;
  late double _originalTextSectionsHeaderFontSize;
  late String _originalFont;
  late List<String> _originalImagesFilePaths;
  late Map<String, String> _originalImageDisplayNames;
  late List<({String id, String name})> _originalAudioRefs;
  late List<({String id, String name})> _originalDocRefs;
  late List<({String id, String name})> _originalVideoRefs;
  late List<LocationItem> _originalLocations;
  int? _originalPhotoWidth;
  int? _originalPhotoHeight;
  String _originalVideoLayout = 'list';
  String? _originalCoverThumbnailPath;
  String? _originalBackgroundImagePath;
  late bool _originalHideAppBackground;
  late double _originalNoteBackgroundOpacity;
  late String _originalNoteBackgroundFit;
  late String _originalNoteBackgroundAlignment;
  late Map<String, dynamic> _originalNoteBackgroundDisplaySettings;
  late bool _originalHasCustomNoteBackgroundAppearance;
  late double _originalBottomToolbarOpacity;
  late double _originalBottomToolbarShadow;
  int? _originalBottomToolbarColorValue;
  DateTime? _originalReminder;
  late bool _originalPinned;

  bool _locationsEqual(List<LocationItem> a, List<LocationItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final first = a[i];
      final second = b[i];
      if (first.latitude != second.latitude ||
          first.longitude != second.longitude ||
          first.placeName != second.placeName ||
          first.address != second.address) {
        return false;
      }
    }
    return true;
  }

  bool _imagesChanged() {
    if (_imagesFilePaths.length != _originalImagesFilePaths.length) return true;
    for (int i = 0; i < _imagesFilePaths.length; i++) {
      if (_imagesFilePaths[i] != _originalImagesFilePaths[i]) return true;
    }
    return false;
  }

  bool _imageDisplayNamesChanged() {
    if (_imageDisplayNames.length != _originalImageDisplayNames.length) {
      return true;
    }
    for (final entry in _imageDisplayNames.entries) {
      if (_originalImageDisplayNames[entry.key] != entry.value) return true;
    }
    return false;
  }

  int get _imageCount => _imagesFilePaths.length;

  void _activateBlockEditing(String blockId) {
    setState(() => _previewBlockIds.remove(blockId));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _blockContentFocusNodes[blockId]?.requestFocus();
    });
  }

  Future<bool> _confirmSpeechPrivacy() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool('speech_transcription_privacy_confirmed') == true) {
      return true;
    }
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('Konuşmayı metne çevir'),
        content: const Text(
          'Bu özellik mikrofonu kullanır. Konuşma tanıma cihazın veya '
          'tarayıcının hizmetiyle yapılır; sesin işlenme biçimi bu hizmete '
          'bağlıdır. Hassas bilgileri dikte etmeyin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Devam et'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    await preferences.setBool('speech_transcription_privacy_confirmed', true);
    return true;
  }

  Future<void> _toggleSpeechTranscription(NoteTextBlock block) async {
    if (_speechToText.isListening && _transcriptionBlockId == block.id) {
      await _speechToText.stop();
      if (mounted) setState(() => _isTranscribing = false);
      return;
    }
    if (_speechToText.isListening) await _speechToText.stop();
    if (!await _confirmSpeechPrivacy() || !mounted) return;

    if (!_speechInitialized) {
      _speechInitialized = await _speechToText.initialize(
        onStatus: (status) {
          if (!mounted) return;
          setState(() => _isTranscribing = status == 'listening');
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _isTranscribing = false);
          _showError('Konuşma tanınamadı: ${error.errorMsg}');
        },
      );
    }
    if (!_speechInitialized) {
      _showError('Bu cihazda konuşma tanıma kullanılamıyor.');
      return;
    }

    final locales = await _speechToText.locales();
    if (!mounted) return;
    stt.LocaleName? turkishLocale;
    for (final locale in locales) {
      final normalizedLocale = locale.localeId.toLowerCase().replaceAll(
        '-',
        '_',
      );
      if (normalizedLocale == 'tr_tr' || normalizedLocale == 'tr') {
        turkishLocale = locale;
        break;
      }
    }
    if (turkishLocale == null) {
      _showError('Türkçe konuşma tanıma bu cihazda etkin değil.');
      return;
    }

    final controller = _blockContentControllers[block.id]!;
    final selection = controller.selection;
    final selectionStart = selection.isValid
        ? selection.start.clamp(0, controller.text.length)
        : controller.text.length;
    final selectionEnd = selection.isValid
        ? selection.end.clamp(selectionStart, controller.text.length)
        : controller.text.length;
    _transcriptionBlockId = block.id;
    _transcriptionPrefix = controller.text.substring(0, selectionStart);
    _transcriptionSuffix = controller.text.substring(selectionEnd);
    _transcriptionSpacerBefore =
        _transcriptionPrefix.isNotEmpty &&
            !RegExp(r'\s$').hasMatch(_transcriptionPrefix)
        ? ' '
        : '';
    FocusScope.of(context).requestFocus(_blockContentFocusNodes[block.id]);

    try {
      await _speechToText.listen(
        onResult: (result) {
          if (!mounted || _transcriptionBlockId != block.id) return;
          final spokenText = result.recognizedWords.trim();
          if (spokenText.isEmpty) return;
          final afterSpacer =
              _transcriptionSuffix.isNotEmpty &&
                  !RegExp(r'^\s').hasMatch(_transcriptionSuffix)
              ? ' '
              : '';
          final insertedText = '$_transcriptionSpacerBefore$spokenText';
          final updatedText =
              '$_transcriptionPrefix$insertedText$afterSpacer$_transcriptionSuffix';
          final cursorOffset =
              _transcriptionPrefix.length + insertedText.length;
          controller.value = TextEditingValue(
            text: updatedText,
            selection: TextSelection.collapsed(offset: cursorOffset),
          );
          block.content = updatedText;
        },
        listenOptions: stt.SpeechListenOptions(
          partialResults: true,
          localeId: turkishLocale.localeId,
          listenMode: stt.ListenMode.dictation,
          autoPunctuation: true,
          pauseFor: const Duration(seconds: 5),
          listenFor: const Duration(seconds: 55),
        ),
      );
      if (mounted) setState(() => _isTranscribing = _speechToText.isListening);
    } catch (error) {
      if (mounted) {
        setState(() => _isTranscribing = false);
        _showError('Konuşma yazıya çevrilemedi: $error');
      }
    }
  }

  bool get _isSelectingMedia => _selectedMedia.isNotEmpty;

  List<NoteTextBlock> get _currentTextBlocks {
    for (final block in _textBlocks) {
      block.title = _blockTitleControllers[block.id]?.text ?? block.title;
      block.content = _blockContentControllers[block.id]?.text ?? block.content;
    }
    return _textBlocks.map((block) => block.copyWith()).toList();
  }

  String _textBlocksSnapshot(Iterable<NoteTextBlock> blocks) =>
      jsonEncode(blocks.map((block) => block.toMap()).toList());

  String get _combinedTextContent => combineNoteTextBlocks(_currentTextBlocks);

  Set<String> get _currentMediaPaths => {
    ..._imagesFilePaths,
    if (_backgroundImagePath?.isNotEmpty ?? false) _backgroundImagePath!,
    ..._audios.map((audio) => audio.filePath),
    ..._documents.map((document) => document.filePath),
    ..._videos.map((video) => video.filePath),
  }..remove('');

  Map<String, AiItemAnalysis> get _currentAiItemAnalyses => Map.fromEntries(
    _aiItemAnalyses.entries.where((entry) {
      final analysis = entry.value;
      return switch (analysis.itemType) {
        'image' => _imagesFilePaths.contains(analysis.itemId),
        'audio' => _audios.any((item) => item.id == analysis.itemId),
        'document' => _documents.any((item) => item.id == analysis.itemId),
        'video' => _videos.any((item) => item.id == analysis.itemId),
        'group' =>
          analysis.members.isNotEmpty &&
              analysis.members.every(
                (member) =>
                    _isCurrentItemAttached(member.itemType, member.itemId),
              ),
        _ => false,
      };
    }),
  );

  String? _aiShareTextForItem(String itemType, String itemId, String itemName) {
    final analyses = _currentAiItemAnalyses.values;
    AiItemAnalysis? selected;
    for (final analysis in analyses) {
      if (analysis.itemType == itemType && analysis.itemId == itemId) {
        selected = analysis;
        break;
      }
    }
    if (selected == null) {
      for (final analysis in analyses) {
        if (analysis.itemType == 'group' &&
            analysis.members.any(
              (member) =>
                  member.itemType == itemType && member.itemId == itemId,
            )) {
          selected = analysis;
          break;
        }
      }
    }
    final summary = selected?.summary.trim();
    if (summary == null || summary.isEmpty) return null;
    final heading = selected!.itemType == 'group'
        ? 'AI grup yorumu'
        : 'AI yorumu';
    return '$itemName\n\n$heading:\n$summary';
  }

  void _replaceAiItemName(
    String itemType,
    String itemId,
    String oldName,
    String newName, {
    String? newItemId,
  }) {
    final oldNames = <String>{if (oldName.isNotEmpty) oldName};
    for (final analysis in _aiItemAnalyses.values) {
      if (analysis.itemType == itemType && analysis.itemId == itemId) {
        oldNames.add(analysis.itemName);
      }
      for (final member in analysis.members) {
        if (member.itemType == itemType && member.itemId == itemId) {
          oldNames.add(member.itemName);
        }
      }
    }
    String replace(String value) {
      var updated = value;
      for (final name in oldNames) {
        if (name.isNotEmpty && name != newName) {
          updated = updated.replaceAll(name, newName);
        }
      }
      return updated;
    }

    _aiVisualSummary = _aiVisualSummary == null
        ? null
        : replace(_aiVisualSummary!);
    _aiAudioTranscript = _aiAudioTranscript == null
        ? null
        : replace(_aiAudioTranscript!);
    _aiKeywords = _aiKeywords.map(replace).toList();

    final updatedAnalyses = <String, AiItemAnalysis>{};
    for (final entry in _aiItemAnalyses.entries) {
      final analysis = entry.value;
      final isTarget =
          analysis.itemType == itemType && analysis.itemId == itemId;
      final members = analysis.members.map((member) {
        final isTargetMember =
            member.itemType == itemType && member.itemId == itemId;
        return AiItemReference(
          itemType: member.itemType,
          itemId: isTargetMember ? newItemId ?? member.itemId : member.itemId,
          itemName: isTargetMember ? newName : replace(member.itemName),
        );
      }).toList();
      final updatedItemId = isTarget
          ? newItemId ?? analysis.itemId
          : analysis.itemId;
      final updatedAnalysis = AiItemAnalysis(
        itemType: analysis.itemType,
        itemId: updatedItemId,
        itemName: isTarget ? newName : replace(analysis.itemName),
        summary: replace(analysis.summary),
        keywords: analysis.keywords.map(replace).toList(),
        engine: analysis.engine,
        engineModel: analysis.engineModel,
        previewPath: analysis.previewPath == itemId
            ? newItemId ?? analysis.previewPath
            : analysis.previewPath,
        analyzedAt: analysis.analyzedAt,
        members: members,
      );
      final updatedKey = isTarget && newItemId != null
          ? aiItemAnalysisKey(itemType, newItemId)
          : entry.key;
      updatedAnalyses[updatedKey] = updatedAnalysis;
    }
    _aiItemAnalyses
      ..clear()
      ..addAll(updatedAnalyses);
  }

  bool _isCurrentItemAttached(String itemType, String itemId) =>
      switch (itemType) {
        'image' => _imagesFilePaths.contains(itemId),
        'audio' => _audios.any((item) => item.id == itemId),
        'document' => _documents.any((item) => item.id == itemId),
        'video' => _videos.any((item) => item.id == itemId),
        _ => false,
      };

  bool _hasAiAnalysisFor(String itemType, String itemId) =>
      _currentAiItemAnalyses.values.any(
        (analysis) =>
            (analysis.itemType == itemType && analysis.itemId == itemId) ||
            analysis.members.any(
              (member) =>
                  member.itemType == itemType && member.itemId == itemId,
            ),
      );

  bool _isMediaSelected(_SelectableMediaType type, String id) {
    return _selectedMedia.contains((type: type, id: id));
  }

  Set<String> _selectedIdsFor(_SelectableMediaType type) {
    return _selectedMedia
        .where((item) => item.type == type)
        .map((item) => item.id)
        .toSet();
  }

  void _beginMediaSelection(_SelectableMediaType type, String id) {
    if (_isMediaSelected(type, id)) return;
    // Seçim moduna girerken kısa dokunsal geri bildirim ve klavyeyi kapat.
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      // Seçim modu sıralama modunu kapatır.
      _isReorderingTextBlocks = false;
      _selectedMedia.add((type: type, id: id));
    });
  }

  void _toggleMediaSelection(_SelectableMediaType type, String id) {
    setState(() {
      final item = (type: type, id: id);
      if (!_selectedMedia.add(item)) {
        _selectedMedia.remove(item);
      }
    });
  }

  void _clearMediaSelection() {
    if (_selectedMedia.isEmpty) return;
    setState(_selectedMedia.clear);
  }

  // ── Konum seçim kimliği ──
  // LocationItem'ın kalıcı bir id'si yok; seçim sırasında listedeki
  // konumu indeksle temsil ediyoruz. Seçim modunda liste değişmediği
  // için bu güvenli.
  static const String _locationSelectionPrefix = 'loc:';

  String _locationSelectionId(int index) => '$_locationSelectionPrefix$index';

  int? _locationIndexFromSelectionId(String id) {
    if (!id.startsWith(_locationSelectionPrefix)) return null;
    return int.tryParse(id.substring(_locationSelectionPrefix.length));
  }

  LocationItem? _resolveLocationSelection(String id) {
    final index = _locationIndexFromSelectionId(id);
    if (index == null || index < 0 || index >= _locations.length) return null;
    return _locations[index];
  }

  bool _sameLocation(LocationItem a, LocationItem b) =>
      a.latitude == b.latitude &&
      a.longitude == b.longitude &&
      a.placeName == b.placeName &&
      a.address == b.address;

  /// Notta seçilebilen her şey: medya + konumlar + metin bölümleri.
  List<_SelectedMedia> get _allSelectableMedia => [
    for (final path in _imagesFilePaths)
      (type: _SelectableMediaType.image, id: path),
    for (final audio in _audios)
      (type: _SelectableMediaType.audio, id: audio.id),
    for (final document in _documents)
      (type: _SelectableMediaType.document, id: document.id),
    for (final video in _videos)
      (type: _SelectableMediaType.video, id: video.id),
    for (var i = 0; i < _locations.length; i++)
      (type: _SelectableMediaType.location, id: _locationSelectionId(i)),
    for (final block in _textBlocks)
      (type: _SelectableMediaType.textBlock, id: block.id),
  ];

  void _selectAllMedia() {
    final all = _allSelectableMedia;
    if (all.isEmpty) return;
    setState(() {
      _isReorderingTextBlocks = false;
      _selectedMedia
        ..clear()
        ..addAll(all);
    });
  }

  void _invertMediaSelection() {
    final inverted = _allSelectableMedia
        .toSet()
        .difference(_selectedMedia)
        .toList();
    setState(() {
      _selectedMedia
        ..clear()
        ..addAll(inverted);
    });
  }

  /// Notdaki tüm metin bölümleri seçili mi? (Bölüm başlığındaki halka
  /// ve toplu çerçeve bu bilgiye göre çizilir.)
  bool get _allTextBlocksSelected =>
      _textBlocks.isNotEmpty &&
      _textBlocks.every(
        (block) => _isMediaSelected(_SelectableMediaType.textBlock, block.id),
      );

  bool get _someTextBlocksSelected =>
      !_allTextBlocksSelected &&
      _textBlocks.any(
        (block) => _isMediaSelected(_SelectableMediaType.textBlock, block.id),
      );

  /// Bölüm başlığının yanındaki halka: hepsi seçiliyse seçimi bırakır,
  /// değilse tüm metin bölümlerini (alt notların tamamını) seçer.
  void _toggleAllTextBlocksSelection() {
    if (_textBlocks.isEmpty) return;
    HapticFeedback.selectionClick();
    final selectAll = !_allTextBlocksSelected;
    setState(() {
      _isReorderingTextBlocks = false;
      _selectedMedia.removeWhere(
        (item) => item.type == _SelectableMediaType.textBlock,
      );
      if (selectAll) {
        for (final block in _textBlocks) {
          _selectedMedia.add((
            type: _SelectableMediaType.textBlock,
            id: block.id,
          ));
        }
      }
    });
  }

  Widget _buildMediaSelectionIndicator(bool isSelected) {
    return SelectionIndicator(
      isSelected: isSelected,
      accentColor: Theme.of(context).colorScheme.primary,
    );
  }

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

  Future<void> _cleanupPendingRenamedMedia() async {
    if (_pendingRenamedMediaPaths.isEmpty) return;
    final pendingPaths = Set<String>.from(_pendingRenamedMediaPaths);
    _pendingRenamedMediaPaths.clear();
    try {
      final notes = await NoteStorage.loadNotes();
      await NoteFileStorage.deleteUnreferenced(
        pendingPaths,
        NoteFileStorage.pathsForNotes(notes),
      );
    } catch (error) {
      debugPrint('Renamed media cleanup failed: $error');
    }
  }

  void _syncOriginalMediaSnapshots() {
    _originalImagesFilePaths = List<String>.from(_imagesFilePaths);
    _originalImageDisplayNames = Map<String, String>.from(_imageDisplayNames);
    _originalAudioRefs = _audios.map((a) => (id: a.id, name: a.name)).toList();
    _originalDocRefs = _documents.map((d) => (id: d.id, name: d.name)).toList();
    _originalVideoRefs = _videos.map((v) => (id: v.id, name: v.name)).toList();
  }

  void _removeFromOriginalMediaSnapshots(Set<_SelectedMedia> mediaItems) {
    _originalImagesFilePaths.removeWhere(
      (path) =>
          mediaItems.contains((type: _SelectableMediaType.image, id: path)),
    );
    _originalAudioRefs.removeWhere(
      (item) =>
          mediaItems.contains((type: _SelectableMediaType.audio, id: item.id)),
    );
    _originalDocRefs.removeWhere(
      (item) => mediaItems.contains((
        type: _SelectableMediaType.document,
        id: item.id,
      )),
    );
    _originalVideoRefs.removeWhere(
      (item) =>
          mediaItems.contains((type: _SelectableMediaType.video, id: item.id)),
    );
  }

  bool get _hasChanges {
    if (_titleController.text.trim() != _originalTitle) return true;
    if (_textBlocksSnapshot(_currentTextBlocks) !=
        _originalTextBlocksSnapshot) {
      return true;
    }
    if (_selectedColor != _originalColor) return true;
    if (_selectedPageTextColor != _originalPageTextColor) return true;
    if (_textSectionsHeaderColorValue !=
            _originalTextSectionsHeaderColorValue ||
        _textSectionsHeaderFontSize != _originalTextSectionsHeaderFontSize) {
      return true;
    }
    if (_selectedFont != _originalFont) return true;
    if (_imagesChanged()) return true;
    if (_imageDisplayNamesChanged()) return true;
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
    if (_backgroundImagePath != _originalBackgroundImagePath) return true;
    if (_hideAppBackground != _originalHideAppBackground) return true;
    if (_noteBackgroundOpacity != _originalNoteBackgroundOpacity ||
        _noteBackgroundFit != _originalNoteBackgroundFit ||
        _noteBackgroundAlignment != _originalNoteBackgroundAlignment ||
        jsonEncode(
              _backgroundDisplaySettingsToMap(_noteBackgroundDisplaySettings),
            ) !=
            jsonEncode(_originalNoteBackgroundDisplaySettings) ||
        _hasCustomNoteBackgroundAppearance !=
            _originalHasCustomNoteBackgroundAppearance) {
      return true;
    }
    if (_bottomToolbarOpacity != _originalBottomToolbarOpacity ||
        _bottomToolbarShadow != _originalBottomToolbarShadow ||
        _bottomToolbarColorValue != _originalBottomToolbarColorValue) {
      return true;
    }
    if (_notePhotoWidth != _originalPhotoWidth ||
        _notePhotoHeight != _originalPhotoHeight) {
      return true;
    }
    if (_videoLayout != _originalVideoLayout) return true;
    if (!_locationsEqual(_locations, _originalLocations)) return true;
    if (_reminderDateTime != _originalReminder) return true;
    if (_isPinned != _originalPinned) return true;
    return false;
  }

  // Font seçenekleri
  void _addTextBlock() {
    final theme = Theme.of(context).colorScheme;
    final initialTextColor =
        _selectedPageTextColor ?? theme.onSurface.toARGB32();
    final block = NoteTextBlock(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: '',
      content: '',
      titleColorValue: _selectedPageTextColor ?? theme.primary.toARGB32(),
      textColorValue: initialTextColor,
      fontFamily: _selectedFont,
      titleFontFamily: _selectedFont,
      textFontFamily: _selectedFont,
    );
    setState(() {
      _textBlocks.add(block);
      _blockTitleControllers[block.id] = TextEditingController(
        text: block.title,
      );
      _blockContentControllers[block.id] = TextEditingController();
      _blockContentFocusNodes[block.id] = FocusNode();
    });
  }

  Future<void> _choosePageFont() async {
    final font = await showNoteFontPicker(context, _selectedFont);
    if (font == null || !mounted) return;
    setState(() => _isLoadingPageFont = true);
    Object? fontLoadError;
    if (!{'default', 'serif', 'monospace', 'cursive'}.contains(font)) {
      try {
        await GoogleFontsLite.pendingFonts([noteStyleForFont(font)]);
      } catch (error) {
        fontLoadError = error;
      }
    }
    if (!mounted) return;
    setState(() {
      _selectedFont = font;
      _isLoadingPageFont = false;
      for (final block in _textBlocks) {
        block.fontFamily = font;
        block.titleFontFamily = font;
        block.textFontFamily = font;
      }
    });
    if (fontLoadError != null) {
      _showError(
        'Font yüklenemedi; seçilen font cihaz varsayılanıyla gösteriliyor.',
      );
    }
  }

  Future<void> _choosePageTextColor() async {
    final scheme = Theme.of(context).colorScheme;
    final backgroundColor = _selectedColor == 0xFFFFFFFF
        ? Theme.of(context).scaffoldBackgroundColor
        : Color(_selectedColor);
    final isDark =
        ThemeData.estimateBrightnessForColor(backgroundColor) ==
        Brightness.dark;
    final automaticColor = _selectedColor == 0xFFFFFFFF
        ? scheme.onSurface
        : isDark
        ? Colors.white
        : Colors.black87;
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(
        selectedColor: _selectedPageTextColor ?? automaticColor.toARGB32(),
        allowDefault: true,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedPageTextColor = picked == -1 ? null : picked;
      for (final block in _textBlocks) {
        block.titleColorValue =
            _selectedPageTextColor ?? scheme.primary.toARGB32();
        block.textColorValue =
            _selectedPageTextColor ?? automaticColor.toARGB32();
      }
    });
  }

  Future<void> _chooseTextSectionsHeaderStyle() async {
    final theme = Theme.of(context);
    var selectedColor = _textSectionsHeaderColorValue;
    var fontSize = _textSectionsHeaderFontSize;
    final applied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final previewColor = selectedColor == null
              ? theme.colorScheme.onSurface
              : Color(selectedColor!);
          final previewStyle = noteStyleForFont(
            _selectedFont,
            base: theme.textTheme.titleMedium?.copyWith(
              color: previewColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
            ),
          );
          return MatTransparentAlertDialog(
            title: const Text('Metin bölümleri görünümü'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Başlık rengi'),
                  subtitle: Text(
                    selectedColor == null ? 'Otomatik' : 'Özel renk',
                  ),
                  trailing: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: previewColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  onTap: () async {
                    final picked = await showDialog<int>(
                      context: dialogContext,
                      builder: (_) => WordColorPickerDialog(
                        selectedColor: previewColor.toARGB32(),
                        allowDefault: true,
                      ),
                    );
                    if (picked == null) return;
                    setDialogState(
                      () => selectedColor = picked == -1 ? null : picked,
                    );
                  },
                ),
                Text('Yazı boyutu: ${fontSize.round()} px'),
                Slider(
                  min: 12,
                  max: 32,
                  divisions: 20,
                  value: fontSize,
                  onChanged: (value) => setDialogState(() => fontSize = value),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('Metin bölümleri', style: previewStyle),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Uygula'),
              ),
            ],
          );
        },
      ),
    );
    if (applied != true || !mounted) return;
    setState(() {
      _textSectionsHeaderColorValue = selectedColor;
      _textSectionsHeaderFontSize = fontSize;
    });
  }

  void _removeTextBlock(NoteTextBlock block) {
    setState(() {
      _textBlocks.removeWhere((item) => item.id == block.id);
      _previewBlockIds.remove(block.id);
      _blockTitleControllers.remove(block.id)?.dispose();
      _blockContentControllers.remove(block.id)?.dispose();
    });
  }

  Future<void> _editTextBlockStyle(NoteTextBlock block) async {
    final updated = await showDialog<NoteTextBlock>(
      context: context,
      builder: (context) => TextBlockStyleDialog(block: block),
    );
    if (updated == null || !mounted) return;
    final index = _textBlocks.indexWhere((item) => item.id == block.id);
    if (index == -1) return;
    setState(() => _textBlocks[index] = updated);
  }

  Future<void> _transferTextBlock(NoteTextBlock block) async {
    final blockTitle =
        _blockTitleControllers[block.id]?.text.trim() ?? block.title.trim();
    final blockContent =
        _blockContentControllers[block.id]?.text.trim() ?? block.content.trim();
    if (blockTitle.isEmpty && blockContent.isEmpty) return;

    final displayName = blockTitle.isNotEmpty ? blockTitle : 'Alt not';
    final result = await showDialog<MediaTransferResult>(
      context: context,
      builder: (_) => MediaTransferDialog(
        currentNoteId: widget.note?.id,
        mediaType: 'Alt not',
        mediaName: displayName,
      ),
    );
    if (result == null) return;

    final timestamp = DateTime.now();
    final verb = result.isMove ? 'taşındı' : 'kopyalandı';
    final sourceTitle = widget.note?.title.trim();
    final targetChange = ChangeLogEntry(
      timestamp: timestamp,
      description:
          '“$displayName” alt notu${sourceTitle == null || sourceTitle.isEmpty ? '' : ' “$sourceTitle” notundan'} $verb',
    );
    final sourceChange = ChangeLogEntry(
      timestamp: timestamp,
      description: result.isMove
          ? '“$displayName” alt notu başka nota taşındı'
          : '“$displayName” alt notu başka nota kopyalandı',
    );

    final targetTitles = await NoteStorage.updateNotes<List<String>>((notes) {
      final targets = notes
          .where((note) => result.targetNoteIds.contains(note.id))
          .toList();
      if (targets.length != result.targetNoteIds.length) return null;

      for (final target in targets) {
        target.ensureLegacyTextBlock();
        target.textBlocks.add(
          block.copyWith(
            id: '${target.id}-${timestamp.microsecondsSinceEpoch}-${block.id}',
            title: blockTitle,
            content: blockContent,
          ),
        );
        target.content = combineNoteTextBlocks(target.textBlocks);
        target.updatedAt = timestamp;
        _prependChangeLog(target.changeLogs, targetChange);
      }

      if (result.isMove && widget.note != null) {
        final source = notes.where((note) => note.id == widget.note!.id);
        if (source.isEmpty) return null;
        final sourceNote = source.first;
        sourceNote.ensureLegacyTextBlock();
        sourceNote.textBlocks.removeWhere((item) => item.id == block.id);
        sourceNote.content = combineNoteTextBlocks(sourceNote.textBlocks);
        sourceNote.updatedAt = timestamp;
        _prependChangeLog(sourceNote.changeLogs, sourceChange);
      }
      return targets.map((note) => note.title).toList();
    });

    if (targetTitles == null) {
      if (mounted) _showError('Hedef not bulunamadı; alt not aktarılmadı.');
      return;
    }

    if (result.isMove) {
      if (mounted) {
        setState(() {
          _textBlocks.removeWhere((item) => item.id == block.id);
          _previewBlockIds.remove(block.id);
          _blockTitleControllers.remove(block.id)?.dispose();
          _blockContentControllers.remove(block.id)?.dispose();
          _prependChangeLog(_changeLogs, sourceChange);
          _originalTextBlocksSnapshot = _textBlocksSnapshot(_currentTextBlocks);
        });
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            targetTitles.length == 1
                ? '“$displayName” alt notu “${targetTitles.single}” sayfasının sonuna $verb.'
                : '“$displayName” alt notu ${targetTitles.length} notun sonuna $verb.',
          ),
        ),
      );
    }
  }

  // ── Not içi arama ────────────────────────────────────────────────────────
  Future<void> _showInNoteSearch() async {
    FocusScope.of(context).unfocus();
    final controller = TextEditingController();
    final result = await showModalBottomSheet<_NoteSearchResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      useSafeArea: true,
      builder: (sheetContext) => MatTransparentSheet(
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final query = controller.text.trim();
            final results = _collectSearchResults(query);
            final searchTheme = Theme.of(sheetContext);
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: SizedBox(
                height: MediaQuery.sizeOf(sheetContext).height * 0.78,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        cursorColor: searchTheme.colorScheme.primary,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Notta ara: başlık, metin, medya, konum',
                          hintStyle: TextStyle(
                            color: searchTheme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.78),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: searchTheme.colorScheme.primary,
                          ),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close_rounded),
                                  tooltip: 'Aramayı temizle',
                                  onPressed: () {
                                    controller.clear();
                                    setSheetState(() {});
                                  },
                                ),
                          isDense: true,
                          filled: true,
                          fillColor: searchTheme.colorScheme.surface.withValues(
                            alpha: 0.62,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: searchTheme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: searchTheme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: searchTheme.colorScheme.primary.withValues(
                                alpha: 0.55,
                              ),
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: query.isEmpty
                          ? const Center(
                              child: Text('Aramak için yazmaya başlayın.'),
                            )
                          : results.isEmpty
                          ? const Center(child: Text('Sonuç bulunamadı.'))
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              itemCount: results.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = results[index];
                                return ListTile(
                                  dense: true,
                                  leading: Icon(item.icon),
                                  title: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: _highlightedSnippet(
                                    item.snippet,
                                    query,
                                  ),
                                  onTap: () =>
                                      Navigator.pop(sheetContext, item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    await _jumpToSearchResult(result);
  }

  List<_NoteSearchResult> _collectSearchResults(String rawQuery) {
    final query = rawQuery.trim();
    if (query.isEmpty) return const [];
    final needle = query.toLowerCase();

    bool matches(String value) => value.toLowerCase().contains(needle);

    final results = <_NoteSearchResult>[];
    final title = _titleController.text.trim();
    if (matches(title)) {
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.title,
          id: 'title',
          label: 'Not başlığı',
          snippet: title,
        ),
      );
    }

    for (final block in _textBlocks) {
      final blockTitle = (_blockTitleControllers[block.id]?.text ?? block.title)
          .trim();
      final blockBody =
          (_blockContentControllers[block.id]?.text ?? block.content).trim();
      if (!matches('$blockTitle\n$blockBody')) continue;
      final snippetSource = matches(blockBody) ? blockBody : blockTitle;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.textBlock,
          id: block.id,
          label:
              'Metin bölümü • ${blockTitle.isEmpty ? 'Başlıksız' : blockTitle}',
          snippet: _snippetFor(snippetSource, needle),
        ),
      );
    }

    for (var i = 0; i < _imagesFilePaths.length; i++) {
      final path = _imagesFilePaths[i];
      final name = NoteShareService.fileNameForPath(path);
      if (!matches(name)) continue;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.image,
          id: path,
          label: 'Fotoğraf ${i + 1}',
          snippet: name,
        ),
      );
    }

    for (final audio in _audios) {
      if (!matches(audio.name)) continue;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.audio,
          id: audio.id,
          label: 'Ses kaydı',
          snippet: audio.name,
        ),
      );
    }

    for (final document in _documents) {
      if (!matches(document.name)) continue;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.document,
          id: document.id,
          label: 'Belge',
          snippet: document.name,
        ),
      );
    }

    for (final video in _videos) {
      if (!matches(video.name)) continue;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.video,
          id: video.id,
          label: 'Video',
          snippet: video.name,
        ),
      );
    }

    for (var i = 0; i < _locations.length; i++) {
      final location = _locations[i];
      final searchable = [
        location.placeName ?? '',
        location.address ?? '',
        location.displayName,
        location.googleMapsUri.toString(),
      ].join(' ');
      if (!matches(searchable)) continue;
      results.add(
        _NoteSearchResult(
          kind: _NoteSearchKind.location,
          id: 'loc:$i',
          label: 'Konum',
          snippet: _snippetFor(location.displayName, needle),
        ),
      );
    }

    return results;
  }

  String _snippetFor(String text, String needle) {
    final flat = text.replaceAll('\n', ' ').trim();
    if (flat.isEmpty) return '';
    final index = needle.isEmpty ? -1 : flat.toLowerCase().indexOf(needle);
    if (index == -1) {
      return flat.length <= 110 ? flat : '${flat.substring(0, 110)}…';
    }
    final start = (index - 36).clamp(0, flat.length);
    final end = (index + needle.length + 70).clamp(0, flat.length);
    return '${start > 0 ? '…' : ''}'
        '${flat.substring(start, end)}'
        '${end < flat.length ? '…' : ''}';
  }

  Widget _highlightedSnippet(String snippet, String query) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final needle = query.trim().toLowerCase();
    final index = needle.isEmpty ? -1 : snippet.toLowerCase().indexOf(needle);
    if (index == -1) {
      return Text(
        snippet,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final highlightStyle = style?.copyWith(
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.primary,
    );
    return Text.rich(
      TextSpan(
        children: [
          if (index > 0)
            TextSpan(text: snippet.substring(0, index), style: style),
          TextSpan(
            text: snippet.substring(index, index + needle.length),
            style: highlightStyle,
          ),
          if (index + needle.length < snippet.length)
            TextSpan(
              text: snippet.substring(index + needle.length),
              style: style,
            ),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Future<void> _jumpToSearchResult(_NoteSearchResult result) async {
    if (result.kind == _NoteSearchKind.title) {
      _titleController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _titleController.text.length,
      );
      return;
    }

    final targetKey = switch (result.kind) {
      _NoteSearchKind.textBlock => _textBlockKeys[result.id],
      _NoteSearchKind.image => _photosSectionKey,
      _NoteSearchKind.audio => _audiosSectionKey,
      _NoteSearchKind.document => _documentsSectionKey,
      _NoteSearchKind.video => _videosSectionKey,
      _NoteSearchKind.location => _locationsSectionKey,
      _NoteSearchKind.title => null,
    };
    final targetContext = targetKey?.currentContext;
    if (targetContext != null) {
      await Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.1,
      );
    }

    if (result.kind != _NoteSearchKind.textBlock) return;
    setState(() => _searchHighlightBlockId = result.id);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted && _searchHighlightBlockId == result.id) {
      setState(() => _searchHighlightBlockId = null);
    }
  }

  Widget _buildTextBlockCard(
    NoteTextBlock block,
    int index,
    ThemeData appTheme,
  ) {
    final theme = Theme.of(context);
    final titleController = _blockTitleControllers[block.id]!;
    final contentController = _blockContentControllers[block.id]!;
    final isPreview = _previewBlockIds.contains(block.id);
    final bodyStyle = noteStyleForFont(
      block.textFontFamily,
      base: TextStyle(
        color: Color(block.textColorValue),
        fontSize: block.fontSize,
        height: 1.55,
      ),
    );
    final titleStyle = noteStyleForFont(
      block.titleFontFamily,
      base: TextStyle(
        color: Color(block.titleColorValue),
        fontSize: block.titleFontSize,
        fontWeight: FontWeight.w700,
      ),
    );
    final isSelected = _isMediaSelected(
      _SelectableMediaType.textBlock,
      block.id,
    );

    final content = Column(
      key: ValueKey(block.id),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_isReorderingTextBlocks)
                    MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Draggable<int>(
                        data: index,
                        feedback: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(10),
                          color: theme.colorScheme.surface,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.drag_indicator_rounded,
                                  color: theme.colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 240,
                                  ),
                                  child: Text(
                                    titleController.text.trim().isEmpty
                                        ? 'Bölüm başlığı'
                                        : titleController.text.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: titleStyle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        childWhenDragging: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: isPreview
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _activateBlockEditing(block.id),
                            child: titleController.text.trim().isEmpty
                                ? Text(
                                    'Bölüm başlığı',
                                    style: titleStyle.copyWith(
                                      color: titleStyle.color?.withValues(
                                        alpha: 0.72,
                                      ),
                                    ),
                                  )
                                : markdown.MarkdownBody(
                                    data: titleController.text,
                                    styleSheet: markdown.MarkdownStyleSheet(
                                      p: titleStyle,
                                      h1: titleStyle,
                                      h2: titleStyle,
                                      h3: titleStyle,
                                      strong: titleStyle.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                      em: titleStyle.copyWith(
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                          )
                        : TextField(
                            controller: titleController,
                            onChanged: (value) => block.title = value,
                            style: titleStyle,
                            decoration: InputDecoration(
                              hintText: 'Bölüm başlığı',
                              hintStyle: titleStyle.copyWith(
                                color: titleStyle.color?.withValues(
                                  alpha: 0.72,
                                ),
                              ),
                              filled: false,
                              fillColor: Colors.transparent,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                  ),
                  // Menü, notun özel metin rengi yerine uygulama temasını
                  // kullanmalı; aksi halde koyu notlarda açık menü üzerine
                  // beyaz yazı/ikon gelir. Seçim modunda menü gizlenir.
                  if (!_isSelectingMedia)
                    Theme(
                      data: appTheme,
                      child: GlassPopupMenuButton<String>(
                        tooltip: 'Bölüm işlemleri',
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: theme.colorScheme.onSurface,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        clipBehavior: Clip.antiAlias,
                        onSelected: (action) {
                          switch (action) {
                            case 'select':
                              _beginMediaSelection(
                                _SelectableMediaType.textBlock,
                                block.id,
                              );
                              break;
                            case 'share':
                              final shareText = _textBlockShareText(block);
                              _shareFiles(
                                const [],
                                text: shareText,
                                subject: titleController.text.trim().isEmpty
                                    ? 'Not'
                                    : titleController.text.trim(),
                              );
                              break;
                            case 'style':
                              _editTextBlockStyle(block);
                              break;
                            case 'preview':
                              setState(() => _previewBlockIds.add(block.id));
                              break;
                            case 'reorder':
                              setState(() => _isReorderingTextBlocks = true);
                              break;
                            case 'finishReorder':
                              setState(() => _isReorderingTextBlocks = false);
                              break;
                            case 'delete':
                              _removeTextBlock(block);
                              break;
                            case 'transfer':
                              _transferTextBlock(block);
                              break;
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'select',
                            child: ListTile(
                              leading: Icon(Icons.checklist_rounded),
                              title: Text('Seç'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'style',
                            child: ListTile(
                              leading: const Icon(Icons.tune_rounded),
                              title: const Text('Yazı görünümü'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          if (!isPreview)
                            const PopupMenuItem(
                              value: 'preview',
                              child: ListTile(
                                leading: Icon(Icons.visibility_outlined),
                                title: Text('Önizleme'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          PopupMenuItem(
                            value: _isReorderingTextBlocks
                                ? 'finishReorder'
                                : 'reorder',
                            child: ListTile(
                              leading: const Icon(Icons.drag_indicator_rounded),
                              title: Text(
                                _isReorderingTextBlocks
                                    ? 'Sıralamayı bitir'
                                    : 'Sırayı değiştir',
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              leading: Icon(
                                Icons.delete_outline_rounded,
                                color: theme.colorScheme.error,
                              ),
                              title: Text(
                                'Bölümü sil',
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          if (titleController.text.trim().isNotEmpty ||
                              contentController.text.trim().isNotEmpty)
                            const PopupMenuItem(
                              value: 'share',
                              child: ListTile(
                                leading: Icon(Icons.share_outlined),
                                title: Text('Paylaş'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          if (titleController.text.trim().isNotEmpty ||
                              contentController.text.trim().isNotEmpty)
                            const PopupMenuItem(
                              value: 'transfer',
                              child: ListTile(
                                leading: Icon(Icons.drive_file_move_outlined),
                                title: Text('Alt notu kopyala / taşı'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              if (isPreview)
                contentController.text.trim().isEmpty
                    ? Text(
                        'Önizlenecek Markdown metni yok.',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _activateBlockEditing(block.id),
                        child: markdown.MarkdownBody(
                          data: contentController.text,
                          styleSheet: markdown.MarkdownStyleSheet(
                            p: bodyStyle,
                            h1: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.7,
                            ),
                            h2: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.45,
                            ),
                            h3: bodyStyle.copyWith(
                              fontSize: block.fontSize * 1.2,
                            ),
                            blockquote: bodyStyle,
                            listBullet: bodyStyle,
                            strong: bodyStyle.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            code: bodyStyle.copyWith(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                      )
              else
                TextField(
                  controller: contentController,
                  focusNode: _blockContentFocusNodes[block.id],
                  onChanged: (value) => block.content = value,
                  minLines: 3,
                  maxLines: null,
                  style: bodyStyle,
                  decoration: InputDecoration(
                    hintText: 'Markdown destekli metninizi yazın…',
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip:
                          _isTranscribing && _transcriptionBlockId == block.id
                          ? 'Dinlemeyi durdur'
                          : 'Konuşmayı yazıya çevir',
                      color:
                          _isTranscribing && _transcriptionBlockId == block.id
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                      icon: Icon(
                        _isTranscribing && _transcriptionBlockId == block.id
                            ? Icons.stop_circle_outlined
                            : Icons.mic_none_rounded,
                      ),
                      onPressed: () => _toggleSpeechTranscription(block),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (index < _textBlocks.length - 1)
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
      ],
    );

    // Seçim modunda: düzenleme kilitlenir, tüm bölüm (başlık + alt metin)
    // tek dokunuşla seçilir. Böylece bölüm seçilince alt notları da seçilmiş olur.
    if (_isSelectingMedia) {
      // Hepsi seçiliyken tek bir grup çerçevesi yeterli; tek tek çift
      // çerçeve görünmemesi için blok kendi kenarını gizler.
      final hideOwnBorder = isSelected && _allTextBlocksSelected;
      return Container(
        key: ValueKey('text-block-selection-${block.id}'),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hideOwnBorder
                ? Colors.transparent
                : isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Stack(
          children: [
            AbsorbPointer(child: content),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _toggleMediaSelection(
                    _SelectableMediaType.textBlock,
                    block.id,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: _buildMediaSelectionIndicator(isSelected),
            ),
          ],
        ),
      );
    }

    // Sıralama modunda uzun basma eklemiyoruz; Draggable ile çakışmasın.
    if (_isReorderingTextBlocks) return content;

    // Arama sonucundan gelindiğinde bölüm kısa süre vurgulanır.
    final highlight = _searchHighlightBlockId == block.id;
    return Container(
      key: _textBlockKeys.putIfAbsent(block.id, () => GlobalKey()),
      decoration: highlight
          ? BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber, width: 1.6),
            )
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () =>
            _beginMediaSelection(_SelectableMediaType.textBlock, block.id),
        child: content,
      ),
    );
  }

  Widget _buildTextBlocksEditor(ThemeData appTheme) {
    final theme = Theme.of(context);
    final sectionHeaderColor = _textSectionsHeaderColorValue == null
        ? theme.textTheme.titleMedium?.color ?? theme.colorScheme.onSurface
        : Color(_textSectionsHeaderColorValue!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Metin bölümleri',
                key: ValueKey('text-blocks-label-$_selectedFont'),
                style: noteStyleForFont(
                  _selectedFont,
                  base: theme.textTheme.titleMedium?.copyWith(
                    color: sectionHeaderColor,
                    fontSize: _textSectionsHeaderFontSize,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (_isReorderingTextBlocks)
              TextButton.icon(
                onPressed: () =>
                    setState(() => _isReorderingTextBlocks = false),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Sıralamayı bitir'),
              ),
            // Seçim modunda başlığın yanında toplu seçim halkası:
            // dokununca tüm metin bölümleri (alt notların tamamı) seçilir.
            if (_textBlocks.isNotEmpty && _isSelectingMedia)
              Tooltip(
                message: _allTextBlocksSelected
                    ? 'Metin bölümlerinin seçimini bırak'
                    : 'Tüm metin bölümlerini seç',
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _toggleAllTextBlocksSelection,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildMediaSelectionIndicator(_allTextBlocksSelected),
                        const SizedBox(width: 6),
                        Text(
                          'Tümü',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _allTextBlocksSelected
                                ? theme.colorScheme.primary
                                : sectionHeaderColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Boşken alttaki büyük "İlk metin bölümünü ekle" butonu tek
            // oluşturucu olsun; buradaki küçük buton yalnızca en az bir
            // bölüm varken görünür. Böylece aynı işi yapan iki buton olmaz.
            if (_textBlocks.isNotEmpty && !_isSelectingMedia)
              TextButton.icon(
                onPressed: _addTextBlock,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Bölüm ekle'),
              ),
          ],
        ),
        if (_textBlocks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _addTextBlock,
                icon: const Icon(Icons.notes_rounded),
                label: const Text('İlk metin bölümünü ekle'),
              ),
            ),
          )
        else
          // Seçim modunda tüm metin bölümleri tek bir grup gibi çerçevelenir;
          // halka ile "Tümü" seçildiğinde çerçeve vurgulanır.
          Container(
            padding: _someTextBlocksSelected || _allTextBlocksSelected
                ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
                : EdgeInsets.zero,
            decoration: _someTextBlocksSelected || _allTextBlocksSelected
                ? BoxDecoration(
                    color: _allTextBlocksSelected
                        ? theme.colorScheme.primary.withValues(alpha: 0.05)
                        : null,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _allTextBlocksSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.primary.withValues(alpha: 0.5),
                      width: _allTextBlocksSelected ? 1.6 : 1,
                    ),
                  )
                : null,
            child: Column(
              children: List.generate(_textBlocks.length, (index) {
                return DragTarget<int>(
                  onWillAcceptWithDetails: (details) =>
                      details.data != index &&
                      details.data >= 0 &&
                      details.data < _textBlocks.length,
                  onAcceptWithDetails: (details) {
                    setState(() {
                      final block = _textBlocks.removeAt(details.data);
                      _textBlocks.insert(index, block);
                    });
                  },
                  builder: (context, candidates, rejected) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: candidates.isNotEmpty
                          ? Border.all(
                              color: theme.colorScheme.primary,
                              width: 1.5,
                            )
                          : null,
                      color: candidates.isNotEmpty
                          ? theme.colorScheme.primary.withValues(alpha: 0.06)
                          : null,
                    ),
                    child: _buildTextBlockCard(
                      _textBlocks[index],
                      index,
                      appTheme,
                    ),
                  ),
                );
              }),
            ),
          ),
        const SizedBox(height: 8),
        Divider(
          height: 20,
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    // Nota özel ölçü/düzen, genel tercihten önce yüklenir; asenkron tercih
    // okuması bu değerleri ezmesin diye `_loadPhotoSizePreference` korumalı.
    _notePhotoWidth = widget.note?.photoWidth;
    _notePhotoHeight = widget.note?.photoHeight;
    _videoLayout = widget.note?.videoLayout ?? 'list';
    if (_notePhotoWidth != null && _notePhotoHeight != null) {
      _photoWidth = _notePhotoWidth!;
      _photoHeight = _notePhotoHeight!;
    }
    _loadBackButtonPreference();
    _loadPhotoSizePreference();
    _persistedNote = widget.note;
    final createdAt = widget.note?.createdAt ?? DateTime.now();
    final initialTitle =
        widget.note?.title ??
        'Yeni Not - ${DateFormat('dd.MM.yyyy HH:mm', 'tr_TR').format(createdAt)}';
    _titleController = TextEditingController(text: initialTitle);
    _selectedColor = widget.note?.colorValue ?? 0xFFFFFFFF;
    _selectedPageTextColor = widget.note?.pageTextColorValue;
    _textSectionsHeaderColorValue = widget.note?.textSectionsHeaderColorValue;
    _textSectionsHeaderFontSize = widget.note?.textSectionsHeaderFontSize ?? 16;
    _selectedFont = widget.note?.fontFamily ?? 'default';
    _locations
      ..clear()
      ..addAll(widget.note?.locations ?? const <LocationItem>[]);
    if (widget.initialLocation != null) {
      _locations.add(widget.initialLocation!);
    }
    _coverThumbnailPath = widget.note?.coverThumbnailPath;
    _backgroundImagePath = widget.note?.backgroundImagePath;
    _hideAppBackground = widget.note?.hideAppBackground ?? false;
    _noteBackgroundOpacity = widget.note?.backgroundImageOpacity ?? 0.18;
    _noteBackgroundFit = widget.note?.backgroundImageFit ?? 'cover';
    _noteBackgroundAlignment =
        widget.note?.backgroundImageAlignment ?? 'center';
    final savedBackgroundSettings =
        widget.note?.backgroundImageDisplaySettings ?? const {};
    _noteBackgroundDisplaySettings = BackgroundDisplaySettings(
      opacity:
          (savedBackgroundSettings['opacity'] as num?)?.toDouble() ??
          _noteBackgroundOpacity,
      fit: savedBackgroundSettings['fit'] as String? ?? _noteBackgroundFit,
      alignmentX:
          (savedBackgroundSettings['alignmentX'] as num?)?.toDouble() ?? 0,
      alignmentY:
          (savedBackgroundSettings['alignmentY'] as num?)?.toDouble() ??
          switch (_noteBackgroundAlignment) {
            'top' => -1,
            'bottom' => 1,
            _ => 0,
          },
      zoom: (savedBackgroundSettings['zoom'] as num?)?.toDouble() ?? 1,
      overlayMode: savedBackgroundSettings['overlayMode'] as String? ?? 'none',
      overlayOpacity:
          (savedBackgroundSettings['overlayOpacity'] as num?)?.toDouble() ?? 0,
      blur: (savedBackgroundSettings['blur'] as num?)?.toDouble() ?? 0,
      blurredContainFill:
          savedBackgroundSettings['blurredContainFill'] as bool? ?? false,
    );
    _hasCustomNoteBackgroundAppearance =
        widget.note?.hasCustomBackgroundAppearance ?? false;
    _bottomToolbarOpacity = widget.note?.bottomBarOpacity ?? 0.94;
    _bottomToolbarShadow = widget.note?.bottomBarShadow ?? 0.18;
    _bottomToolbarColorValue = widget.note?.bottomBarColorValue;
    _reminderDateTime = widget.note?.reminderDateTime;
    _isPinned = widget.note?.isPinned ?? false;
    _changeLogs = List<ChangeLogEntry>.from(widget.note?.changeLogs ?? []);

    if (widget.note != null) {
      _textBlocks.addAll(
        widget.note!.textBlocks.map((block) => block.copyWith()),
      );
      if (_textBlocks.isEmpty && widget.note!.content.trim().isNotEmpty) {
        _textBlocks.add(
          NoteTextBlock(
            id: 'legacy-${widget.note!.id}',
            title: '',
            content: widget.note!.content,
          ),
        );
      }
      _imagesFilePaths.addAll(widget.note!.imagesFilePaths);
      _imageDisplayNames.addAll(widget.note!.imageDisplayNames);
      _audios.addAll(widget.note!.audios.map((a) => a.copyWith()));
      _documents.addAll(widget.note!.documents.map((d) => d.copyWith()));
      _videos.addAll(widget.note!.videos.map((v) => v.copyWith()));
      // Mevcut AI verilerini yükle
      _aiVisualSummary = widget.note!.aiVisualSummary;
      _aiAudioTranscript = widget.note!.aiAudioTranscript;
      _aiKeywords = List<String>.from(widget.note!.aiKeywords);
      _aiEngine = widget.note!.aiEngine;
      _aiItemAnalyses.addAll(widget.note!.aiItemAnalyses);
    }
    for (final block in _textBlocks) {
      _blockTitleControllers[block.id] = TextEditingController(
        text: block.title,
      );
      _blockContentControllers[block.id] = TextEditingController(
        text: block.content,
      );
      _blockContentFocusNodes[block.id] = FocusNode();
      // Existing saved content opens in its readable Markdown view.
      // Empty blocks (including newly added blocks) remain ready to edit.
      if (widget.note != null &&
          (block.title.trim().isNotEmpty || block.content.trim().isNotEmpty)) {
        _previewBlockIds.add(block.id);
      }
    }

    // Orijinal değerleri kaydet
    _syncOriginalState();
  }

  /// Geçerli editör durumunu "kaydedilmiş hâl" olarak işaretler.
  ///
  /// İlk açılışta ve editörden çıkmadan yapılan kayıttan sonra çağrılır;
  /// böylece gereksiz "kaydedilmemiş değişiklik" uyarısı çıkmaz.
  void _syncOriginalState() {
    _originalTitle = _titleController.text.trim();
    _originalTextBlocksSnapshot = _textBlocksSnapshot(_currentTextBlocks);
    _originalColor = _selectedColor;
    _originalPageTextColor = _selectedPageTextColor;
    _originalTextSectionsHeaderColorValue = _textSectionsHeaderColorValue;
    _originalTextSectionsHeaderFontSize = _textSectionsHeaderFontSize;
    _originalFont = _selectedFont;
    _syncOriginalMediaSnapshots();
    _originalLocations = List<LocationItem>.from(_locations);
    _originalCoverThumbnailPath = _coverThumbnailPath;
    _originalBackgroundImagePath = _backgroundImagePath;
    _originalHideAppBackground = _hideAppBackground;
    _originalNoteBackgroundOpacity = _noteBackgroundOpacity;
    _originalNoteBackgroundFit = _noteBackgroundFit;
    _originalNoteBackgroundAlignment = _noteBackgroundAlignment;
    _originalNoteBackgroundDisplaySettings = _backgroundDisplaySettingsToMap(
      _noteBackgroundDisplaySettings,
    );
    _originalHasCustomNoteBackgroundAppearance =
        _hasCustomNoteBackgroundAppearance;
    _originalBottomToolbarOpacity = _bottomToolbarOpacity;
    _originalBottomToolbarShadow = _bottomToolbarShadow;
    _originalBottomToolbarColorValue = _bottomToolbarColorValue;
    _originalPhotoWidth = _notePhotoWidth;
    _originalPhotoHeight = _notePhotoHeight;
    _originalVideoLayout = _videoLayout;
    _originalReminder = _reminderDateTime;
    _originalPinned = _isPinned;
  }

  Future<void> _loadBackButtonPreference() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showBackButton =
          preferences.getBool('show_note_editor_back_button') ?? false;
    });
  }

  Future<void> _loadPhotoSizePreference() async {
    // Nota özel ölçü varsa genel tercih onu ezmemeli.
    if (_notePhotoWidth != null && _notePhotoHeight != null) return;
    final preferences = await SharedPreferences.getInstance();
    final storedSize = preferences.getString('note_editor_photo_size');
    if (storedSize == null) return;

    final parts = storedSize.split('x');
    if (parts.length != 2) return;
    final width = int.tryParse(parts[0]);
    final height = int.tryParse(parts[1]);
    if (width == null ||
        height == null ||
        width < kPhotoSizeMin ||
        width > kPhotoSizeMax ||
        height < kPhotoSizeMin ||
        height > kPhotoSizeMax) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _photoWidth = width;
      _photoHeight = height;
    });
  }

  Future<void> _choosePhotoSize() async {
    final result = await showPhotoSizeSheet(
      context,
      initialWidth: _photoWidth,
      initialHeight: _photoHeight,
      // Not açıkken varsayılan kapsam "bu not"; tüm notları değiştirmek
      // bilinçli bir seçim olsun.
      initialScope: PhotoSizeScope.note,
      // Önizleme, nottaki gerçek bir fotoğrafla ölçünün nasıl göründüğünü
      // göstersin; notta henüz fotoğraf yoksa temsili çizim kullanılır.
      sampleImagePath: _imagesFilePaths.isNotEmpty
          ? _imagesFilePaths.first
          : null,
    );
    if (result == null || !mounted) return;
    await _applyPhotoSize(result);
  }

  Future<void> _applyPhotoSize(PhotoSizeResult result) async {
    final noteScoped = result.scope == PhotoSizeScope.note;
    setState(() {
      _notePhotoWidth = noteScoped ? result.width : null;
      _notePhotoHeight = noteScoped ? result.height : null;
      _photoWidth = result.width;
      _photoHeight = result.height;
    });

    if (!noteScoped) {
      // Genel varsayılan güncellenir; bu not da yeni varsayılanı izlesin diye
      // nota özel ölçü temizlenir.
      await _saveGlobalPhotoSize(result.width, result.height);
    }

    await _persistPhotoSizeToNote();
    if (!mounted) return;
    _showToolSnack(
      noteScoped
          ? 'Fotoğraf boyutu bu not için kaydedildi.'
          : 'Fotoğraf boyutu tüm notlar için kaydedildi.',
    );
  }

  Future<void> _saveGlobalPhotoSize(int width, int height) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      'note_editor_photo_size',
      '${width}x$height',
    );
    if (!saved && mounted) {
      _showError('Fotoğraf boyutu kaydedilemedi.');
    }
  }

  /// Nota özel ölçüyü doğrudan nota yazar; tam kayıt akışını (değişiklik
  /// günlüğü, başlık vb.) tetiklemeden yalnızca bu iki alanı günceller.
  Future<void> _persistPhotoSizeToNote() async {
    final existing = _persistedNote ?? widget.note;
    if (existing == null) return;
    try {
      final updated = await NoteStorage.updateNoteById(existing.id, (note) {
        note.photoWidth = _notePhotoWidth;
        note.photoHeight = _notePhotoHeight;
      });
      if (!updated) return;
      _persistedNote?.photoWidth = _notePhotoWidth;
      _persistedNote?.photoHeight = _notePhotoHeight;
      _originalPhotoWidth = _notePhotoWidth;
      _originalPhotoHeight = _notePhotoHeight;
    } catch (error) {
      if (mounted) _showError('Fotoğraf boyutu nota yazılamadı: $error');
    }
  }

  /// Video düzenini (`list` / `strip`) nota yazar; seçim notla birlikte kalır.
  Future<void> _setVideoLayout(String layout) async {
    if (layout == _videoLayout || (layout != 'list' && layout != 'strip')) {
      return;
    }
    setState(() => _videoLayout = layout);
    final existing = _persistedNote ?? widget.note;
    if (existing == null) return;
    try {
      final updated = await NoteStorage.updateNoteById(existing.id, (note) {
        note.videoLayout = layout;
      });
      if (!updated) return;
      _persistedNote?.videoLayout = layout;
      _originalVideoLayout = layout;
    } catch (error) {
      if (mounted) _showError('Video düzeni kaydedilemedi: $error');
    }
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
    if (_speechToText.isListening) unawaited(_speechToText.cancel());
    unawaited(_cleanupPendingRenamedMedia());
    _titleController.dispose();
    for (final controller in _blockTitleControllers.values) {
      controller.dispose();
    }
    for (final controller in _blockContentControllers.values) {
      controller.dispose();
    }
    for (final focusNode in _blockContentFocusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  // ── Değişiklik günlüğü oluştur ──
  List<ChangeLogEntry> _buildChangeLogs() {
    final existing = List<ChangeLogEntry>.from(_changeLogs);
    final changes = <String>[];
    final now = DateTime.now();

    if (_titleController.text.trim() != _originalTitle) {
      changes.add('Başlık değiştirildi');
    }
    if (_textBlocksSnapshot(_currentTextBlocks) !=
        _originalTextBlocksSnapshot) {
      changes.add('İçerik güncellendi');
    }
    if (_selectedColor != _originalColor) changes.add('Renk değiştirildi');
    if (_selectedPageTextColor != _originalPageTextColor) {
      changes.add('Sayfa metin rengi değiştirildi');
    }
    if (_selectedFont != _originalFont) changes.add('Font değiştirildi');
    if (_backgroundImagePath != _originalBackgroundImagePath) {
      changes.add(
        _backgroundImagePath == null
            ? 'Arka plan resmi kaldırıldı'
            : 'Arka plan resmi değiştirildi',
      );
    }
    if (_hideAppBackground != _originalHideAppBackground) {
      changes.add(
        _hideAppBackground
            ? 'Bu notta arka plan görseli kapatıldı'
            : 'Uygulama arka planı bu notta açıldı',
      );
    }
    if (_noteBackgroundOpacity != _originalNoteBackgroundOpacity ||
        _noteBackgroundFit != _originalNoteBackgroundFit ||
        _noteBackgroundAlignment != _originalNoteBackgroundAlignment ||
        _hasCustomNoteBackgroundAppearance !=
            _originalHasCustomNoteBackgroundAppearance) {
      changes.add('Arka plan görünümü değiştirildi');
    }
    if (_bottomToolbarOpacity != _originalBottomToolbarOpacity ||
        _bottomToolbarShadow != _originalBottomToolbarShadow ||
        _bottomToolbarColorValue != _originalBottomToolbarColorValue) {
      changes.add('Not alt çubuğu görünümü değiştirildi');
    }
    if (_textSectionsHeaderColorValue !=
            _originalTextSectionsHeaderColorValue ||
        _textSectionsHeaderFontSize != _originalTextSectionsHeaderFontSize) {
      changes.add('Metin bölümleri görünümü değiştirildi');
    }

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

    if (!_locationsEqual(_locations, _originalLocations)) {
      final difference = _locations.length - _originalLocations.length;
      if (difference == 0) {
        changes.add('Konumlar güncellendi');
      } else if (difference > 0) {
        changes.add('$difference konum eklendi');
      } else {
        changes.add('${-difference} konum kaldırıldı');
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

    if (_isPinned != _originalPinned) {
      changes.add(_isPinned ? 'Not sabitlendi' : 'Not sabitlemesi kaldırıldı');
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
      final imported = await mediaImportService.importFile(
        'media/audio',
        'm4a',
        audioId,
        sourcePath: result.filePath,
        bytes: result.bytes,
        currentNotePaths: _currentMediaPaths,
      );
      if (imported.alreadyInCurrentNote) {
        _showDuplicateMediaNotice(1);
        return;
      }
      setState(() {
        _audios.add(
          AudioItem(
            id: audioId,
            name: 'Ses Kaydı ${_audios.length + 1}',
            filePath: imported.filePath,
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
        var duplicateCount = 0;
        for (final file in files) {
          final audioId =
              'audio_${DateTime.now().microsecondsSinceEpoch}_${file.name}';
          final extension =
              file.extension ??
              (file.name.contains('.') ? file.name.split('.').last : 'm4a');
          final imported = await mediaImportService.importFile(
            'media/audio',
            extension,
            audioId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: kIsWeb || file.path == null
                ? await file.readAsBytes()
                : null,
            currentNotePaths: _currentMediaPaths,
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          setState(() {
            _audios.add(
              AudioItem(
                id: audioId,
                name: file.name,
                filePath: imported.filePath,
                durationSeconds: 0,
                isExternalFile: true,
              ),
            );
          });
        }
        _showDuplicateMediaNotice(duplicateCount);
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
      builder: (ctx) => Theme(
        data: _overlayTheme(ctx),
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
                    _recordVoiceNote();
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
                    _pickExternalAudioFile();
                  },
                ),
              ],
            ),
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
        var duplicateCount = 0;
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
          final imported = await mediaImportService.importFile(
            isPdf ? 'pdf' : 'documents',
            ext,
            documentId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: bytes,
            currentNotePaths: _currentMediaPaths,
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          setState(() {
            _documents.add(
              DocumentItem(
                id: documentId,
                name: file.name,
                extension: ext.toLowerCase(),
                sizeBytes: size,
                filePath: imported.filePath,
              ),
            );
          });
        }
        _showDuplicateMediaNotice(duplicateCount);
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
        var duplicateCount = 0;
        for (final file in pickedFiles) {
          final imageId = 'image_${DateTime.now().microsecondsSinceEpoch}';
          final extension = file.name.contains('.')
              ? file.name.split('.').last
              : 'jpg';
          final imported = await mediaImportService.importFile(
            'media/images',
            extension,
            imageId,
            sourcePath: kIsWeb ? null : file.path,
            bytes: kIsWeb ? await file.readAsBytes() : null,
            currentNotePaths: _currentMediaPaths,
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          setState(() {
            _imagesFilePaths.add(imported.filePath);
            _imageDisplayNames[imported.filePath] =
                NoteShareService.fileNameForPath(
                  imported.filePath,
                  preferredName: file.name,
                );
          });
        }
        _showDuplicateMediaNotice(duplicateCount);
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
        final imported = await mediaImportService.importFile(
          'media/images',
          'jpg',
          imageId,
          sourcePath: kIsWeb ? null : pickedFile.path,
          bytes: kIsWeb ? await pickedFile.readAsBytes() : null,
          currentNotePaths: _currentMediaPaths,
        );
        if (imported.alreadyInCurrentNote) {
          _showDuplicateMediaNotice(1);
          return;
        }
        setState(() {
          _imagesFilePaths.add(imported.filePath);
          _imageDisplayNames[imported.filePath] =
              NoteShareService.fileNameForPath(
                imported.filePath,
                preferredName: pickedFile.name,
              );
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
      builder: (ctx) => Theme(
        data: _overlayTheme(ctx),
        child: SafeArea(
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
        var duplicateCount = 0;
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
          final imported = await mediaImportService.importFile(
            'media/video',
            extension,
            videoId,
            sourcePath: kIsWeb ? null : f.path,
            bytes: bytes,
            currentNotePaths: _currentMediaPaths,
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          setState(() {
            _videos.add(
              VideoItem(
                id: videoId,
                name: f.name,
                filePath: imported.filePath,
                sizeBytes: size,
              ),
            );
          });
          _generateVideoThumbnailInBackground(videoId);
        }
        _showDuplicateMediaNotice(duplicateCount);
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
      final imported = await mediaImportService.importFile(
        'media/video',
        extension,
        videoId,
        sourcePath: kIsWeb ? null : path,
        bytes: bytes,
        currentNotePaths: _currentMediaPaths,
      );
      if (imported.alreadyInCurrentNote) {
        _showDuplicateMediaNotice(1);
        return;
      }
      final size = await file.length();
      setState(() {
        _videos.add(
          VideoItem(
            id: videoId,
            name: name,
            filePath: imported.filePath,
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
      builder: (ctx) => Theme(
        data: _overlayTheme(ctx),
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
      ),
    );
  }

  // ── Nota Medya Ekleme (alt çubuk) ────────────────────────────────────────
  /// Not ekranındaki açılır paneller uygulamanın yüzey rengini kullanır.
  /// Panel yüzeyinin parlaklığına göre okunaklı bir metin rengi üretir.
  ThemeData _overlayTheme(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surfaceContainerLow;
    final isDark =
        ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black87;
    return theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        onSurface: onSurface,
        onSurfaceVariant: isDark ? Colors.white70 : Colors.black54,
      ),
      textTheme: theme.textTheme.apply(
        bodyColor: onSurface,
        displayColor: onSurface,
      ),
    );
  }

  Future<void> _showNoteQuickAddMenu() async {
    final overlayTheme = _overlayTheme(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => MatTransparentSheet(
        radius: 20,
        child: Theme(
          data: overlayTheme,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 16.0,
                horizontal: 8.0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Nota Ekle',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: overlayTheme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: [
                      _buildNoteAddOption(
                        icon: Icons.mic_rounded,
                        label: 'Ses',
                        color: overlayTheme.colorScheme.primary,
                        textColor: overlayTheme.colorScheme.onSurface,
                        onTap: () => Navigator.pop(ctx, 'audio'),
                      ),
                      _buildNoteAddOption(
                        icon: Icons.videocam_rounded,
                        label: 'Video',
                        color: Colors.deepPurpleAccent,
                        textColor: overlayTheme.colorScheme.onSurface,
                        onTap: () => Navigator.pop(ctx, 'video'),
                      ),
                      _buildNoteAddOption(
                        icon: Icons.attach_file_rounded,
                        label: 'Belge',
                        color: Colors.blueAccent,
                        textColor: overlayTheme.colorScheme.onSurface,
                        onTap: () => Navigator.pop(ctx, 'document'),
                      ),
                      _buildNoteAddOption(
                        icon: Icons.camera_alt_rounded,
                        label: 'Foto',
                        color: Colors.deepOrangeAccent,
                        textColor: overlayTheme.colorScheme.onSurface,
                        onTap: () => Navigator.pop(ctx, 'image'),
                      ),
                      _buildNoteAddOption(
                        icon: Icons.location_on_rounded,
                        label: 'Konum',
                        color: Colors.green,
                        textColor: overlayTheme.colorScheme.onSurface,
                        onTap: () => Navigator.pop(ctx, 'location'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'audio':
        _showAudioOptions();
        break;
      case 'video':
        _showVideoOptions();
        break;
      case 'document':
        _pickDocuments();
        break;
      case 'image':
        _showImagePickerOptions();
        break;
      case 'location':
        _pickLocation();
        break;
    }
  }

  Future<void> _chooseNoteColor() async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(selectedColor: _selectedColor),
    );
    if (picked != null && mounted) {
      setState(() => _selectedColor = picked);
    }
  }

  void _showToolSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// AI işlemleri sonucu nota yazar; bu yüzden notun diskte bir karşılığı
  /// olmalı. Not henüz kaydedilmediyse kullanıcıya sorar ve editörden
  /// **çıkmadan** kaydeder.
  Future<Note?> _ensureNoteSaved() async {
    final existing = _persistedNote ?? widget.note;
    if (existing != null) return existing;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('AI için not kaydedilsin mi?'),
        content: const Text(
          'AI özeti, etiketler ve ek analizleri nota bağlı olarak saklanır.\n\n'
          'Devam etmek için not kaydedilecek. Düzenleyiciden çıkmayacaksınız; '
          'kaydettikten sonra yazmaya devam edebilirsiniz.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kaydet ve incele'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return null;

    await _saveNote(closeAfterSave: false);
    return _persistedNote ?? widget.note;
  }

  /// Düzenleyicideki mevcut notu AI ile yeniden indeksler.
  Future<void> _indexNoteWithAi() async {
    if (_isAiIndexing) return;
    final note = await _ensureNoteSaved();
    if (note == null || !mounted) return;

    setState(() => _isAiIndexing = true);
    _showToolSnack('AI ile indeksleniyor…');
    try {
      final result = await AiService.indexSingleNote(note);
      if (!mounted) return;
      setState(() {
        _aiVisualSummary = result.visualSummary;
        _aiAudioTranscript = result.audioTranscript;
        _aiKeywords = result.keywords;
        _aiEngine = result.engine;
      });
      _showToolSnack(
        result.engine == 'offline'
            ? '⚠️ Çevrimdışı indekslendi. AI bağlantısını kontrol edin.'
            : '✅ AI ile indekslendi • ${result.engineModel ?? result.engine}',
      );
    } catch (error) {
      if (!mounted) return;
      _showToolSnack('❌ İndeksleme hatası: $error');
    } finally {
      if (mounted) setState(() => _isAiIndexing = false);
    }
  }

  /// ☰ menüsünden hızlı AI bağlantı testi.
  Future<void> _testAiConnection() async {
    if (_isTestingAiConnection) return;
    setState(() => _isTestingAiConnection = true);
    _showToolSnack('AI bağlantısı test ediliyor…');
    try {
      final result = await AiService.testConnection();
      if (!mounted) return;
      _showToolSnack(result.message);
    } catch (error) {
      if (!mounted) return;
      _showToolSnack('AI bağlantı testi başarısız: $error');
    } finally {
      if (mounted) setState(() => _isTestingAiConnection = false);
    }
  }

  AiItemAnalysis? _analysisForItem(String itemType, String itemId) {
    final analyses = _currentAiItemAnalyses;
    final direct = analyses[aiItemAnalysisKey(itemType, itemId)];
    if (direct != null) return direct;
    for (final analysis in analyses.values) {
      if (analysis.members.any(
        (member) => member.itemType == itemType && member.itemId == itemId,
      )) {
        return analysis;
      }
    }
    return null;
  }

  Future<void> _deleteItemAnalysis(AiItemAnalysis analysis) async {
    final currentNote = _persistedNote ?? widget.note;
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('AI sonucunu sil?'),
        content: Text(
          '“${analysis.itemName}” analiz kaydı silinecek. Ekin kendisi korunur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Sil',
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (shouldDelete != true) return;
    final key = aiItemAnalysisKey(analysis.itemType, analysis.itemId);
    if (currentNote == null || !mounted) {
      if (mounted) setState(() => _aiItemAnalyses.remove(key));
      return;
    }
    try {
      final removed = await NoteStorage.updateNoteById(
        currentNote.id,
        (storedNote) => storedNote.aiItemAnalyses.remove(key),
      );
      if (!mounted) return;
      if (!removed) throw StateError('Not artık bulunamadı.');
      setState(() => _aiItemAnalyses.remove(key));
      _showToolSnack('AI analiz kaydı silindi. Ek dosya korundu.');
    } catch (error) {
      if (mounted) _showToolSnack('AI analiz kaydı silinemedi: $error');
    }
  }

  Future<void> _reanalyzeItemAnalysis(AiItemAnalysis previous) async {
    final currentNote = await _ensureNoteSaved();
    if (currentNote == null || !mounted) return;
    final progressKey = aiItemAnalysisKey(previous.itemType, previous.itemId);
    if (_aiItemsInProgress.contains(progressKey)) return;
    _showToolSnack('🤖 AI yeniden inceliyor…');

    final analysisNote = Note(
      id: currentNote.id,
      title: _titleController.text.trim(),
      content: '',
      createdAt: currentNote.createdAt,
      updatedAt: currentNote.updatedAt,
      imagesFilePaths: List<String>.from(_imagesFilePaths),
      audios: _audios.map((item) => item.copyWith()).toList(),
      documents: _documents.map((item) => item.copyWith()).toList(),
      videos: _videos.map((item) => item.copyWith()).toList(),
      aiItemAnalyses: Map<String, AiItemAnalysis>.from(_aiItemAnalyses),
    );
    setState(() {
      _aiItemsInProgress.add(progressKey);
      _aiReanalyzing = true;
    });
    try {
      final updated = await AiService.reanalyzeItemAnalysis(
        analysisNote,
        previous,
      );
      if (!mounted) return;
      setState(() {
        _aiItemAnalyses[aiItemAnalysisKey(updated.itemType, updated.itemId)] =
            updated;
        // Sonuç penceresi açılmadan kilidi bırak; aksi hâlde penceredeki
        // yeniden incele düğmesi sessizce geri döner.
        _aiItemsInProgress.remove(progressKey);
        _aiReanalyzing = false;
      });
      // İlk incelemede olduğu gibi, yeniden inceleme bitince de sonucu
      // kullanıcıya göster.
      await showAiItemAnalysisDialog(
        context,
        updated,
        onReanalyze: () => _reanalyzeItemAnalysis(updated),
        onDelete: () => _deleteItemAnalysis(updated),
      );
    } catch (error) {
      if (mounted) _showToolSnack('AI yeniden incelemesi başarısız: $error');
    } finally {
      if (mounted) {
        setState(() {
          _aiItemsInProgress.remove(progressKey);
          _aiReanalyzing = false;
        });
      }
    }
  }

  /// Belirtilen ek için AI isteği şu anda çalışıyor mu?
  bool _isItemAiBusy(String itemType, String itemId) =>
      _aiItemsInProgress.contains(aiItemAnalysisKey(itemType, itemId));

  /// Bir ekin listesine, "AI şu anda bu öğe üzerinde çalışıyor" bilgisini
  /// taşımak için kimlik kümesi üretir.
  Set<String> _aiBusyIdsFor(String itemType) => _aiItemsInProgress
      .where((key) => key.startsWith('$itemType:'))
      .map((key) => key.substring(itemType.length + 1))
      .toSet();

  Future<void> _runOrShowItemAnalysis({
    required String itemType,
    required String itemId,
    required String itemName,
    bool forceReanalysis = false,
  }) async {
    final key = aiItemAnalysisKey(itemType, itemId);
    final previous = _analysisForItem(itemType, itemId);
    final isReanalysis = previous != null && forceReanalysis;
    if (previous != null && !forceReanalysis) {
      await showAiItemAnalysisDialog(
        context,
        previous,
        onReanalyze: () => _reanalyzeItemAnalysis(previous),
        onDelete: () => _deleteItemAnalysis(previous),
      );
      return;
    }
    if (_aiItemsInProgress.contains(key)) return;
    final original = await _ensureNoteSaved();
    if (original == null || !mounted) return;
    final analysisNote = Note(
      id: original.id,
      title: _titleController.text.trim(),
      content: '',
      createdAt: original.createdAt,
      updatedAt: original.updatedAt,
      imagesFilePaths: List<String>.from(_imagesFilePaths),
      audios: _audios.map((item) => item.copyWith()).toList(),
      documents: _documents.map((item) => item.copyWith()).toList(),
      videos: _videos.map((item) => item.copyWith()).toList(),
      aiItemAnalyses: Map<String, AiItemAnalysis>.from(_aiItemAnalyses),
    );
    setState(() {
      _aiItemsInProgress.add(key);
      _aiReanalyzing = isReanalysis;
    });
    _showToolSnack(
      isReanalysis ? '🤖 AI yeniden inceliyor…' : '🤖 AI ile inceleniyor…',
    );
    try {
      final analysis = await AiService.indexSingleItem(
        analysisNote,
        itemType: itemType,
        itemId: itemId,
        itemName: itemName,
      );
      if (!mounted) return;
      setState(() {
        _aiItemAnalyses[key] = analysis;
        // Sonuç penceresi açılmadan kilidi bırak: penceredeki "yeniden
        // incele" düğmesi aynı anahtarı kullanıyor ve aksi hâlde sessizce
        // geri dönüyordu.
        _aiItemsInProgress.remove(key);
        _aiReanalyzing = false;
      });
      await showAiItemAnalysisDialog(
        context,
        analysis,
        onReanalyze: () => _reanalyzeItemAnalysis(analysis),
        onDelete: () => _deleteItemAnalysis(analysis),
      );
    } catch (error) {
      if (mounted) _showToolSnack('AI incelemesi tamamlanamadı: $error');
    } finally {
      if (mounted) {
        setState(() {
          _aiItemsInProgress.remove(key);
          _aiReanalyzing = false;
        });
      }
    }
  }

  List<AiItemReference> _selectedAiItems() => [
    for (final path in _imagesFilePaths)
      if (_isMediaSelected(_SelectableMediaType.image, path))
        AiItemReference(
          itemType: 'image',
          itemId: path,
          itemName: path.split(RegExp(r'[\\/]')).last,
        ),
    for (final item in _audios)
      if (_isMediaSelected(_SelectableMediaType.audio, item.id))
        AiItemReference(
          itemType: 'audio',
          itemId: item.id,
          itemName: item.name,
        ),
    for (final item in _documents)
      if (_isMediaSelected(_SelectableMediaType.document, item.id))
        AiItemReference(
          itemType: 'document',
          itemId: item.id,
          itemName: item.name,
        ),
    for (final item in _videos)
      if (_isMediaSelected(_SelectableMediaType.video, item.id))
        AiItemReference(
          itemType: 'video',
          itemId: item.id,
          itemName: item.name,
        ),
  ];

  Future<void> _analyzeSelectedFiles() async {
    final items = _selectedAiItems();
    if (items.length < 2) {
      _showToolSnack('Birlikte AI incelemesi için en az iki dosya seçin.');
      return;
    }
    final note = await _ensureNoteSaved();
    if (note == null || !mounted) return;
    const pendingKey = 'group:pending';
    if (_aiItemsInProgress.contains(pendingKey)) return;
    final selectedIds = items
        .map((item) => '${item.itemType}:${item.itemId}')
        .toSet();
    final selectedNote = Note(
      id: note.id,
      title: _titleController.text.trim(),
      content: '',
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      imagesFilePaths: items
          .where((item) => item.itemType == 'image')
          .map((item) => item.itemId)
          .toList(),
      audios: _audios
          .where((item) => selectedIds.contains('audio:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
      documents: _documents
          .where((item) => selectedIds.contains('document:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
      videos: _videos
          .where((item) => selectedIds.contains('video:${item.id}'))
          .map((item) => item.copyWith())
          .toList(),
    );
    setState(() => _aiItemsInProgress.addAll([pendingKey, ...selectedIds]));
    _showToolSnack('Seçilen ${items.length} ek birlikte inceleniyor…');
    try {
      final analysis = await AiService.indexSelectedItems(
        selectedNote,
        items: items,
      );
      if (!mounted) return;
      setState(() {
        _aiItemAnalyses[aiItemAnalysisKey('group', analysis.itemId)] = analysis;
        _selectedMedia.clear();
        // Sonuç penceresindeki yeniden inceleme kilidi kullanabilsin.
        _aiItemsInProgress.removeWhere(
          (entry) => entry == pendingKey || selectedIds.contains(entry),
        );
      });
      await showAiItemAnalysisDialog(
        context,
        analysis,
        onReanalyze: () => _reanalyzeItemAnalysis(analysis),
        onDelete: () => _deleteItemAnalysis(analysis),
      );
    } catch (error) {
      if (mounted) _showToolSnack('Toplu AI incelemesi tamamlanamadı: $error');
    } finally {
      if (mounted) {
        setState(
          () => _aiItemsInProgress.removeWhere(
            (entry) => entry == pendingKey || selectedIds.contains(entry),
          ),
        );
      }
    }
  }

  /// Alt çubuktaki sandviç menü: biçimlendirme ve görünüm araçlarını
  /// gruplu bir panelde toplar.
  Future<void> _showNoteToolsMenu() async {
    final menuTheme = _overlayTheme(context);
    Widget sectionTitle(String title) {
      final icon = switch (title) {
        'Yazı' => Icons.text_fields_rounded,
        'Renk ve görünüm' => Icons.palette_outlined,
        'Yapay Zeka' => Icons.auto_awesome_rounded,
        _ => Icons.tune_rounded,
      };
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
        child: Row(
          children: [
            Icon(icon, size: 15, color: menuTheme.colorScheme.primary),
            const SizedBox(width: 7),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.65,
                color: menuTheme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Divider(
                height: 1,
                color: menuTheme.colorScheme.outlineVariant.withValues(
                  alpha: 0.32,
                ),
              ),
            ),
          ],
        ),
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => MatTransparentSheet(
        radius: 26,
        child: Theme(
          data: menuTheme.copyWith(
            listTileTheme: ListTileThemeData(
              iconColor: menuTheme.colorScheme.primary,
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          child: SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 2, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Araçlar ve görünüm',
                          style: menuTheme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Kapat',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: menuTheme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                sectionTitle('Yazı'),
                ListTile(
                  leading: const Icon(Icons.text_format_rounded),
                  title: const Text('Sayfa yazı tipi'),
                  subtitle: const Text('Tüm metinlerin yazı tipi'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _choosePageFont();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.title_rounded),
                  title: const Text('Bölüm başlığı stili'),
                  subtitle: const Text('Renk ve boyut'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _chooseTextSectionsHeaderStyle();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.format_color_text_rounded),
                  title: const Text('Metin rengi'),
                  subtitle: const Text('Sayfadaki tüm metinler'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _choosePageTextColor();
                  },
                ),
                sectionTitle('Renk ve görünüm'),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Sayfa rengi'),
                  trailing: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Color(_selectedColor),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: menuTheme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _chooseNoteColor();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('Alt çubuk görünümü'),
                  subtitle: const Text('Saydamlık, gölge ve renk'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showNoteBottomBarSettings();
                  },
                ),
                // Tüm buzlu cam yüzeylerin saydamlığı tek pencereden ayarlanır.
                ListTile(
                  leading: const Icon(Icons.blur_on_rounded),
                  title: const Text('Frosted glass sliders'),
                  subtitle: const Text('Menü, diyalog ve cam saydamlığı'),
                  onTap: () {
                    Navigator.pop(ctx);
                    FrostedGlassSettingsDialog.show(context);
                  },
                ),
                // ── Yapay Zeka ──
                ValueListenableBuilder<AiStatusSnapshot>(
                  valueListenable: AiService.statusNotifier,
                  builder: (context, status, _) {
                    final color = switch (status.status) {
                      AiStatus.ready => Colors.green,
                      AiStatus.quota => Colors.orange,
                      AiStatus.offline => Colors.redAccent,
                      AiStatus.unknown => Colors.blueGrey,
                    };
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        sectionTitle('Yapay Zeka'),
                        ListTile(
                          leading: _isTestingAiConnection
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: color,
                                  ),
                                )
                              : Icon(Icons.circle, size: 14, color: color),
                          title: const Text('AI bağlantı durumu'),
                          subtitle: Text(
                            _isTestingAiConnection
                                ? 'Bağlantı test ediliyor…'
                                : '${status.message}\nDokunarak bağlantıyı test et',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: _isTestingAiConnection
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  _testAiConnection();
                                },
                        ),
                        ListTile(
                          leading: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.amber,
                          ),
                          title: const Text('Bu notu AI ile indeksle'),
                          subtitle: const Text(
                            'Özet ve etiketleri yeniden üret',
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _indexNoteWithAi();
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.animation_rounded),
                          title: const Text('AI animasyonu'),
                          subtitle: const Text(
                            'Çalışırken görünen ışığın stili, hızı ve rengi',
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            showAiAnimationStudio(context);
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.settings_suggest_rounded),
                          title: const Text('AI Ayarları'),
                          subtitle: const Text(
                            'Sağlayıcı, anahtar, model ve indeksleme',
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            showDialog<bool>(
                              context: context,
                              builder: (_) => const AiSettingsDialog(),
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
                sectionTitle('Sayfa'),
                if ((_persistedNote ?? widget.note) != null)
                  ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: const Text('Değişiklik geçmişi'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showChangeLog();
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.arrow_back_rounded),
                  title: const Text('Geri okunu göster'),
                  trailing: Icon(
                    _showBackButton
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: _showBackButton
                        ? menuTheme.colorScheme.primary
                        : menuTheme.colorScheme.onSurfaceVariant,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleBackButtonPreference();
                  },
                ),
                if (_imagesFilePaths.isNotEmpty ||
                    _videos.any((video) => video.thumbnailFilePath.isNotEmpty))
                  ListTile(
                    leading: const Icon(
                      Icons.photo_size_select_actual_outlined,
                    ),
                    title: const Text('Not kapağını seç'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _chooseCoverThumbnail();
                    },
                  ),
                // Tüm arka plan eylemleri tek girişte toplanır.
                ListTile(
                  leading: const Icon(Icons.wallpaper_outlined),
                  title: const Text('Arka plan'),
                  subtitle: Text(
                    _backgroundImagePath == null
                        ? 'Resim seç, opaklık ve hizalama'
                        : 'Resmi değiştir, opaklık ve hizalama',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showBackgroundMenu();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_size_select_actual_outlined),
                  title: const Text('Fotoğraf boyutu'),
                  subtitle: Text('$_photoWidth × $_photoHeight px'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _choosePhotoSize();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoteAddOption({
    required IconData icon,
    required String label,
    required Color color,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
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
      builder: (dialogContext) => MatTransparentAlertDialog(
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

  Future<void> _showNoteBottomBarSettings() async {
    final result = await showNoteBottomBarSettingsDialog(
      context: context,
      initialOpacity: _bottomToolbarOpacity,
      initialShadow: _bottomToolbarShadow,
      initialColorValue: _bottomToolbarColorValue,
    );
    if (result == null || !mounted) return;
    setState(() {
      _bottomToolbarOpacity = result.$1;
      _bottomToolbarShadow = result.$2;
      _bottomToolbarColorValue = result.$3;
    });
  }

  Future<void> _showNoteBackgroundAppearance() async {
    final result = await showDialog<BackgroundDisplaySettings>(
      context: context,
      builder: (_) => BackgroundDisplaySettingsDialog(
        imagePath: _backgroundImagePath,
        isLockScreen: false,
        title: 'Bu notun arka plan görünümü',
        initialSettings: _noteBackgroundDisplaySettings,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _noteBackgroundDisplaySettings = result;
      _noteBackgroundOpacity = result.opacity;
      _noteBackgroundFit = result.fit;
      _noteBackgroundAlignment = result.alignmentY < -0.33
          ? 'top'
          : result.alignmentY > 0.33
          ? 'bottom'
          : 'center';
      _hasCustomNoteBackgroundAppearance = true;
    });
  }

  Map<String, dynamic> _backgroundDisplaySettingsToMap(
    BackgroundDisplaySettings settings,
  ) => {
    'opacity': settings.opacity,
    'fit': settings.fit,
    'alignmentX': settings.alignmentX,
    'alignmentY': settings.alignmentY,
    'zoom': settings.zoom,
    'overlayMode': settings.overlayMode,
    'overlayOpacity': settings.overlayOpacity,
    'blur': settings.blur,
    'blurredContainFill': settings.blurredContainFill,
  };

  /// Arka planla ilgili tüm eylemler tek bir yol üzerinden yönetilir:
  /// resim seç/değiştir, resmi kaldır ve görünüm (opaklık/yerleşim).
  Future<void> _showBackgroundMenu() async {
    final menuTheme = _overlayTheme(context);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Theme(
        data: menuTheme,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: menuTheme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.35,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.wallpaper_outlined),
                title: Text(
                  _backgroundImagePath == null
                      ? 'Arka plan resmi seç'
                      : 'Arka plan resmini değiştir',
                ),
                subtitle: const Text('Ekli medyadan veya telefondan'),
                onTap: () {
                  Navigator.pop(ctx);
                  _chooseBackgroundImage();
                },
              ),
              if (_backgroundImagePath != null)
                ListTile(
                  leading: const Icon(Icons.hide_image_outlined),
                  title: const Text('Arka plan resmini kaldır'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _backgroundImagePath = null;
                      _hideAppBackground = true;
                    });
                  },
                ),
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Arka plan görünümü'),
                subtitle: const Text(
                  'Opaklık, kadraj, yakınlaştırma ve efektler',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _showNoteBackgroundAppearance();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseBackgroundImage() async {
    final candidates = <String>{
      ..._imagesFilePaths,
      ..._videos
          .map((video) => video.thumbnailFilePath)
          .where((path) => path.isNotEmpty),
      if (_backgroundImagePath?.isNotEmpty ?? false) _backgroundImagePath!,
    }.toList();
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('Arka plan resmi seç'),
        content: SizedBox(
          width: 360,
          height: candidates.isEmpty ? 72 : 280,
          child: candidates.isEmpty
              ? const Center(
                  child: Text('Bu nota henüz fotoğraf veya video eklenmemiş.'),
                )
              : GridView.builder(
                  shrinkWrap: true,
                  itemCount: candidates.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    final path = candidates[index];
                    return InkWell(
                      onTap: () => Navigator.pop(dialogContext, path),
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: NoteFileImage(path: path, fit: BoxFit.cover),
                          ),
                          if (path == _backgroundImagePath)
                            const Align(
                              alignment: Alignment.topRight,
                              child: Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final path = await _pickBackgroundImageFromPhone();
              if (path != null && dialogContext.mounted) {
                Navigator.pop(dialogContext, path);
              }
            },
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Telefondan seç'),
          ),
          if (_backgroundImagePath != null)
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, '__disable_background__'),
              child: const Text('Arka plan resmini kaldır'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (selected == '__disable_background__') {
        _backgroundImagePath = null;
        _hideAppBackground = true;
      } else {
        _backgroundImagePath = selected.isEmpty ? null : selected;
        _hideAppBackground = false;
      }
    });
  }

  Future<String?> _pickBackgroundImageFromPhone() async {
    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 90,
      );
      if (pickedFile == null) return null;
      final extension = pickedFile.name.contains('.')
          ? pickedFile.name.split('.').last
          : 'jpg';
      final imported = await mediaImportService.importFile(
        'media/images',
        extension,
        'background_${DateTime.now().microsecondsSinceEpoch}',
        sourcePath: kIsWeb ? null : pickedFile.path,
        bytes: kIsWeb ? await pickedFile.readAsBytes() : null,
        currentNotePaths: _currentMediaPaths,
      );
      return imported.filePath;
    } catch (error) {
      if (mounted) _showError('Arka plan resmi alınamadı: $error');
      return null;
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // MEDYA AKTARIMI — BUG DÜZELTİLDİ
  // ──────────────────────────────────────────────────────────────────────────
  Future<bool> _transferMedia({
    required String mediaType,
    required String mediaName,
    required Set<_SelectedMedia> mediaItems,
    required void Function(Note targetNote) onAddToTarget,
    required void Function(Note currentNote) onRemoveFromCurrentNote,
    required VoidCallback onRemoveFromCurrent,
    // Konum gibi dosya yolu olmayan öğelerde içerik tekrar kontrolünü atla.
    bool checkDuplicatePaths = true,
  }) async {
    final result = await showDialog<MediaTransferResult>(
      context: context,
      builder: (_) => MediaTransferDialog(
        currentNoteId: widget.note?.id,
        mediaType: mediaType,
        mediaName: mediaName,
      ),
    );

    if (result == null) return false;

    final notes = await NoteStorage.loadNotes();
    final targetNotes = notes
        .where((note) => result.targetNoteIds.contains(note.id))
        .toList();
    if (targetNotes.length != result.targetNoteIds.length) {
      if (mounted) _showError('Seçilen hedef notlardan biri bulunamadı.');
      return false;
    }

    // Yalnızca dosya yolu olan türler içerik tekrar kontrolüne girer;
    // konum ve metin bölümlerinin dosya yolu yoktur.
    final incomingPaths = mediaItems
        .where((item) => item.type.isFileBacked)
        .map(_pathForSelectedMedia)
        .toList();
    final transferredAnalysisKeys = <String>{};
    for (final media in mediaItems) {
      final itemType = switch (media.type) {
        _SelectableMediaType.image => 'image',
        _SelectableMediaType.audio => 'audio',
        _SelectableMediaType.document => 'document',
        _SelectableMediaType.video => 'video',
        _ => null,
      };
      if (itemType != null) {
        transferredAnalysisKeys.add(aiItemAnalysisKey(itemType, media.id));
      }
    }
    if (checkDuplicatePaths && incomingPaths.isNotEmpty) {
      try {
        for (final targetNote in targetNotes) {
          final hasDuplicate = await mediaImportService
              .hasDuplicateContentInNote(
                targetNote: targetNote,
                incomingPaths: incomingPaths,
              );
          if (hasDuplicate) {
            if (mounted) {
              _showError(
                'Seçilen hedeflerden birinde aynı içerik var. Hiçbirine aktarılmadı.',
              );
            }
            return false;
          }
        }
      } on FileSystemException catch (error) {
        if (mounted) {
          _showError('Dosya karşılaştırılamadı; aktarım yapılmadı: $error');
        }
        return false;
      } on StateError catch (error) {
        if (mounted) {
          _showError('Dosya karşılaştırılamadı; aktarım yapılmadı: $error');
        }
        return false;
      }
    }

    final timestamp = DateTime.now();
    final sourceLog = ChangeLogEntry(
      timestamp: timestamp,
      description: result.targetNoteIds.length == 1
          ? '$mediaName başka nota taşındı'
          : '$mediaName ${result.targetNoteIds.length} nota taşındı',
    );
    final targetLog = ChangeLogEntry(
      timestamp: timestamp,
      description:
          '$mediaName başka nottan ${result.isMove ? 'taşındı' : 'kopyalandı'}',
    );
    final targetTitles = await NoteStorage.updateNotes<List<String>>((
      allNotes,
    ) {
      final matchingTargets = allNotes
          .where((note) => result.targetNoteIds.contains(note.id))
          .toList();
      if (matchingTargets.length != result.targetNoteIds.length) return null;

      for (final targetNote in matchingTargets) {
        onAddToTarget(targetNote);
        _copyAiItemAnalysesToTarget(targetNote, transferredAnalysisKeys);
        _prependChangeLog(targetNote.changeLogs, targetLog);
        targetNote.updatedAt = timestamp;
      }

      if (result.isMove && widget.note != null) {
        final currentIndex = allNotes.indexWhere(
          (note) => note.id == widget.note!.id,
        );
        if (currentIndex != -1) {
          final currentNote = allNotes[currentIndex];
          onRemoveFromCurrentNote(currentNote);
          currentNote.aiItemAnalyses.removeWhere((key, analysis) {
            if (analysis.itemType == 'group') {
              return analysis.members.any(
                (member) => transferredAnalysisKeys.contains(
                  aiItemAnalysisKey(member.itemType, member.itemId),
                ),
              );
            }
            return transferredAnalysisKeys.contains(key);
          });
          _prependChangeLog(currentNote.changeLogs, sourceLog);
          currentNote.updatedAt = timestamp;
        }
      }

      return matchingTargets.map((note) => note.title).toList();
    });

    if (targetTitles == null) {
      if (mounted) _showError('Seçilen hedef notlardan biri bulunamadı.');
      return false;
    }

    if (result.isMove && mounted) {
      setState(() {
        onRemoveFromCurrent();
        _removeFromOriginalMediaSnapshots(mediaItems);
        _prependChangeLog(_changeLogs, sourceLog);
      });
    }

    if (mounted) {
      final action = result.isMove ? 'taşındı' : 'kopyalandı';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            targetTitles.length == 1
                ? '$mediaName → "${targetTitles.single}" notuna $action.'
                : '$mediaName ${targetTitles.length} nota $action.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
    return true;
  }

  void _copyAiItemAnalysesToTarget(Note target, Set<String> transferredKeys) {
    for (final analysis in _currentAiItemAnalyses.values) {
      if (analysis.itemType == 'group') {
        final memberKeys = analysis.members
            .map((member) => aiItemAnalysisKey(member.itemType, member.itemId))
            .toSet();
        if (memberKeys.isNotEmpty &&
            memberKeys.every(transferredKeys.contains)) {
          target.aiItemAnalyses[aiItemAnalysisKey('group', analysis.itemId)] =
              analysis;
        }
        continue;
      }
      final key = aiItemAnalysisKey(analysis.itemType, analysis.itemId);
      if (transferredKeys.contains(key)) target.aiItemAnalyses[key] = analysis;
    }
  }

  String _pathForSelectedMedia(_SelectedMedia media) {
    switch (media.type) {
      case _SelectableMediaType.image:
        return media.id;
      case _SelectableMediaType.audio:
        return _audios.firstWhere((item) => item.id == media.id).filePath;
      case _SelectableMediaType.document:
        return _documents.firstWhere((item) => item.id == media.id).filePath;
      case _SelectableMediaType.video:
        return _videos.firstWhere((item) => item.id == media.id).filePath;
      case _SelectableMediaType.location:
      case _SelectableMediaType.textBlock:
        // Dosya yolu yok; içerik tekrar kontrolünde kullanılmaz.
        return '';
    }
  }

  Future<void> _transferSelectedMedia() async {
    final selectedMedia = Set<_SelectedMedia>.from(_selectedMedia);
    if (selectedMedia.isEmpty) return;

    // Konumlar indeksle seçildiği için işlem başında nesnelere çeviriyoruz.
    final selectedLocations = <LocationItem>[
      for (final item in selectedMedia)
        if (item.type == _SelectableMediaType.location)
          if (_resolveLocationSelection(item.id) != null)
            _resolveLocationSelection(item.id)!,
    ];
    final selectedTextBlockIds = <String>{
      for (final item in selectedMedia)
        if (item.type == _SelectableMediaType.textBlock) item.id,
    };

    final count = selectedMedia.length;
    final transferred = await _transferMedia(
      mediaType: 'Seçili öğeleri',
      mediaName: '$count öğe',
      mediaItems: selectedMedia,
      onAddToTarget: (target) {
        for (final selected in selectedMedia) {
          switch (selected.type) {
            case _SelectableMediaType.image:
              if (!target.imagesFilePaths.contains(selected.id)) {
                target.imagesFilePaths.add(selected.id);
              }
              final displayName = _imageDisplayNames[selected.id];
              if (displayName != null) {
                target.imageDisplayNames[selected.id] = displayName;
              }
            case _SelectableMediaType.audio:
              final item = _audios.firstWhere(
                (audio) => audio.id == selected.id,
              );
              if (!target.audios.any((audio) => audio.id == item.id)) {
                target.audios.add(item.copyWith());
              }
            case _SelectableMediaType.document:
              final item = _documents.firstWhere(
                (document) => document.id == selected.id,
              );
              if (!target.documents.any((document) => document.id == item.id)) {
                target.documents.add(item.copyWith());
              }
            case _SelectableMediaType.video:
              final item = _videos.firstWhere(
                (video) => video.id == selected.id,
              );
              if (!target.videos.any((video) => video.id == item.id)) {
                target.videos.add(item.copyWith());
              }
            case _SelectableMediaType.location:
              final loc = _resolveLocationSelection(selected.id);
              if (loc != null &&
                  !target.locations.any((item) => _sameLocation(item, loc))) {
                target.locations.add(loc.copyWith());
              }
            case _SelectableMediaType.textBlock:
              final index = _textBlocks.indexWhere(
                (block) => block.id == selected.id,
              );
              if (index == -1) continue;
              final block = _textBlocks[index];
              final title =
                  _blockTitleControllers[block.id]?.text.trim() ??
                  block.title.trim();
              final content =
                  _blockContentControllers[block.id]?.text.trim() ??
                  block.content.trim();
              if (title.isEmpty && content.isEmpty) continue;
              target.ensureLegacyTextBlock();
              target.textBlocks.add(
                block.copyWith(
                  id: '${target.id}-${DateTime.now().microsecondsSinceEpoch}-${block.id}',
                  title: title,
                  content: content,
                ),
              );
              target.content = combineNoteTextBlocks(target.textBlocks);
          }
        }
      },
      onRemoveFromCurrentNote: (current) {
        current.imagesFilePaths.removeWhere(
          (path) => selectedMedia.contains((
            type: _SelectableMediaType.image,
            id: path,
          )),
        );
        for (final selected in selectedMedia) {
          if (selected.type == _SelectableMediaType.image) {
            current.imageDisplayNames.remove(selected.id);
          }
        }
        current.audios.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.audio,
            id: item.id,
          )),
        );
        current.documents.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.document,
            id: item.id,
          )),
        );
        current.videos.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.video,
            id: item.id,
          )),
        );
        if (selectedLocations.isNotEmpty) {
          current.locations.removeWhere(
            (item) => selectedLocations.any((loc) => _sameLocation(loc, item)),
          );
        }
        if (selectedTextBlockIds.isNotEmpty) {
          current.ensureLegacyTextBlock();
          current.textBlocks.removeWhere(
            (block) => selectedTextBlockIds.contains(block.id),
          );
          current.content = combineNoteTextBlocks(current.textBlocks);
        }
      },
      onRemoveFromCurrent: () {
        _imagesFilePaths.removeWhere(
          (path) => selectedMedia.contains((
            type: _SelectableMediaType.image,
            id: path,
          )),
        );
        for (final selected in selectedMedia) {
          if (selected.type == _SelectableMediaType.image) {
            _imageDisplayNames.remove(selected.id);
          }
        }
        _audios.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.audio,
            id: item.id,
          )),
        );
        _documents.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.document,
            id: item.id,
          )),
        );
        _videos.removeWhere(
          (item) => selectedMedia.contains((
            type: _SelectableMediaType.video,
            id: item.id,
          )),
        );
        if (selectedLocations.isNotEmpty) {
          _locations.removeWhere(
            (item) => selectedLocations.any((loc) => _sameLocation(loc, item)),
          );
          // Taşıma kalıcı nota da yazıldı; değişiklik günlüğünde ikinci
          // kez "konumlar güncellendi" görünmemesi için referansı eşitle.
          _originalLocations = List<LocationItem>.from(_locations);
        }
        if (selectedTextBlockIds.isNotEmpty) {
          _previewBlockIds.removeAll(selectedTextBlockIds);
          for (final id in selectedTextBlockIds) {
            _blockTitleControllers.remove(id)?.dispose();
            _blockContentControllers.remove(id)?.dispose();
            _blockContentFocusNodes.remove(id)?.dispose();
          }
          _textBlocks.removeWhere(
            (block) => selectedTextBlockIds.contains(block.id),
          );
          _originalTextBlocksSnapshot = _textBlocksSnapshot(_currentTextBlocks);
        }
      },
    );

    if (transferred && mounted) {
      setState(_selectedMedia.clear);
    }
  }

  /// Seçili medyayı bu nottan siler. Onay ister ve SnackBar ile
  /// "Geri Al" imkânı sunar; böylece yanlış silme telafi edilebilir.
  Future<void> _deleteSelectedMedia() async {
    final selected = Set<_SelectedMedia>.from(_selectedMedia);
    if (selected.isEmpty) return;

    final count = selected.length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => MatTransparentAlertDialog(
        title: const Text('Seçilenleri sil'),
        content: Text(
          '$count öğe bu nottan silinecek.\n'
          'Not kaydedilene kadar "Geri Al" ile kurtarabilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    // Geri alma için tam listelerin kopyası.
    final beforeImages = List<String>.from(_imagesFilePaths);
    final beforeAudios = List<AudioItem>.from(_audios);
    final beforeDocuments = List<DocumentItem>.from(_documents);
    final beforeVideos = List<VideoItem>.from(_videos);
    final beforeLocations = List<LocationItem>.from(_locations);
    final beforeBlocks = _currentTextBlocks;
    final beforePreviewIds = Set<String>.from(_previewBlockIds);
    final beforeCover = _coverThumbnailPath;

    final locationIndices = <int>{
      for (final item in selected)
        if (item.type == _SelectableMediaType.location)
          if (_locationIndexFromSelectionId(item.id) != null)
            _locationIndexFromSelectionId(item.id)!,
    };
    final textBlockIds = <String>{
      for (final item in selected)
        if (item.type == _SelectableMediaType.textBlock) item.id,
    };

    setState(() {
      _imagesFilePaths.removeWhere(
        (path) =>
            selected.contains((type: _SelectableMediaType.image, id: path)),
      );
      _audios.removeWhere(
        (item) =>
            selected.contains((type: _SelectableMediaType.audio, id: item.id)),
      );
      _documents.removeWhere(
        (item) => selected.contains((
          type: _SelectableMediaType.document,
          id: item.id,
        )),
      );
      _videos.removeWhere(
        (item) =>
            selected.contains((type: _SelectableMediaType.video, id: item.id)),
      );
      if (locationIndices.isNotEmpty) {
        final kept = <LocationItem>[];
        for (var i = 0; i < _locations.length; i++) {
          if (!locationIndices.contains(i)) kept.add(_locations[i]);
        }
        _locations
          ..clear()
          ..addAll(kept);
      }
      if (textBlockIds.isNotEmpty) {
        _previewBlockIds.removeAll(textBlockIds);
        for (final id in textBlockIds) {
          _blockTitleControllers.remove(id)?.dispose();
          _blockContentControllers.remove(id)?.dispose();
          _blockContentFocusNodes.remove(id)?.dispose();
        }
        _textBlocks.removeWhere((block) => textBlockIds.contains(block.id));
      }
      // Kapak silinen bir görsele bağlıysa referansı temizle.
      if (_coverThumbnailPath != null &&
          !_imagesFilePaths.contains(_coverThumbnailPath) &&
          !_videos.any(
            (video) => video.thumbnailFilePath == _coverThumbnailPath,
          )) {
        _coverThumbnailPath = null;
      }
      _selectedMedia.clear();
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$count öğe silindi.'),
          action: SnackBarAction(
            label: 'Geri Al',
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _imagesFilePaths
                  ..clear()
                  ..addAll(beforeImages);
                _audios
                  ..clear()
                  ..addAll(beforeAudios);
                _documents
                  ..clear()
                  ..addAll(beforeDocuments);
                _videos
                  ..clear()
                  ..addAll(beforeVideos);
                _locations
                  ..clear()
                  ..addAll(beforeLocations);
                _textBlocks
                  ..clear()
                  ..addAll(beforeBlocks);
                for (final block in beforeBlocks) {
                  _blockTitleControllers[block.id] ??= TextEditingController(
                    text: block.title,
                  );
                  _blockContentControllers[block.id] ??= TextEditingController(
                    text: block.content,
                  );
                  _blockContentFocusNodes[block.id] ??= FocusNode();
                }
                _previewBlockIds
                  ..clear()
                  ..addAll(beforePreviewIds);
                _coverThumbnailPath = beforeCover;
              });
            },
          ),
        ),
      );
  }

  Future<void> _renameImage(String path) async {
    final index = _imagesFilePaths.indexOf(path);
    if (index < 0) return;
    final currentName = _imageDisplayNames[path] ?? 'Fotoğraf ${index + 1}';
    final name = await showRenameItemDialog(
      context: context,
      title: 'Fotoğraf Adını Değiştir',
      labelText: 'Fotoğraf Adı',
      initialValue: currentName,
    );
    if (name == null || !mounted) return;
    try {
      final renamedPath = await NoteFileStorage.copyAttachmentWithName(
        path,
        name,
      );
      if (renamedPath != path) _pendingRenamedMediaPaths.add(renamedPath);
      if (!mounted) {
        unawaited(_cleanupPendingRenamedMedia());
        return;
      }
      final actualName = NoteShareService.fileNameForPath(renamedPath);
      setState(() {
        _replaceAiItemName(
          'image',
          path,
          currentName,
          actualName,
          newItemId: renamedPath,
        );
        _imagesFilePaths[index] = renamedPath;
        _imageDisplayNames.remove(path);
        _imageDisplayNames[renamedPath] = actualName;
        if (_coverThumbnailPath == path) _coverThumbnailPath = renamedPath;
      });
    } catch (error) {
      if (mounted) _showError('Fotoğraf yeniden adlandırılamadı: $error');
    }
  }

  Future<void> _renameAudio(int index, String newName) async {
    if (index < 0 || index >= _audios.length) return;
    final item = _audios[index];
    try {
      final newPath = await NoteFileStorage.copyAttachmentWithName(
        item.filePath,
        newName,
      );
      if (newPath != item.filePath) _pendingRenamedMediaPaths.add(newPath);
      if (!mounted) {
        unawaited(_cleanupPendingRenamedMedia());
        return;
      }
      final actualName = NoteShareService.fileNameForPath(newPath);
      setState(() {
        _replaceAiItemName('audio', item.id, item.name, actualName);
        item
          ..name = actualName
          ..filePath = newPath;
      });
    } catch (error) {
      if (mounted) _showError('Ses dosyası yeniden adlandırılamadı: $error');
    }
  }

  Future<void> _renameDocument(int index, String newName) async {
    if (index < 0 || index >= _documents.length) return;
    final item = _documents[index];
    try {
      final newPath = await NoteFileStorage.copyAttachmentWithName(
        item.filePath,
        newName,
      );
      if (newPath != item.filePath) _pendingRenamedMediaPaths.add(newPath);
      if (!mounted) {
        unawaited(_cleanupPendingRenamedMedia());
        return;
      }
      final actualName = NoteShareService.fileNameForPath(newPath);
      setState(() {
        _replaceAiItemName('document', item.id, item.name, actualName);
        item.name = actualName;
        item.filePath = newPath;
      });
    } catch (error) {
      if (mounted) _showError('Belge yeniden adlandırılamadı: $error');
    }
  }

  Future<void> _renameVideo(int index, String newName) async {
    if (index < 0 || index >= _videos.length) return;
    final item = _videos[index];
    try {
      final newPath = await NoteFileStorage.copyAttachmentWithName(
        item.filePath,
        newName,
      );
      if (newPath != item.filePath) _pendingRenamedMediaPaths.add(newPath);
      if (!mounted) {
        unawaited(_cleanupPendingRenamedMedia());
        return;
      }
      final actualName = NoteShareService.fileNameForPath(newPath);
      setState(() {
        _replaceAiItemName('video', item.id, item.name, actualName);
        item
          ..name = actualName
          ..filePath = newPath;
      });
    } catch (error) {
      if (mounted) _showError('Video yeniden adlandırılamadı: $error');
    }
  }

  void _transferImage(int index) {
    final path = _imagesFilePaths[index];
    final displayName = _imageDisplayNames[path];
    _transferMedia(
      mediaType: 'Fotoğraf',
      mediaName: displayName ?? 'Fotoğraf ${index + 1}',
      mediaItems: {(type: _SelectableMediaType.image, id: path)},
      onAddToTarget: (target) {
        if (!target.imagesFilePaths.contains(path)) {
          target.imagesFilePaths.add(path);
        }
        if (displayName != null) target.imageDisplayNames[path] = displayName;
      },
      onRemoveFromCurrentNote: (current) {
        current.imagesFilePaths.remove(path);
        current.imageDisplayNames.remove(path);
      },
      onRemoveFromCurrent: () {
        _imagesFilePaths.remove(path);
        _imageDisplayNames.remove(path);
      },
    );
  }

  void _removeImage(int index) {
    _imageDisplayNames.remove(_imagesFilePaths[index]);
    _imagesFilePaths.removeAt(index);
  }

  /// Tek bir konumu başka notlara kopyalar veya taşır.
  void _transferLocation(int index) {
    if (index < 0 || index >= _locations.length) return;
    final loc = _locations[index];
    bool sameLocation(LocationItem item) =>
        item.latitude == loc.latitude &&
        item.longitude == loc.longitude &&
        item.placeName == loc.placeName &&
        item.address == loc.address;

    _transferMedia(
      mediaType: 'Konum',
      mediaName: loc.displayName,
      mediaItems: <_SelectedMedia>{},
      checkDuplicatePaths: false,
      onAddToTarget: (target) {
        if (!target.locations.any(sameLocation)) {
          target.locations.add(loc.copyWith());
        }
      },
      onRemoveFromCurrentNote: (current) {
        current.locations.removeWhere(sameLocation);
      },
      onRemoveFromCurrent: () {
        setState(() => _locations.removeWhere(sameLocation));
      },
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // FOTOĞRAF TAM EKRAN
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _openFullScreenImage(int initialIndex) async {
    final pageController = PageController(initialPage: initialIndex);
    Timer? hideTimer;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (dialogContext) {
          var currentIndex = initialIndex;
          var controlsVisible = true;
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final safeInsets = MediaQuery.viewPaddingOf(context);

              void scheduleHide() {
                hideTimer?.cancel();
                hideTimer = Timer(const Duration(seconds: 4), () {
                  if (!context.mounted) return;
                  if (controlsVisible) {
                    setDialogState(() => controlsVisible = false);
                  }
                });
              }

              void showControls() {
                setDialogState(() => controlsVisible = true);
                scheduleHide();
              }

              void toggleControls() {
                if (controlsVisible) {
                  hideTimer?.cancel();
                  setDialogState(() => controlsVisible = false);
                } else {
                  showControls();
                }
              }

              scheduleHide();

              Widget chrome({required Widget child}) => AnimatedOpacity(
                opacity: controlsVisible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(ignoring: !controlsVisible, child: child),
              );

              return Dialog(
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
                          setDialogState(() {
                            currentIndex = index;
                            controlsVisible = true;
                          });
                          scheduleHide();
                        },
                        itemBuilder: (context, index) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: toggleControls,
                          child: InteractiveViewer(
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
                      ),
                      // Üst şerit: sayaç + buzlu cam işlem menüsü + kapat.
                      Positioned(
                        top: safeInsets.top + 8,
                        left: safeInsets.left + 8,
                        right: safeInsets.right + 8,
                        child: chrome(
                          child: Row(
                            children: [
                              const SizedBox(width: 88),
                              Expanded(
                                child: Center(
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
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  shape: BoxShape.circle,
                                ),
                                child: GlassPopupMenuButton<String>(
                                  tooltip: 'Fotoğraf işlemleri',
                                  icon: const Icon(
                                    Icons.more_vert_rounded,
                                    color: Colors.white,
                                  ),
                                  onSelected: (value) async {
                                    if (currentIndex >= _imageCount) return;
                                    final index = currentIndex;
                                    final path = _imagesFilePaths[index];
                                    final name =
                                        _imageDisplayNames[path] ??
                                        'Fotoğraf ${index + 1}';
                                    Navigator.pop(dialogContext);
                                    switch (value) {
                                      case 'rename':
                                        await _renameImage(path);
                                      case 'ai':
                                        await _runOrShowItemAnalysis(
                                          itemType: 'image',
                                          itemId: path,
                                          itemName: name,
                                        );
                                      case 'ai_reanalyze':
                                        await _runOrShowItemAnalysis(
                                          itemType: 'image',
                                          itemId: path,
                                          itemName: name,
                                          forceReanalysis: true,
                                        );
                                      case 'share':
                                        await _shareFiles(
                                          [path],
                                          text: _aiShareTextForItem(
                                            'image',
                                            path,
                                            name,
                                          ),
                                          subject: name,
                                          names: {path: name},
                                        );
                                      case 'transfer':
                                        _transferImage(index);
                                      case 'delete':
                                        setState(() => _removeImage(index));
                                    }
                                  },
                                  itemBuilder: (ctx) {
                                    final path = _imagesFilePaths[currentIndex];
                                    final hasAnalysis = _hasAiAnalysisFor(
                                      'image',
                                      path,
                                    );
                                    return [
                                      const PopupMenuItem(
                                        value: 'rename',
                                        child: Row(
                                          children: [
                                            Icon(Icons.edit_outlined, size: 18),
                                            SizedBox(width: 8),
                                            Text('Yeniden Adlandır'),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'ai',
                                        child: Row(
                                          children: [
                                            Icon(
                                              hasAnalysis
                                                  ? Icons.auto_awesome
                                                  : Icons.auto_awesome_outlined,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              hasAnalysis
                                                  ? 'AI sonucunu göster'
                                                  : 'AI ile incele',
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (hasAnalysis)
                                        const PopupMenuItem(
                                          value: 'ai_reanalyze',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.refresh_rounded,
                                                size: 18,
                                              ),
                                              SizedBox(width: 8),
                                              Text('AI ile yeniden incele'),
                                            ],
                                          ),
                                        ),
                                      const PopupMenuItem(
                                        value: 'share',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.share_outlined,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text('Paylaş'),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'transfer',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.drive_file_move_outlined,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text('Başka Nota Aktar'),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                              color: Colors.redAccent,
                                            ),
                                            const SizedBox(width: 8),
                                            const Text(
                                              'Sil',
                                              style: TextStyle(
                                                color: Colors.redAccent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ];
                                  },
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 28,
                                ),
                                tooltip: 'Kapat',
                                onPressed: () => Navigator.pop(dialogContext),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (currentIndex > 0)
                        Positioned(
                          left: safeInsets.left + 10,
                          child: chrome(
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
                        ),
                      if (currentIndex < _imageCount - 1)
                        Positioned(
                          right: safeInsets.right + 10,
                          child: chrome(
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
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      hideTimer?.cancel();
      pageController.dispose();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // FONT SEÇİCİ
  // ──────────────────────────────────────────────────────────────────────────
  // KONUM
  // ──────────────────────────────────────────────────────────────────────────
  Future<void> _pickLocation({int? index}) async {
    final result = await showDialog<LocationItem>(
      context: context,
      builder: (_) => LocationPickerDialog(
        initialLocation: index == null ? null : _locations[index],
      ),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _locations.add(result);
      } else {
        _locations[index] = result;
      }
    });
  }

  Future<void> _openLocationInMaps(LocationItem location) async {
    final opened = await LocationService.openInGoogleMaps(location);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Google Maps açılamadı.')));
    }
  }

  String get _shareSubject {
    final title = _titleController.text.trim();
    return title.isEmpty ? 'Foto Notlar' : title;
  }

  String _textBlockShareText(NoteTextBlock block) {
    final title = (_blockTitleControllers[block.id]?.text ?? block.title)
        .trim();
    final content = (_blockContentControllers[block.id]?.text ?? block.content)
        .trim();
    return [
      if (title.isNotEmpty) title,
      if (content.isNotEmpty) content,
    ].join('\n\n');
  }

  String _locationShareText(LocationItem loc) {
    return <String>[
      if (loc.placeName?.trim().isNotEmpty == true) loc.placeName!.trim(),
      if (loc.address?.trim().isNotEmpty == true) loc.address!.trim(),
      loc.googleMapsUri.toString(),
    ].join('\n');
  }

  /// Fotoğraf, ses, belge, video gibi dosyaları ve/veya düz metni
  /// (konum bağlantısı, not metni) sistem paylaşım menüsüne verir.
  Future<void> _shareFiles(
    List<String> paths, {
    String? text,
    String? subject,
    Map<String, String>? names,
  }) async {
    await NoteShareService.share(
      context: context,
      paths: paths,
      text: text,
      subject: subject ?? _shareSubject,
      names: names,
    );
  }

  /// Konumu paylaşır: WhatsApp, Telegram vb. uygulamalara Google Maps
  /// bağlantısı gönderir. Alıcı bağlantıya dokununca harita açılır.
  Future<void> _shareLocation(LocationItem loc) async {
    await _shareFiles(
      const [],
      text: _locationShareText(loc),
      subject: 'Konum',
    );
  }

  /// Seçim modundaki tüm öğeleri tek paylaşımda gönderir.
  Future<void> _shareSelectedMedia() async {
    final selected = Set<_SelectedMedia>.from(_selectedMedia);
    if (selected.isEmpty) return;

    final paths = <String>[];
    final names = <String, String>{};
    final textParts = <String>[];

    for (final item in selected) {
      switch (item.type) {
        case _SelectableMediaType.image:
          paths.add(item.id);
          final imageName = _imageDisplayNames[item.id] ?? 'Fotoğraf';
          names[item.id] = imageName;
          final imageComment = _aiShareTextForItem('image', item.id, imageName);
          if (imageComment != null) textParts.add(imageComment);
        case _SelectableMediaType.audio:
          final index = _audios.indexWhere((audio) => audio.id == item.id);
          if (index != -1) {
            final audio = _audios[index];
            paths.add(audio.filePath);
            names[audio.filePath] = audio.name;
            final comment = _aiShareTextForItem('audio', audio.id, audio.name);
            if (comment != null) textParts.add(comment);
          }
        case _SelectableMediaType.document:
          final index = _documents.indexWhere((doc) => doc.id == item.id);
          if (index != -1) {
            final doc = _documents[index];
            paths.add(doc.filePath);
            names[doc.filePath] = doc.name;
            final comment = _aiShareTextForItem('document', doc.id, doc.name);
            if (comment != null) textParts.add(comment);
          }
        case _SelectableMediaType.video:
          final index = _videos.indexWhere((video) => video.id == item.id);
          if (index != -1) {
            final video = _videos[index];
            paths.add(video.filePath);
            names[video.filePath] = video.name;
            final comment = _aiShareTextForItem('video', video.id, video.name);
            if (comment != null) textParts.add(comment);
          }
        case _SelectableMediaType.location:
          final loc = _resolveLocationSelection(item.id);
          if (loc != null) textParts.add(_locationShareText(loc));
        case _SelectableMediaType.textBlock:
          final index = _textBlocks.indexWhere((b) => b.id == item.id);
          if (index != -1) {
            final part = _textBlockShareText(_textBlocks[index]);
            if (part.isNotEmpty) textParts.add(part);
          }
      }
    }

    if (paths.isEmpty && textParts.isEmpty) {
      _showError('Paylaşılacak içerik bulunamadı.');
      return;
    }

    await _shareFiles(
      paths,
      text: textParts.isEmpty ? null : textParts.join('\n\n'),
      names: names,
    );
  }

  void _showLocationDetails(LocationItem loc) {
    final dialogTheme = _overlayTheme(context);
    String formatValue(double? value, String suffix) =>
        value == null ? '—' : '${value.toStringAsFixed(1)}$suffix';
    Widget detailRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: dialogTheme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Theme(
        data: dialogTheme,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded, color: Colors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Konum ayrıntıları',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: dialogTheme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  loc.displayName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Divider(height: 20),
                detailRow('Enlem', loc.latitude.toStringAsFixed(7)),
                detailRow('Boylam', loc.longitude.toStringAsFixed(7)),
                detailRow('Doğruluk', formatValue(loc.accuracy, ' m')),
                detailRow('İrtifa', formatValue(loc.altitude, ' m')),
                detailRow(
                  'Yön',
                  loc.heading == null
                      ? '—'
                      : '${loc.heading!.toStringAsFixed(0)}°',
                ),
                detailRow(
                  'Hız',
                  loc.speed == null
                      ? '—'
                      : '${(loc.speed! * 3.6).toStringAsFixed(1)} km/s',
                ),
                detailRow(
                  'Alınma zamanı',
                  loc.capturedAt == null
                      ? '—'
                      : DateFormat(
                          'd MMMM yyyy, HH:mm:ss',
                          'tr_TR',
                        ).format(loc.capturedAt!),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openLocationInMaps(loc);
                    },
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Google Maps\'te Aç'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
  Future<void> _saveNote({
    String? nextNoteId,
    bool closeAfterSave = true,
  }) async {
    final title = _titleController.text.trim();
    final textBlocks = _currentTextBlocks;
    final content = combineNoteTextBlocks(textBlocks);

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
      id:
          (_persistedNote ?? widget.note)?.id ??
          now.millisecondsSinceEpoch.toString(),
      title: title.isEmpty ? 'Başlıksız Not' : title,
      content: content,
      createdAt: (_persistedNote ?? widget.note)?.createdAt ?? now,
      // Değişiklik yoksa eski tarihi koru
      updatedAt: changed
          ? now
          : ((_persistedNote ?? widget.note)?.updatedAt ?? now),
      imagesFilePaths: _imagesFilePaths,
      imageDisplayNames: Map<String, String>.fromEntries(
        _imageDisplayNames.entries.where(
          (entry) => _imagesFilePaths.contains(entry.key),
        ),
      ),
      coverThumbnailPath: _coverThumbnailPath,
      backgroundImagePath: _backgroundImagePath,
      hideAppBackground: _hideAppBackground,
      backgroundImageOpacity: _noteBackgroundOpacity,
      backgroundImageFit: _noteBackgroundFit,
      backgroundImageAlignment: _noteBackgroundAlignment,
      backgroundImageDisplaySettings: _backgroundDisplaySettingsToMap(
        _noteBackgroundDisplaySettings,
      ),
      hasCustomBackgroundAppearance: _hasCustomNoteBackgroundAppearance,
      bottomBarOpacity: _bottomToolbarOpacity,
      bottomBarShadow: _bottomToolbarShadow,
      bottomBarColorValue: _bottomToolbarColorValue,
      photoWidth: _notePhotoWidth,
      photoHeight: _notePhotoHeight,
      videoLayout: _videoLayout,
      audios: _audios,
      documents: _documents,
      videos: _videos,
      colorValue: _selectedColor,
      fontFamily: _selectedFont,
      pageTextColorValue: _selectedPageTextColor,
      textSectionsHeaderColorValue: _textSectionsHeaderColorValue,
      textSectionsHeaderFontSize: _textSectionsHeaderFontSize,
      isPinned: _isPinned,
      isArchived: (_persistedNote ?? widget.note)?.isArchived ?? false,
      orderIndex: (_persistedNote ?? widget.note)?.orderIndex ?? 0,
      locations: List<LocationItem>.from(_locations),
      changeLogs: changed ? _buildChangeLogs() : _changeLogs,
      reminderDateTime: _reminderDateTime,
      aiVisualSummary: _aiVisualSummary,
      aiAudioTranscript: _aiAudioTranscript,
      aiKeywords: _aiKeywords,
      aiItemAnalyses: _currentAiItemAnalyses,
      // Elle kaydetmek, notu indeksleyen sağlayıcı bilgisini silmemeli.
      aiEngine: _aiEngine ?? (_persistedNote ?? widget.note)?.aiEngine,
      textBlocks: textBlocks,
    );

    // 1. Doğrudan yerel JSON veritabanına kaydet (Öncelikli & Atomik)
    final freshNotes = await NoteStorage.loadNotes();
    final existingIndex = freshNotes.indexWhere((n) => n.id == noteToSave.id);
    if (existingIndex != -1) {
      noteToSave.orderIndex = freshNotes[existingIndex].orderIndex;
      freshNotes[existingIndex] = noteToSave;
    } else {
      noteToSave.orderIndex = 0;
      for (final n in freshNotes) {
        n.orderIndex++;
      }
      freshNotes.insert(0, noteToSave);
    }
    await NoteStorage.saveNotes(freshNotes);
    _persistedNote = noteToSave;
    await _cleanupPendingRenamedMedia();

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

    if (!closeAfterSave) {
      // "Kaydet" artık nottan çıkarmaz: değişiklik geçmişi ve orijinal
      // değerler tazelenir, editör açık kalır.
      _changeLogs = List<ChangeLogEntry>.from(noteToSave.changeLogs);
      _syncOriginalState();
      setState(() => _isSaving = false);
      _showToolSnack('Kaydedildi ✅');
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
    final logs = _changeLogs;
    showDialog(
      context: context,
      builder: (ctx) => MatTransparentAlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.history_rounded,
              color: Theme.of(ctx).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            const Text('Değişiklik Geçmişi', style: TextStyle(fontSize: 17)),
          ],
        ),
        content: SizedBox(
          width: 350,
          child: logs.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Henüz kayıtlı değişiklik yok.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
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
                            decoration: BoxDecoration(
                              color: Theme.of(ctx).colorScheme.primary,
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
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .onSurfaceVariant,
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

  void _showDuplicateMediaNotice(int count) {
    if (mounted && count > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count dosya bu notta zaten bulunduğu için tekrar eklenmedi.',
          ),
        ),
      );
    }
  }

  // ── Çıkışta Kaydedilmemiş Değişiklik Kontrolü ──
  Future<bool> _showExitConfirmationDialog() async {
    // 1. Zaten boş bir yeni notsa veya değişiklik yoksa direkt çık
    final isNewEmpty =
        widget.note == null &&
        _titleController.text.trim().isEmpty &&
        _combinedTextContent.isEmpty &&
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
      builder: (ctx) => MatTransparentAlertDialog(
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
            child: Text(
              'Vazgeç',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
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
            child: const Text('Kaydet ve Çık'),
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
    final colorScheme = Theme.of(context).colorScheme;
    final hasCustomNoteColor = _selectedColor != 0xFFFFFFFF;
    final backgroundColor = hasCustomNoteColor
        ? Color(_selectedColor)
        : Theme.of(context).scaffoldBackgroundColor;
    final isDark =
        ThemeData.estimateBrightnessForColor(backgroundColor) ==
        Brightness.dark;
    final automaticTextColor = hasCustomNoteColor
        ? isDark
              ? Colors.white
              : Colors.black87
        : colorScheme.onSurface;
    final automaticHintColor = hasCustomNoteColor
        ? isDark
              ? Colors.white60
              : Colors.black45
        : colorScheme.onSurfaceVariant;
    final textColor = _selectedPageTextColor == null
        ? automaticTextColor
        : Color(_selectedPageTextColor!);
    final hintColor = _selectedPageTextColor == null
        ? automaticHintColor
        : Color(_selectedPageTextColor!);
    final baseTheme = Theme.of(context);
    final pageFontFamily = noteStyleForFont(_selectedFont).fontFamily;
    final pageTheme = baseTheme.copyWith(
      textTheme: baseTheme.textTheme.apply(
        fontFamily: pageFontFamily,
        bodyColor: textColor,
        displayColor: textColor,
      ),
      colorScheme: colorScheme.copyWith(
        onSurface: textColor,
        onSurfaceVariant: textColor,
      ),
    );
    final dateText = widget.note != null
        ? 'Son düzenleme: ${DateFormat('d MMMM yyyy, HH:mm', 'tr_TR').format(widget.note!.updatedAt)}'
        : 'Oluşturulma: ${DateFormat('d MMMM yyyy, HH:mm', 'tr_TR').format(DateTime.now())}';
    final effectiveBackgroundPath = _backgroundImagePath;

    return PopScope(
      canPop: _isExiting || _isSaving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_isSelectingMedia) {
          _clearMediaSelection();
          return;
        }
        await _handleExit();
      },
      child: Theme(
        data: pageTheme,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: backgroundColor),
            if (effectiveBackgroundPath != null)
              AppBackgroundImageLayer(
                path: effectiveBackgroundPath,
                settings: _noteBackgroundDisplaySettings,
              ),
            Scaffold(
              backgroundColor: effectiveBackgroundPath == null
                  ? backgroundColor
                  : Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                foregroundColor: textColor,
                automaticallyImplyLeading: false,
                leading: _isSelectingMedia
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Seçimi temizle',
                        onPressed: _clearMediaSelection,
                      )
                    : _showBackButton
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        tooltip: 'Geri',
                        onPressed: _handleExit,
                      )
                    : null,
                title: _isSelectingMedia
                    ? Text(
                        '${_selectedMedia.length} öğe seçildi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : TextField(
                        controller: _titleController,
                        maxLines: 1,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        style: noteStyleForFont(
                          _selectedFont,
                          base: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 19,
                          ),
                        ),
                        decoration: InputDecoration(
                          hintText: 'Not başlığı',
                          hintStyle: TextStyle(color: hintColor),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                actions: _isSelectingMedia
                    ? [
                        Theme(
                          data: baseTheme,
                          child: GlassPopupMenuButton<String>(
                            icon: const Icon(Icons.checklist_rounded),
                            tooltip: 'Tümünü seç veya seçimi ters çevir',
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            onSelected: (value) {
                              if (value == 'all') _selectAllMedia();
                              if (value == 'invert') _invertMediaSelection();
                            },
                            itemBuilder: (ctx) => const [
                              PopupMenuItem(
                                value: 'all',
                                child: Text('Tümünü seç'),
                              ),
                              PopupMenuItem(
                                value: 'invert',
                                child: Text('Seçimi ters çevir'),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.share_outlined),
                          tooltip: 'Seçilenleri paylaş',
                          onPressed: _shareSelectedMedia,
                        ),
                        IconButton(
                          icon: _aiItemsInProgress.contains('group:pending')
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_outlined),
                          tooltip: 'Seçilen ekleri AI ile birlikte incele',
                          onPressed:
                              _aiItemsInProgress.contains('group:pending')
                              ? null
                              : _analyzeSelectedFiles,
                        ),
                        IconButton(
                          icon: const Icon(Icons.drive_file_move_outlined),
                          tooltip: 'Seçilenleri başka nota kopyala veya taşı',
                          onPressed: _transferSelectedMedia,
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.redAccent,
                          ),
                          tooltip: 'Seçilenleri sil',
                          onPressed: _deleteSelectedMedia,
                        ),
                        const SizedBox(width: 8),
                      ]
                    : [
                        // Sık kullanılan eylemler araç çubuğunda kalır.
                        IconButton(
                          icon: const Icon(Icons.search_rounded),
                          tooltip: 'Notta ara',
                          onPressed: _showInNoteSearch,
                        ),
                        IconButton(
                          icon: Icon(
                            _isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            color: _isPinned ? Colors.amber.shade800 : null,
                          ),
                          tooltip: _isPinned
                              ? 'Sabitlemeyi kaldır'
                              : 'Notu sabitle',
                          onPressed: () =>
                              setState(() => _isPinned = !_isPinned),
                        ),
                        IconButton(
                          icon: Icon(
                            _reminderDateTime != null
                                ? Icons.alarm_on_rounded
                                : Icons.alarm_add_rounded,
                            color: _reminderDateTime != null
                                ? Colors.amber.shade800
                                : null,
                          ),
                          tooltip: _reminderDateTime != null
                              ? 'Alarm: ${DateFormat('d MMM HH:mm', 'tr_TR').format(_reminderDateTime!)}'
                              : 'Alarm / Hatırlatıcı Kur',
                          onPressed: _pickAlarm,
                        ),
                        IconButton(
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 28),
                          tooltip: 'Kaydet',
                          onPressed: _isSaving
                              ? null
                              : () => _saveNote(closeAfterSave: false),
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
                            widget.note != null &&
                                widget.navigationNotes.length > 1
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
                              KeyedSubtree(
                                key: _textBlocksSectionKey,
                                child: _buildTextBlocksEditor(baseTheme),
                              ),

                              // ── Fotoğraf Şeridi ──
                              if (_imageCount > 0) ...[
                                // Gölgenin üstten/alttan kırpılmaması için
                                // şeride, gölge ayarına göre nefes payı
                                // bırakılır; ayar değişince canlı güncellenir.
                                ListenableBuilder(
                                  listenable: PhotoShadowController.instance,
                                  builder: (context, _) {
                                    final shadow =
                                        PhotoShadowController.instance.settings;
                                    final vertical = shadow.enabled
                                        ? (shadow.blurRadius * 0.55 +
                                                  shadow.offsetY.abs() +
                                                  2)
                                              .clamp(8.0, 40.0)
                                              .toDouble()
                                        : 8.0;
                                    return SizedBox(
                                      key: _photosSectionKey,
                                      height: _photoHeight + vertical * 2,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        padding: EdgeInsets.symmetric(
                                          vertical: vertical,
                                        ),
                                        itemCount:
                                            _imageCount +
                                            (_isSelectingMedia ? 0 : 1),
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 12),
                                        itemBuilder: (context, index) {
                                          if (!_isSelectingMedia &&
                                              index == _imageCount) {
                                            return InkWell(
                                              onTap: _showImagePickerOptions,
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              child: Container(
                                                width: _photoWidth.toDouble(),
                                                decoration: BoxDecoration(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.05),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .outlineVariant,
                                                    width: 1.5,
                                                  ),
                                                ),
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .add_a_photo_outlined,
                                                      size:
                                                          _photoWidth < 104 ||
                                                              _photoHeight < 104
                                                          ? 24
                                                          : 36,
                                                      color: hintColor,
                                                    ),
                                                    if (_photoWidth >= 104 &&
                                                        _photoHeight >=
                                                            104) ...[
                                                      const SizedBox(height: 8),
                                                      Text(
                                                        'Fotoğraf Ekle',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: hintColor,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            );
                                          }
                                          final imagePath =
                                              _imagesFilePaths[index];
                                          final imageName =
                                              _imageDisplayNames[imagePath] ??
                                              'Fotoğraf ${index + 1}';
                                          final isSelected = _isMediaSelected(
                                            _SelectableMediaType.image,
                                            imagePath,
                                          );
                                          final photoOverlayScale =
                                              (_photoHeight / 210)
                                                  .clamp(0.65, 1.5)
                                                  .toDouble();
                                          return Stack(
                                            children: [
                                              GestureDetector(
                                                onLongPress: () =>
                                                    _beginMediaSelection(
                                                      _SelectableMediaType
                                                          .image,
                                                      imagePath,
                                                    ),
                                                onTap: _isSelectingMedia
                                                    ? () =>
                                                          _toggleMediaSelection(
                                                            _SelectableMediaType
                                                                .image,
                                                            imagePath,
                                                          )
                                                    : () =>
                                                          _openFullScreenImage(
                                                            index,
                                                          ),
                                                child: PhotoShadowFrame(
                                                  childBuilder: (photoRadius) => AiGlowBorder(
                                                    busy: _isItemAiBusy(
                                                      'image',
                                                      imagePath,
                                                    ),
                                                    corners: photoRadius,
                                                    child: SizedBox(
                                                      width: _photoWidth
                                                          .toDouble(),
                                                      height: _photoHeight
                                                          .toDouble(),
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            photoRadius,
                                                        child: Stack(
                                                          fit: StackFit.expand,
                                                          children: [
                                                            NoteFileImage(
                                                              path: imagePath,
                                                              fit: BoxFit.cover,
                                                            ),
                                                            if (isSelected)
                                                              ColoredBox(
                                                                color:
                                                                    Theme.of(
                                                                          context,
                                                                        )
                                                                        .colorScheme
                                                                        .primary
                                                                        .withValues(
                                                                          alpha:
                                                                              0.24,
                                                                        ),
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                bottom: 8,
                                                left: 8,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.65,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '$imageName · ${index + 1}/$_imageCount',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (_hasAiAnalysisFor(
                                                    'image',
                                                    imagePath,
                                                  ) ||
                                                  _isItemAiBusy(
                                                    'image',
                                                    imagePath,
                                                  ))
                                                Positioned(
                                                  top: 8,
                                                  left: 8,
                                                  child: Transform.scale(
                                                    scale: photoOverlayScale,
                                                    alignment:
                                                        Alignment.topLeft,
                                                    child: AiIndexedBadge(
                                                      busy: _isItemAiBusy(
                                                        'image',
                                                        imagePath,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              if (_isSelectingMedia)
                                                Positioned(
                                                  top: 8,
                                                  right: 8,
                                                  child:
                                                      _buildMediaSelectionIndicator(
                                                        isSelected,
                                                      ),
                                                )
                                              else
                                                Positioned(
                                                  top: 8,
                                                  right: 8,
                                                  child: Theme(
                                                    data: baseTheme,
                                                    child: GlassPopupMenuButton<String>(
                                                      tooltip:
                                                          'Fotoğraf işlemleri',
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              16,
                                                            ),
                                                      ),
                                                      clipBehavior:
                                                          Clip.antiAlias,
                                                      onSelected: (value) async {
                                                        switch (value) {
                                                          case 'rename':
                                                            await _renameImage(
                                                              imagePath,
                                                            );
                                                          case 'ai':
                                                            _runOrShowItemAnalysis(
                                                              itemType: 'image',
                                                              itemId: imagePath,
                                                              itemName:
                                                                  imageName,
                                                            );
                                                          case 'ai_reanalyze':
                                                            _runOrShowItemAnalysis(
                                                              itemType: 'image',
                                                              itemId: imagePath,
                                                              itemName:
                                                                  imageName,
                                                              forceReanalysis:
                                                                  true,
                                                            );
                                                          case 'share':
                                                            _shareFiles(
                                                              [imagePath],
                                                              text:
                                                                  _aiShareTextForItem(
                                                                    'image',
                                                                    imagePath,
                                                                    imageName,
                                                                  ),
                                                              subject:
                                                                  imageName,
                                                              names: {
                                                                imagePath:
                                                                    imageName,
                                                              },
                                                            );
                                                          case 'transfer':
                                                            _transferImage(
                                                              index,
                                                            );
                                                          case 'delete':
                                                            setState(
                                                              () =>
                                                                  _removeImage(
                                                                    index,
                                                                  ),
                                                            );
                                                        }
                                                      },
                                                      itemBuilder: (ctx) => [
                                                        const PopupMenuItem(
                                                          value: 'rename',
                                                          child: ListTile(
                                                            leading: Icon(
                                                              Icons
                                                                  .edit_outlined,
                                                            ),
                                                            title: Text(
                                                              'Yeniden Adlandır',
                                                            ),
                                                            contentPadding:
                                                                EdgeInsets.zero,
                                                          ),
                                                        ),
                                                        PopupMenuItem(
                                                          value: 'ai',
                                                          child: ListTile(
                                                            leading: Icon(
                                                              _hasAiAnalysisFor(
                                                                    'image',
                                                                    imagePath,
                                                                  )
                                                                  ? Icons
                                                                        .auto_awesome
                                                                  : Icons
                                                                        .auto_awesome_outlined,
                                                            ),
                                                            title: Text(
                                                              _hasAiAnalysisFor(
                                                                    'image',
                                                                    imagePath,
                                                                  )
                                                                  ? 'AI sonucunu göster'
                                                                  : 'AI ile incele',
                                                            ),
                                                            contentPadding:
                                                                EdgeInsets.zero,
                                                          ),
                                                        ),
                                                        if (_hasAiAnalysisFor(
                                                          'image',
                                                          imagePath,
                                                        ))
                                                          PopupMenuItem(
                                                            value:
                                                                'ai_reanalyze',
                                                            child: ListTile(
                                                              leading: const Icon(
                                                                Icons
                                                                    .refresh_rounded,
                                                              ),
                                                              title: const Text(
                                                                'AI ile yeniden incele',
                                                              ),
                                                              contentPadding:
                                                                  EdgeInsets
                                                                      .zero,
                                                            ),
                                                          ),
                                                        const PopupMenuItem(
                                                          value: 'share',
                                                          child: ListTile(
                                                            leading: Icon(
                                                              Icons
                                                                  .share_outlined,
                                                            ),
                                                            title: Text(
                                                              'Paylaş',
                                                            ),
                                                            contentPadding:
                                                                EdgeInsets.zero,
                                                          ),
                                                        ),
                                                        const PopupMenuItem(
                                                          value: 'transfer',
                                                          child: ListTile(
                                                            leading: Icon(
                                                              Icons
                                                                  .drive_file_move_outlined,
                                                            ),
                                                            title: Text(
                                                              'Başka Nota Aktar',
                                                            ),
                                                            contentPadding:
                                                                EdgeInsets.zero,
                                                          ),
                                                        ),
                                                        PopupMenuItem(
                                                          value: 'delete',
                                                          child: ListTile(
                                                            leading: Icon(
                                                              Icons
                                                                  .delete_outline_rounded,
                                                              color: Theme.of(ctx)
                                                                  .colorScheme
                                                                  .error,
                                                            ),
                                                            title: Text(
                                                              'Sil',
                                                              style: TextStyle(
                                                                color: Theme.of(ctx)
                                                                    .colorScheme
                                                                    .error,
                                                              ),
                                                            ),
                                                            contentPadding:
                                                                EdgeInsets.zero,
                                                          ),
                                                        ),
                                                      ],
                                                      child: Container(
                                                        width:
                                                            30 *
                                                            photoOverlayScale,
                                                        height:
                                                            30 *
                                                            photoOverlayScale,
                                                        decoration:
                                                            BoxDecoration(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                    alpha: 0.6,
                                                                  ),
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                        alignment:
                                                            Alignment.center,
                                                        child: Icon(
                                                          Icons
                                                              .more_vert_rounded,
                                                          color: Colors.white,
                                                          size:
                                                              18 *
                                                              photoOverlayScale,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Ses Kayıtları ──
                              if (_audios.isNotEmpty) ...[
                                AudioListWidget(
                                  key: _audiosSectionKey,
                                  audios: _audios,
                                  accentColor: textColor,
                                  selectionMode: _isSelectingMedia,
                                  selectedIds: _selectedIdsFor(
                                    _SelectableMediaType.audio,
                                  ),
                                  onItemLongPress: (index) =>
                                      _beginMediaSelection(
                                        _SelectableMediaType.audio,
                                        _audios[index].id,
                                      ),
                                  onSelectionTap: (index) =>
                                      _toggleMediaSelection(
                                        _SelectableMediaType.audio,
                                        _audios[index].id,
                                      ),
                                  aiIndexedIds: _currentAiItemAnalyses.values
                                      .where(
                                        (analysis) =>
                                            analysis.members.any(
                                              (member) =>
                                                  member.itemType == 'audio',
                                            ) ||
                                            analysis.itemType == 'audio',
                                      )
                                      .expand(
                                        (analysis) =>
                                            analysis.itemType == 'audio'
                                            ? [analysis.itemId]
                                            : analysis.members
                                                  .where(
                                                    (member) =>
                                                        member.itemType ==
                                                        'audio',
                                                  )
                                                  .map(
                                                    (member) => member.itemId,
                                                  ),
                                      )
                                      .toSet(),
                                  aiBusyIds: _aiBusyIdsFor('audio'),
                                  onAiAction: (index) {
                                    final item = _audios[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'audio',
                                      itemId: item.id,
                                      itemName: item.name,
                                    );
                                  },
                                  onAiReanalyze: (index) {
                                    final item = _audios[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'audio',
                                      itemId: item.id,
                                      itemName: item.name,
                                      forceReanalysis: true,
                                    );
                                  },
                                  onDelete: (idx) =>
                                      setState(() => _audios.removeAt(idx)),
                                  onRename: _renameAudio,
                                  onTransfer: (idx) {
                                    final item = _audios[idx];
                                    _transferMedia(
                                      mediaType: 'Ses Dosyası',
                                      mediaName: item.name,
                                      mediaItems: {
                                        (
                                          type: _SelectableMediaType.audio,
                                          id: item.id,
                                        ),
                                      },
                                      onAddToTarget: (t) =>
                                          t.audios.add(item.copyWith()),
                                      onRemoveFromCurrentNote: (current) =>
                                          current.audios.removeWhere(
                                            (audio) => audio.id == item.id,
                                          ),
                                      onRemoveFromCurrent: () =>
                                          _audios.removeWhere(
                                            (audio) => audio.id == item.id,
                                          ),
                                    );
                                  },
                                  onShare: (idx) {
                                    final item = _audios[idx];
                                    _shareFiles(
                                      [item.filePath],
                                      text: _aiShareTextForItem(
                                        'audio',
                                        item.id,
                                        item.name,
                                      ),
                                      subject: item.name,
                                      names: {item.filePath: item.name},
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Belgeler ──
                              if (_documents.isNotEmpty) ...[
                                DocumentListWidget(
                                  key: _documentsSectionKey,
                                  documents: _documents,
                                  accentColor: textColor,
                                  selectionMode: _isSelectingMedia,
                                  selectedIds: _selectedIdsFor(
                                    _SelectableMediaType.document,
                                  ),
                                  onItemLongPress: (index) =>
                                      _beginMediaSelection(
                                        _SelectableMediaType.document,
                                        _documents[index].id,
                                      ),
                                  onSelectionTap: (index) =>
                                      _toggleMediaSelection(
                                        _SelectableMediaType.document,
                                        _documents[index].id,
                                      ),
                                  aiIndexedIds: _currentAiItemAnalyses.values
                                      .where(
                                        (analysis) =>
                                            analysis.members.any(
                                              (member) =>
                                                  member.itemType == 'document',
                                            ) ||
                                            analysis.itemType == 'document',
                                      )
                                      .expand(
                                        (analysis) =>
                                            analysis.itemType == 'document'
                                            ? [analysis.itemId]
                                            : analysis.members
                                                  .where(
                                                    (member) =>
                                                        member.itemType ==
                                                        'document',
                                                  )
                                                  .map(
                                                    (member) => member.itemId,
                                                  ),
                                      )
                                      .toSet(),
                                  aiBusyIds: _aiBusyIdsFor('document'),
                                  onAiAction: (index) {
                                    final item = _documents[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'document',
                                      itemId: item.id,
                                      itemName: item.name,
                                    );
                                  },
                                  onAiReanalyze: (index) {
                                    final item = _documents[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'document',
                                      itemId: item.id,
                                      itemName: item.name,
                                      forceReanalysis: true,
                                    );
                                  },
                                  onDelete: (idx) =>
                                      setState(() => _documents.removeAt(idx)),
                                  onRename: _renameDocument,
                                  onTransfer: (idx) {
                                    final doc = _documents[idx];
                                    _transferMedia(
                                      mediaType: 'Belge',
                                      mediaName: doc.name,
                                      mediaItems: {
                                        (
                                          type: _SelectableMediaType.document,
                                          id: doc.id,
                                        ),
                                      },
                                      onAddToTarget: (t) =>
                                          t.documents.add(doc.copyWith()),
                                      onRemoveFromCurrentNote: (current) =>
                                          current.documents.removeWhere(
                                            (document) => document.id == doc.id,
                                          ),
                                      onRemoveFromCurrent: () =>
                                          _documents.removeWhere(
                                            (document) => document.id == doc.id,
                                          ),
                                    );
                                  },
                                  onShare: (idx) {
                                    final doc = _documents[idx];
                                    _shareFiles(
                                      [doc.filePath],
                                      text: _aiShareTextForItem(
                                        'document',
                                        doc.id,
                                        doc.name,
                                      ),
                                      subject: doc.name,
                                      names: {doc.filePath: doc.name},
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Videolar ──
                              if (_videos.isNotEmpty) ...[
                                VideoListWidget(
                                  key: _videosSectionKey,
                                  videos: _videos,
                                  accentColor: textColor,
                                  layout: _videoLayout,
                                  onLayoutChanged: _setVideoLayout,
                                  selectionMode: _isSelectingMedia,
                                  selectedIds: _selectedIdsFor(
                                    _SelectableMediaType.video,
                                  ),
                                  onItemLongPress: (index) =>
                                      _beginMediaSelection(
                                        _SelectableMediaType.video,
                                        _videos[index].id,
                                      ),
                                  onSelectionTap: (index) =>
                                      _toggleMediaSelection(
                                        _SelectableMediaType.video,
                                        _videos[index].id,
                                      ),
                                  aiIndexedIds: _currentAiItemAnalyses.values
                                      .where(
                                        (analysis) =>
                                            analysis.members.any(
                                              (member) =>
                                                  member.itemType == 'video',
                                            ) ||
                                            analysis.itemType == 'video',
                                      )
                                      .expand(
                                        (analysis) =>
                                            analysis.itemType == 'video'
                                            ? [analysis.itemId]
                                            : analysis.members
                                                  .where(
                                                    (member) =>
                                                        member.itemType ==
                                                        'video',
                                                  )
                                                  .map(
                                                    (member) => member.itemId,
                                                  ),
                                      )
                                      .toSet(),
                                  aiBusyIds: _aiBusyIdsFor('video'),
                                  onAiAction: (index) {
                                    final item = _videos[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'video',
                                      itemId: item.id,
                                      itemName: item.name,
                                    );
                                  },
                                  onAiReanalyze: (index) {
                                    final item = _videos[index];
                                    _runOrShowItemAnalysis(
                                      itemType: 'video',
                                      itemId: item.id,
                                      itemName: item.name,
                                      forceReanalysis: true,
                                    );
                                  },
                                  onGenerateThumbnail:
                                      _regenerateVideoThumbnail,
                                  onDelete: (idx) =>
                                      setState(() => _videos.removeAt(idx)),
                                  onRename: _renameVideo,
                                  onTransfer: (idx) {
                                    final vid = _videos[idx];
                                    _transferMedia(
                                      mediaType: 'Video',
                                      mediaName: vid.name,
                                      mediaItems: {
                                        (
                                          type: _SelectableMediaType.video,
                                          id: vid.id,
                                        ),
                                      },
                                      onAddToTarget: (t) =>
                                          t.videos.add(vid.copyWith()),
                                      onRemoveFromCurrentNote: (current) =>
                                          current.videos.removeWhere(
                                            (video) => video.id == vid.id,
                                          ),
                                      onRemoveFromCurrent: () =>
                                          _videos.removeWhere(
                                            (video) => video.id == vid.id,
                                          ),
                                    );
                                  },
                                  onShare: (idx) {
                                    final vid = _videos[idx];
                                    _shareFiles(
                                      [vid.filePath],
                                      text: _aiShareTextForItem(
                                        'video',
                                        vid.id,
                                        vid.name,
                                      ),
                                      subject: vid.name,
                                      names: {vid.filePath: vid.name},
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Konum Kartları ──
                              if (_locations.isNotEmpty) ...[
                                Column(
                                  key: _locationsSectionKey,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < _locations.length;
                                      i++
                                    ) ...[
                                      _buildLocationCard(_locations[i], i),
                                      const SizedBox(height: 8),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 8),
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
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: hintColor,
                                      ),
                                    ),
                                  ),
                                  if (widget.note != null &&
                                      _changeLogs.isNotEmpty)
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
                                            '${_changeLogs.length} değişiklik',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: hintColor,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // ── Alt Araç Çubuğu: yalnızca iki yüzen düğme ──
                    // Çubuk (pill) kaldırıldı: solda sandviç, sağda +.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Row(
                        children: [
                          _buildFloatingToolButton(
                            tooltip: 'Biçimlendirme ve görünüm',
                            onTap: _isLoadingPageFont
                                ? null
                                : _showNoteToolsMenu,
                            background: Color(
                              _bottomToolbarColorValue ??
                                  Theme.of(context).cardColor.toARGB32(),
                            ).withValues(alpha: _bottomToolbarOpacity),
                            child: _isLoadingPageFont
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    Icons.menu_rounded,
                                    color: colorScheme.onSurface,
                                  ),
                          ),
                          const SizedBox(width: 8),
                          ValueListenableBuilder<AiStatusSnapshot>(
                            valueListenable: AiService.statusNotifier,
                            builder: (context, status, _) {
                              final aiColor = switch (status.status) {
                                AiStatus.ready => Colors.green,
                                AiStatus.quota => Colors.orange,
                                AiStatus.offline => Colors.redAccent,
                                AiStatus.unknown => Colors.blueGrey,
                              };
                              return Tooltip(
                                message: _isTestingAiConnection
                                    ? 'AI bağlantısı test ediliyor'
                                    : 'AI bağlantısını test et • ${status.message}',
                                child: InkWell(
                                  onTap: _isTestingAiConnection
                                      ? null
                                      : _testAiConnection,
                                  customBorder: const CircleBorder(),
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Center(
                                      child: _isTestingAiConnection
                                          ? SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: aiColor,
                                              ),
                                            )
                                          : Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: aiColor,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: colorScheme.surface,
                                                  width: 1.5,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: aiColor.withValues(
                                                      alpha: 0.45,
                                                    ),
                                                    blurRadius: 4,
                                                  ),
                                                ],
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const Spacer(),
                          _buildFloatingToolButton(
                            tooltip:
                                'Ses, video, belge, fotoğraf veya konum ekle',
                            onTap: _showNoteQuickAddMenu,
                            background: colorScheme.primary,
                            glassAlpha: 0.78,
                            child: Icon(
                              Icons.add_rounded,
                              color: colorScheme.onPrimary,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_isAiIndexing || _aiItemsInProgress.isNotEmpty)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 72,
                right: 16,
                child: IgnorePointer(
                  child: AiActivityIndicator(
                    label: _aiReanalyzing
                        ? 'AI yeniden çalışıyor'
                        : 'AI çalışıyor',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Alt çubuktaki yüzen yuvarlak düğme (buzlu cam çember).
  ///
  /// [glassAlpha] camın ne kadar opak olacağını belirler; ince beyaz kenar
  /// ve arka plan bulanıklığı sayesinde not zemininin üzerinde cam gibi durur.
  Widget _buildFloatingToolButton({
    required String tooltip,
    required VoidCallback? onTap,
    required Color background,
    required Widget child,
    double glassAlpha = 0.55,
  }) {
    final shadow = _bottomToolbarShadow;
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            if (shadow > 0)
              BoxShadow(
                color: Colors.black.withValues(alpha: shadow),
                blurRadius: 6 + shadow * 28,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Material(
              color: background.withValues(alpha: glassAlpha),
              shape: CircleBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
              ),
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Konum Kartı Widget ──
  Widget _buildLocationCard(LocationItem loc, int index) {
    final metaParts = <String>[
      '${loc.latitude.toStringAsFixed(5)}, ${loc.longitude.toStringAsFixed(5)}',
      if (loc.accuracy != null) '±${loc.accuracy!.toStringAsFixed(0)} m',
      if (loc.altitude != null) '${loc.altitude!.toStringAsFixed(0)} m rakım',
    ];
    final selectionId = _locationSelectionId(index);
    final isSelected = _isMediaSelected(
      _SelectableMediaType.location,
      selectionId,
    );
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isSelectingMedia
            ? () => _toggleMediaSelection(
                _SelectableMediaType.location,
                selectionId,
              )
            : () => _openLocationInMaps(loc),
        // Uzun basma çoklu seçim içindir; ayrıntılar ⋮ menüsünde.
        onLongPress: _isSelectingMedia
            ? null
            : () => _beginMediaSelection(
                _SelectableMediaType.location,
                selectionId,
              ),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? primary.withValues(alpha: 0.12)
                : Colors.green.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? primary : Colors.green.withValues(alpha: 0.3),
              width: isSelected ? 1.6 : 1,
            ),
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
                      metaParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // Seçim modunda ⋮ yerine seçim göstergesi; değilse menü.
              if (_isSelectingMedia)
                _buildMediaSelectionIndicator(isSelected)
              else
                Theme(
                  data: _overlayTheme(context),
                  child: GlassPopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    onSelected: (value) {
                      switch (value) {
                        case 'open':
                          _openLocationInMaps(loc);
                        case 'details':
                          _showLocationDetails(loc);
                        case 'share':
                          _shareLocation(loc);
                        case 'edit':
                          _pickLocation(index: index);
                        case 'transfer':
                          _transferLocation(index);
                        case 'delete':
                          setState(() => _locations.removeAt(index));
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'open',
                        child: Row(
                          children: [
                            Icon(Icons.map_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Aç'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'details',
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Ayrıntılar'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Paylaş'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_location_alt_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Düzenle'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'transfer',
                        child: Row(
                          children: [
                            Icon(Icons.drive_file_move_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Başka Nota Kopyala / Taşı'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Sil',
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ],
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
