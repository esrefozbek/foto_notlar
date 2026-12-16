import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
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
import '../../../../widgets/bottom_bar_shadow_studio.dart';
import '../../../../widgets/ai_item_analysis_dialog.dart';
import '../../../../widgets/ai_indexed_badge.dart';
import '../../../../widgets/glass_popup_menu.dart';
import '../../../../widgets/rename_item_dialog.dart';
import '../../../../widgets/audio_list_widget.dart';
import '../../../../widgets/document_list_widget.dart';
import '../../../../widgets/media_transfer_dialog.dart';
import '../../../../widgets/voice_recorder_dialog.dart';
import '../../../../widgets/video_list_widget.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../../../widgets/location_picker_widget.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/app_background_image_layer.dart';
import '../../../../widgets/background_display_settings_dialog.dart';
import '../../../../services/location_service.dart';
import '../../../../widgets/note_file_image.dart';
import '../../../../widgets/selection_indicator.dart';
import '../../../../services/ai_animation_controller.dart';
import '../../../../services/ai_service.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/bottom_bar_shadow_controller.dart';
import '../../../../services/media_import_service.dart';
import '../../../../services/media_spacing_controller.dart';
import '../../../../services/media_thumbnail_service.dart';
import '../../../../services/note_share_service.dart';
import '../../../../services/photo_shadow_controller.dart';
import '../widgets/note_alarm_card.dart';
import '../widgets/note_appearance_dialogs.dart';
import '../widgets/note_background_dialogs.dart';
import '../widgets/note_change_log_dialog.dart';
import '../widgets/note_exit_confirmation_dialog.dart';
import '../widgets/note_full_screen_image_viewer.dart';
import '../widgets/note_in_note_search.dart';
import '../widgets/note_location_widgets.dart';
import '../widgets/note_media_picker_sheets.dart';
import '../widgets/note_quick_add_sheet.dart';
import '../widgets/note_text_block_card.dart';
import '../widgets/note_text_sections_header_dialog.dart';
import '../widgets/note_tools_menu_sheet.dart';
import '../widgets/photo_size_sheet.dart';
import '../widgets/note_order_sheet.dart';
import '../widgets/photo_note_sheet.dart';
import '../widgets/photo_note_text.dart';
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
  final Map<String, PhotoNote> _imageNotes = {};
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

  /// Video şeridindeki kart ölçüsü. Nota özel ya da genel video ölçüsü
  /// yoksa fotoğraf ölçüsünü izler.
  int _videoWidth = 210;
  int _videoHeight = 210;

  /// Nota özel fotoğraf ölçüsü; `null` ise genel tercih geçerlidir.
  int? _notePhotoWidth;
  int? _notePhotoHeight;

  /// Nota özel video kartı ölçüsü; `null` ise fotoğraf ölçüsünü izler.
  int? _noteVideoWidth;
  int? _noteVideoHeight;

  /// Video bölümünün düzeni: `list` (dikey) veya `strip` (yatay şerit).
  String _videoLayout = 'list';

  /// Not içindeki bölümlerin görünüm sırası (bkz. `_sectionIds`).
  List<String> _sectionOrder = [];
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
  late Map<String, PhotoNote> _originalImageNotes;
  late List<({String id, String name})> _originalAudioRefs;
  late List<({String id, String name})> _originalDocRefs;
  late List<({String id, String name})> _originalVideoRefs;
  late List<LocationItem> _originalLocations;
  int? _originalPhotoWidth;
  int? _originalPhotoHeight;
  int? _originalVideoWidth;
  int? _originalVideoHeight;
  String _originalVideoLayout = 'list';
  List<String> _originalSectionOrder = [];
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

  bool _imageNotesChanged() {
    if (_imageNotes.length != _originalImageNotes.length) return true;
    for (final entry in _imageNotes.entries) {
      if (_originalImageNotes[entry.key] != entry.value) return true;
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
    _originalImageNotes = Map<String, PhotoNote>.from(_imageNotes);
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
    if (_imageNotesChanged()) return true;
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
        _notePhotoHeight != _originalPhotoHeight ||
        _noteVideoWidth != _originalVideoWidth ||
        _noteVideoHeight != _originalVideoHeight) {
      return true;
    }
    if (_videoLayout != _originalVideoLayout) return true;
    if (!listEquals(_sectionOrder, _originalSectionOrder)) return true;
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
    final result = await showTextSectionsHeaderStyleDialog(
      context: context,
      selectedFont: _selectedFont,
      initialColorValue: _textSectionsHeaderColorValue,
      initialFontSize: _textSectionsHeaderFontSize,
    );
    if (result == null || !mounted) return;
    setState(() {
      _textSectionsHeaderColorValue = result.colorValue;
      _textSectionsHeaderFontSize = result.fontSize;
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
    final result = await showInNoteSearchSheet(
      context: context,
      collectResults: (query) => collectInNoteSearchResults(
        rawQuery: query,
        title: _titleController.text,
        textBlocks: _textBlocks
            .map(
              (block) => (
                id: block.id,
                title: _blockTitleControllers[block.id]?.text ?? block.title,
                content:
                    _blockContentControllers[block.id]?.text ?? block.content,
              ),
            )
            .toList(),
        imagePaths: _imagesFilePaths,
        audios: _audios,
        documents: _documents,
        videos: _videos,
        locations: _locations,
      ),
    );
    if (result == null || !mounted) return;
    await _jumpToSearchResult(result);
  }

  Future<void> _jumpToSearchResult(NoteSearchResult result) async {
    if (result.kind == NoteSearchKind.title) {
      _titleController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _titleController.text.length,
      );
      return;
    }

    final targetKey = switch (result.kind) {
      NoteSearchKind.textBlock => _textBlockKeys[result.id],
      NoteSearchKind.image => _photosSectionKey,
      NoteSearchKind.audio => _audiosSectionKey,
      NoteSearchKind.document => _documentsSectionKey,
      NoteSearchKind.video => _videosSectionKey,
      NoteSearchKind.location => _locationsSectionKey,
      NoteSearchKind.title => null,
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

    if (result.kind != NoteSearchKind.textBlock) return;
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
    final titleController = _blockTitleControllers[block.id]!;
    final contentController = _blockContentControllers[block.id]!;
    final isSelected = _isMediaSelected(
      _SelectableMediaType.textBlock,
      block.id,
    );
    return NoteTextBlockCard(
      cardKey: _textBlockKeys.putIfAbsent(block.id, () => GlobalKey()),
      block: block,
      index: index,
      totalBlocks: _textBlocks.length,
      appTheme: appTheme,
      titleController: titleController,
      contentController: contentController,
      contentFocusNode: _blockContentFocusNodes[block.id],
      isPreview: _previewBlockIds.contains(block.id),
      isReordering: _isReorderingTextBlocks,
      isSelecting: _isSelectingMedia,
      isSelected: isSelected,
      allBlocksSelected: _allTextBlocksSelected,
      isHighlighted: _searchHighlightBlockId == block.id,
      isTranscribingThisBlock:
          _isTranscribing && _transcriptionBlockId == block.id,
      selectionIndicator: _buildMediaSelectionIndicator(isSelected),
      onActivateEditing: () => _activateBlockEditing(block.id),
      onToggleSpeechTranscription: () => _toggleSpeechTranscription(block),
      onBeginSelection: () =>
          _beginMediaSelection(_SelectableMediaType.textBlock, block.id),
      onToggleSelection: () =>
          _toggleMediaSelection(_SelectableMediaType.textBlock, block.id),
      onMenuAction: (action) {
        switch (action) {
          case 'select':
            _beginMediaSelection(_SelectableMediaType.textBlock, block.id);
          case 'share':
            _shareFiles(
              const [],
              text: _textBlockShareText(block),
              subject: titleController.text.trim().isEmpty
                  ? 'Not'
                  : titleController.text.trim(),
            );
          case 'style':
            _editTextBlockStyle(block);
          case 'preview':
            setState(() => _previewBlockIds.add(block.id));
          case 'reorder':
            setState(() => _isReorderingTextBlocks = true);
          case 'finishReorder':
            setState(() => _isReorderingTextBlocks = false);
          case 'delete':
            _removeTextBlock(block);
          case 'transfer':
            _transferTextBlock(block);
        }
      },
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
    _noteVideoWidth = widget.note?.videoWidth;
    _noteVideoHeight = widget.note?.videoHeight;
    _videoLayout = widget.note?.videoLayout ?? 'list';
    _sectionOrder = List<String>.from(widget.note?.sectionOrder ?? const []);
    if (_notePhotoWidth != null && _notePhotoHeight != null) {
      _photoWidth = _notePhotoWidth!;
      _photoHeight = _notePhotoHeight!;
    }
    if (_noteVideoWidth != null && _noteVideoHeight != null) {
      _videoWidth = _noteVideoWidth!;
      _videoHeight = _noteVideoHeight!;
    } else {
      // Eski notlarda video ölçüsü yok; fotoğraf ölçüsünü izler.
      _videoWidth = _photoWidth;
      _videoHeight = _photoHeight;
    }
    _loadBackButtonPreference();
    // Video tercihi okunmadan önce fotoğraf tercihi yüklenmeli; video
    // ölçüsü yoksa fotoğraf ölçüsüne düşecek.
    unawaited(
      _loadPhotoSizePreference().then((_) => _loadVideoSizePreference()),
    );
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
      _imageNotes.addAll(widget.note!.imageNotes);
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
    _originalVideoWidth = _noteVideoWidth;
    _originalVideoHeight = _noteVideoHeight;
    _originalVideoLayout = _videoLayout;
    _originalSectionOrder = List<String>.from(_sectionOrder);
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

  /// `genişlikxyükseklik` biçimindeki kayıtlı ölçüyü okur; aralık dışı ya da
  /// bozuk kayıt `null` döner.
  (int, int)? _parseStoredMediaSize(String? storedSize) {
    if (storedSize == null) return null;
    final parts = storedSize.split('x');
    if (parts.length != 2) return null;
    final width = int.tryParse(parts[0]);
    final height = int.tryParse(parts[1]);
    if (width == null ||
        height == null ||
        width < kPhotoSizeMin ||
        width > kPhotoSizeMax ||
        height < kPhotoSizeMin ||
        height > kPhotoSizeMax) {
      return null;
    }
    return (width, height);
  }

  Future<void> _loadPhotoSizePreference() async {
    // Nota özel ölçü varsa genel tercih onu ezmemeli.
    if (_notePhotoWidth != null && _notePhotoHeight != null) return;
    final preferences = await SharedPreferences.getInstance();
    final size = _parseStoredMediaSize(
      preferences.getString('note_editor_photo_size'),
    );
    if (size == null) return;

    if (!mounted) return;
    setState(() {
      _photoWidth = size.$1;
      _photoHeight = size.$2;
    });
  }

  Future<void> _loadVideoSizePreference() async {
    // Nota özel video ölçüsü varsa genel tercih onu ezmemeli.
    if (_noteVideoWidth != null && _noteVideoHeight != null) return;
    final preferences = await SharedPreferences.getInstance();
    final size = _parseStoredMediaSize(
      preferences.getString('note_editor_video_size'),
    );
    if (!mounted) return;
    setState(() {
      if (size != null) {
        _videoWidth = size.$1;
        _videoHeight = size.$2;
      } else {
        // Video ölçüsü hiç ayarlanmamışsa fotoğraf ölçüsünü izle.
        _videoWidth = _photoWidth;
        _videoHeight = _photoHeight;
      }
    });
  }

  Future<void> _choosePhotoSize() async {
    final result = await showPhotoSizeSheet(
      context,
      initialWidth: _photoWidth,
      initialHeight: _photoHeight,
      initialVideoWidth: _videoWidth,
      initialVideoHeight: _videoHeight,
      // Not açıkken varsayılan kapsam "bu not"; tüm notları değiştirmek
      // bilinçli bir seçim olsun.
      initialScope: PhotoSizeScope.note,
      // Önizleme, nottaki gerçek bir fotoğrafla ölçünün nasıl göründüğünü
      // göstersin; gölge stüdyosu bu listedeki diğer fotoğraflara da
      // kaydırılarak geçilebilir. Notta henüz fotoğraf yoksa temsili çizim
      // kullanılır.
      sampleImagePaths: List<String>.from(_imagesFilePaths),
    );
    if (result == null || !mounted) return;
    await _applyPhotoSize(result);
  }

  Future<void> _applyPhotoSize(PhotoSizeResult result) async {
    final noteScoped = result.scope == PhotoSizeScope.note;
    final applyPhotos = result.target != PhotoSizeTarget.videos;
    final applyVideos = result.target != PhotoSizeTarget.photos;
    // Fotoğrafa dokunulmadığında video ölçüsü değişmemeli; mevcut etkin
    // değeri sabitleyerek ölçünün istemeden kaymasını engelle.
    final frozenVideoWidth = _videoWidth;
    final frozenVideoHeight = _videoHeight;
    // "Tüm notlar" + yalnızca fotoğraf seçildiğinde, diğer notların video
    // kartları yeni fotoğraf ölçüsünü izlemesin diye genel video ölçüsünü
    // fotoğraf kaydedilmeden önceki haliyle dondur.
    final globalVideoFreeze = !noteScoped && !applyVideos
        ? await _resolveGlobalVideoSize()
        : null;

    setState(() {
      if (applyPhotos) {
        _notePhotoWidth = noteScoped ? result.width : null;
        _notePhotoHeight = noteScoped ? result.height : null;
        _photoWidth = result.width;
        _photoHeight = result.height;
      }
      if (applyVideos) {
        _noteVideoWidth = noteScoped ? result.width : null;
        _noteVideoHeight = noteScoped ? result.height : null;
        _videoWidth = result.width;
        _videoHeight = result.height;
      } else if (noteScoped) {
        // Yalnızca fotoğraf değişirken video, fotoğraf ölçüsünü izlemeyi
        // bırakmasın diye mevcut ölçüsüyle nota yazılır.
        _noteVideoWidth = frozenVideoWidth;
        _noteVideoHeight = frozenVideoHeight;
      }
    });

    if (!noteScoped) {
      // Genel varsayılan güncellenir; bu not da yeni varsayılanı izlesin diye
      // nota özel ölçü temizlenir.
      if (applyPhotos) await _saveGlobalPhotoSize(result.width, result.height);
      if (applyVideos) {
        await _saveGlobalVideoSize(result.width, result.height);
      } else if (globalVideoFreeze != null) {
        // Fotoğrafa özel genel ölçü, video kartlarını sürüklemesin.
        await _saveGlobalVideoSize(globalVideoFreeze.$1, globalVideoFreeze.$2);
      }
    }

    await _persistMediaSizesToNote(
      writePhotos: applyPhotos,
      writeVideos: applyVideos || noteScoped,
    );
    if (!mounted) return;
    final targetLabel = switch (result.target) {
      PhotoSizeTarget.photos => 'Fotoğraf kartı',
      PhotoSizeTarget.videos => 'Video kartı',
      PhotoSizeTarget.all => 'Kart',
    };
    _showToolSnack(
      noteScoped
          ? '$targetLabel boyutu bu not için kaydedildi.'
          : '$targetLabel boyutu tüm notlar için kaydedildi.',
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

  Future<void> _saveGlobalVideoSize(int width, int height) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      'note_editor_video_size',
      '${width}x$height',
    );
    if (!saved && mounted) {
      _showError('Video kartı boyutu kaydedilemedi.');
    }
  }

  /// Genel video ölçüsünü döndürür; hiç ayarlanmamışsa genel fotoğraf
  /// ölçüsüne, o da yoksa varsayılana düşer.
  Future<(int, int)> _resolveGlobalVideoSize() async {
    final preferences = await SharedPreferences.getInstance();
    final video = _parseStoredMediaSize(
      preferences.getString('note_editor_video_size'),
    );
    if (video != null) return video;
    final photo = _parseStoredMediaSize(
      preferences.getString('note_editor_photo_size'),
    );
    if (photo != null) return photo;
    return (210, 210);
  }

  /// Nota özel ölçüyü doğrudan nota yazar; tam kayıt akışını (değişiklik
  /// günlüğü, başlık vb.) tetiklemeden yalnızca ilgili alanları günceller.
  Future<void> _persistMediaSizesToNote({
    required bool writePhotos,
    required bool writeVideos,
  }) async {
    final existing = _persistedNote ?? widget.note;
    if (existing == null) return;
    try {
      final updated = await NoteStorage.updateNoteById(existing.id, (note) {
        if (writePhotos) {
          note.photoWidth = _notePhotoWidth;
          note.photoHeight = _notePhotoHeight;
        }
        if (writeVideos) {
          note.videoWidth = _noteVideoWidth;
          note.videoHeight = _noteVideoHeight;
        }
      });
      if (!updated) return;
      if (writePhotos) {
        _persistedNote?.photoWidth = _notePhotoWidth;
        _persistedNote?.photoHeight = _notePhotoHeight;
        _originalPhotoWidth = _notePhotoWidth;
        _originalPhotoHeight = _notePhotoHeight;
      }
      if (writeVideos) {
        _persistedNote?.videoWidth = _noteVideoWidth;
        _persistedNote?.videoHeight = _noteVideoHeight;
        _originalVideoWidth = _noteVideoWidth;
        _originalVideoHeight = _noteVideoHeight;
      }
    } catch (error) {
      if (mounted) _showError('Kart boyutu nota yazılamadı: $error');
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

  /// Not içindeki bölümlerin kimlikleri; özel sıra yoksa bu sırayla dizilir.
  static const List<String> _sectionIds = [
    'text',
    'photos',
    'audios',
    'documents',
    'videos',
    'locations',
    'alarm',
  ];

  /// Kayıtlı sırayı tüm bölümleri kapsayacak şekilde tamamlar.
  List<String> _effectiveSectionOrder() {
    final order = <String>[];
    for (final id in _sectionOrder) {
      if (_sectionIds.contains(id) && !order.contains(id)) order.add(id);
    }
    for (final id in _sectionIds) {
      if (!order.contains(id)) order.add(id);
    }
    return order;
  }

  /// Gövdedeki bölüm çocuklarını kullanıcının seçtiği sıraya dizer.
  ///
  /// Bölümler `ValueKey<String>` taşır; anahtarı olmayan (tarih satırı gibi)
  /// öğeler kendi aralarındaki sırayı koruyarak sona eklenir.
  List<Widget> _orderSections(List<Widget> children) {
    final order = _effectiveSectionOrder();
    final keyed = <Widget>[];
    final plain = <Widget>[];
    for (final child in children) {
      final key = child.key;
      if (key is ValueKey<String> && _sectionIds.contains(key.value)) {
        keyed.add(child);
      } else {
        plain.add(child);
      }
    }
    keyed.sort((a, b) {
      final ka = (a.key! as ValueKey<String>).value;
      final kb = (b.key! as ValueKey<String>).value;
      return order.indexOf(ka).compareTo(order.indexOf(kb));
    });
    return [...keyed, ...plain];
  }

  /// Bölüm ve öğe sıralama sayfasını açar; değişiklikler anında uygulanır.
  Future<void> _openNoteOrderSheet() async {
    final order = _effectiveSectionOrder();
    final sections = <NoteOrderSection>[
      if (_textBlocks.isNotEmpty)
        NoteOrderSection(
          id: 'text',
          label: 'Metin blokları',
          icon: Icons.text_fields_rounded,
          count: _textBlocks.length,
        ),
      if (_imagesFilePaths.isNotEmpty)
        NoteOrderSection(
          id: 'photos',
          label: 'Fotoğraflar',
          icon: Icons.photo_library_outlined,
          count: _imagesFilePaths.length,
        ),
      if (_audios.isNotEmpty)
        NoteOrderSection(
          id: 'audios',
          label: 'Ses kayıtları',
          icon: Icons.mic_none_rounded,
          count: _audios.length,
        ),
      if (_documents.isNotEmpty)
        NoteOrderSection(
          id: 'documents',
          label: 'Belgeler',
          icon: Icons.description_outlined,
          count: _documents.length,
        ),
      if (_videos.isNotEmpty)
        NoteOrderSection(
          id: 'videos',
          label: 'Videolar',
          icon: Icons.videocam_outlined,
          count: _videos.length,
        ),
      if (_locations.isNotEmpty)
        NoteOrderSection(
          id: 'locations',
          label: 'Konumlar',
          icon: Icons.location_on_outlined,
          count: _locations.length,
        ),
      if (_reminderDateTime != null)
        const NoteOrderSection(
          id: 'alarm',
          label: 'Alarm',
          icon: Icons.alarm_rounded,
          count: 1,
        ),
    ]..sort((a, b) => order.indexOf(a.id).compareTo(order.indexOf(b.id)));

    final photos = <NoteOrderItem>[
      for (var i = 0; i < _imagesFilePaths.length; i++)
        NoteOrderItem(
          id: _imagesFilePaths[i],
          label: _imageDisplayNames[_imagesFilePaths[i]] ?? 'Fotoğraf ${i + 1}',
          thumbnailPath: _imagesFilePaths[i],
        ),
    ];
    final documents = <NoteOrderItem>[
      for (final doc in _documents)
        NoteOrderItem(
          id: doc.id,
          label: doc.name,
          icon: Icons.insert_drive_file_outlined,
        ),
    ];
    final videos = <NoteOrderItem>[
      for (final video in _videos)
        NoteOrderItem(
          id: video.id,
          label: video.name,
          thumbnailPath: video.thumbnailFilePath.isEmpty
              ? null
              : video.thumbnailFilePath,
          icon: Icons.movie_outlined,
        ),
    ];
    final audios = <NoteOrderItem>[
      for (final audio in _audios)
        NoteOrderItem(
          id: audio.id,
          label: audio.name,
          icon: Icons.audiotrack_rounded,
        ),
    ];

    await showNoteOrderSheet(
      context,
      sections: sections,
      sectionOrder: order,
      photos: photos,
      documents: documents,
      videos: videos,
      audios: audios,
      onSectionsChanged: (ordered) {
        if (!mounted) return;
        setState(() => _sectionOrder = List<String>.from(ordered));
      },
      onPhotosChanged: (orderedPaths) {
        if (!mounted) return;
        setState(() {
          final remaining = List<String>.from(_imagesFilePaths);
          _imagesFilePaths
            ..clear()
            ..addAll([
              for (final path in orderedPaths)
                if (remaining.remove(path)) path,
            ]);
        });
      },
      onDocumentsChanged: (orderedIds) {
        if (!mounted) return;
        setState(() {
          final byId = {for (final doc in _documents) doc.id: doc};
          final next = [
            for (final id in orderedIds)
              if (byId.containsKey(id)) byId[id]!,
          ];
          _documents
            ..clear()
            ..addAll(next);
        });
      },
      onVideosChanged: (orderedIds) {
        if (!mounted) return;
        setState(() {
          final byId = {for (final video in _videos) video.id: video};
          final next = [
            for (final id in orderedIds)
              if (byId.containsKey(id)) byId[id]!,
          ];
          _videos
            ..clear()
            ..addAll(next);
        });
      },
      onAudiosChanged: (orderedIds) {
        if (!mounted) return;
        setState(() {
          final byId = {for (final audio in _audios) audio.id: audio};
          final next = [
            for (final id in orderedIds)
              if (byId.containsKey(id)) byId[id]!,
          ];
          _audios
            ..clear()
            ..addAll(next);
        });
      },
    );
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
    showNoteAudioOptionsSheet(
      context: context,
      overlayThemeBuilder: _overlayTheme,
      onRecordVoice: _recordVoiceNote,
      onPickExternalAudio: _pickExternalAudioFile,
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
    showNoteImageOptionsSheet(
      context: context,
      overlayThemeBuilder: _overlayTheme,
      hasImages: _imagesFilePaths.isNotEmpty,
      onPickGallery: _pickMultipleImages,
      onPickCamera: _pickCameraImage,
      onClearAll: () => setState(() => _imagesFilePaths.clear()),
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
    showNoteVideoOptionsSheet(
      context: context,
      overlayThemeBuilder: _overlayTheme,
      onRecordCamera: _pickVideoFromCamera,
      onPickGallery: _pickVideoFromGallery,
      onPickFiles: _pickVideoFromFiles,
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
    final choice = await showNoteQuickAddSheet(
      context: context,
      overlayTheme: _overlayTheme(context),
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
  Future<void> _showNoteToolsMenu() {
    return showNoteToolsMenuSheet(
      context: context,
      menuTheme: _overlayTheme(context),
      selectedColor: _selectedColor,
      isTestingAiConnection: _isTestingAiConnection,
      hasPersistedNote: (_persistedNote ?? widget.note) != null,
      showBackButton: _showBackButton,
      hasCoverCandidates:
          _imagesFilePaths.isNotEmpty ||
          _videos.any((video) => video.thumbnailFilePath.isNotEmpty),
      hasBackgroundImage: _backgroundImagePath != null,
      photoWidth: _photoWidth,
      photoHeight: _photoHeight,
      onChoosePageFont: _choosePageFont,
      onChooseTextSectionsHeaderStyle: _chooseTextSectionsHeaderStyle,
      onChoosePageTextColor: _choosePageTextColor,
      onOpenNoteOrderSheet: _openNoteOrderSheet,
      onChooseNoteColor: _chooseNoteColor,
      onShowBottomBarSettings: _showNoteBottomBarSettings,
      onTestAiConnection: _testAiConnection,
      onIndexNoteWithAi: _indexNoteWithAi,
      onShowChangeLog: _showChangeLog,
      onToggleBackButton: _toggleBackButtonPreference,
      onChooseCoverThumbnail: _chooseCoverThumbnail,
      onShowBackgroundMenu: _showBackgroundMenu,
      onChoosePhotoSize: _choosePhotoSize,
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
    final selected = await showNoteCoverThumbnailDialog(
      context: context,
      candidates: candidates,
      currentCoverPath: _coverThumbnailPath,
      fallbackFirstImagePath:
          _imagesFilePaths.isNotEmpty ? _imagesFilePaths.first : null,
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
  Future<void> _showBackgroundMenu() {
    return showNoteBackgroundMenuSheet(
      context: context,
      menuTheme: _overlayTheme(context),
      hasBackgroundImage: _backgroundImagePath != null,
      onChooseImage: _chooseBackgroundImage,
      onRemoveImage: () => setState(() {
        _backgroundImagePath = null;
        _hideAppBackground = true;
      }),
      onOpenAppearance: _showNoteBackgroundAppearance,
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
    final selected = await showNoteBackgroundImagePickerDialog(
      context: context,
      candidates: candidates,
      currentBackgroundPath: _backgroundImagePath,
      onPickFromPhone: _pickBackgroundImageFromPhone,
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
            _imageNotes.remove(selected.id);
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
        final caption = _imageNotes.remove(path);
        if (caption != null) _imageNotes[renamedPath] = caption;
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
    final caption = _imageNotes[path];
    _transferMedia(
      mediaType: 'Fotoğraf',
      mediaName: displayName ?? 'Fotoğraf ${index + 1}',
      mediaItems: {(type: _SelectableMediaType.image, id: path)},
      onAddToTarget: (target) {
        if (!target.imagesFilePaths.contains(path)) {
          target.imagesFilePaths.add(path);
        }
        if (displayName != null) target.imageDisplayNames[path] = displayName;
        if (caption != null) target.imageNotes[path] = caption;
      },
      onRemoveFromCurrentNote: (current) {
        current.imagesFilePaths.remove(path);
        current.imageDisplayNames.remove(path);
        current.imageNotes.remove(path);
      },
      onRemoveFromCurrent: () {
        _imagesFilePaths.remove(path);
        _imageDisplayNames.remove(path);
        _imageNotes.remove(path);
      },
    );
  }

  Future<void> _editImageNote(String path) async {
    final index = _imagesFilePaths.indexOf(path);
    if (index < 0) return;
    final name = _imageDisplayNames[path] ?? 'Fotoğraf ${index + 1}';
    final result = await showPhotoNoteSheet(
      context,
      initial: _imageNotes[path],
      photoName: name,
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.isEmpty) {
        _imageNotes.remove(path);
      } else {
        _imageNotes[path] = result;
      }
    });
  }

  void _removeImage(int index) {
    _imageDisplayNames.remove(_imagesFilePaths[index]);
    _imageNotes.remove(_imagesFilePaths[index]);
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
  Future<void> _openFullScreenImage(int initialIndex) {
    return showNoteFullScreenImageViewer(
      context: context,
      initialIndex: initialIndex,
      imagePaths: _imagesFilePaths,
      noteForPath: (path) => _imageNotes[path],
      displayNameForPath: (path, index) =>
          _imageDisplayNames[path] ?? 'Fotoğraf ${index + 1}',
      hasAiAnalysis: (path) => _hasAiAnalysisFor('image', path),
      onAction: (action, index, path, name) async {
        switch (action) {
          case 'rename':
            await _renameImage(path);
          case 'note':
            await _editImageNote(path);
          case 'appearance':
            await _choosePhotoSize();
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
              text: _aiShareTextForItem('image', path, name),
              subject: name,
              names: {path: name},
            );
          case 'transfer':
            _transferImage(index);
          case 'delete':
            setState(() => _removeImage(index));
        }
      },
    );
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
    showNoteLocationDetailsSheet(
      context: context,
      dialogTheme: _overlayTheme(context),
      location: loc,
      onOpenInMaps: () => _openLocationInMaps(loc),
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
      imageNotes: {
        for (final entry in _imageNotes.entries)
          if (!entry.value.isEmpty && _imagesFilePaths.contains(entry.key))
            entry.key: entry.value,
      },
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
      videoWidth: _noteVideoWidth,
      videoHeight: _noteVideoHeight,
      videoLayout: _videoLayout,
      sectionOrder: List<String>.from(_sectionOrder),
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
    showNoteChangeLogDialog(context, _changeLogs);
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
    final action = await showNoteExitConfirmationDialog(context);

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
                            children: _orderSections([
                              KeyedSubtree(
                                key: const ValueKey('text'),
                                child: KeyedSubtree(
                                  key: _textBlocksSectionKey,
                                  child: _buildTextBlocksEditor(baseTheme),
                                ),
                              ),

                              // ── Fotoğraf Şeridi ──
                              if (_imageCount > 0)
                                KeyedSubtree(
                                  key: const ValueKey('photos'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Gölgenin ve AI ışık halesinin üstten/alttan
                                      // kırpılmaması için şeride nefes payı
                                      // bırakılır; ayarlar değişince canlı güncellenir.
                                      ListenableBuilder(
                                        listenable: Listenable.merge([
                                          PhotoShadowController.instance,
                                          AiAnimationController.instance,
                                          MediaSpacingController.instance,
                                        ]),
                                        builder: (context, _) {
                                          final shadow = PhotoShadowController
                                              .instance
                                              .settings;
                                          // Metin balonunun fotoğrafın altında
                                          // kesilmemesi için ayrılan alan.
                                          const captionSpace = 52.0;
                                          final hasCaption = _imageNotes.values
                                              .any((note) => !note.isEmpty);
                                          // Gölgenin gerçek yayılımına göre, kayma
                                          // yönüne duyarlı nefes payı: kenar düz
                                          // kesilmeden sığar. AI ışık halesi ise
                                          // yalnızca işlem sürerken görünür;
                                          // boşuna boşluk bırakmamak için pay
                                          // sadece o an çalışan öğe varsa verilir.
                                          final anyGlow = _imagesFilePaths.any(
                                            (path) =>
                                                _isItemAiBusy('image', path),
                                          );
                                          final glow = anyGlow
                                              ? AiGlowGeometry.extent(
                                                  AiAnimationController
                                                      .instance
                                                      .settings,
                                                )
                                              : 0.0;
                                          final top = math.max(
                                            PhotoShadowLimits.topAllowance(
                                              shadow,
                                            ),
                                            glow,
                                          );
                                          final bottom = math.max(
                                            PhotoShadowLimits.bottomAllowance(
                                              shadow,
                                              captionSpace: hasCaption
                                                  ? captionSpace
                                                  : 0,
                                            ),
                                            glow,
                                          );
                                          // Şerit tam genişlikte olduğu için
                                          // sayfanın 20 px'lik iç boşluğu zaten
                                          // ekran kenarında nefes payı bırakır.
                                          // Gölge yönüne göre ekstra pay
                                          // eklenmez; ilk kart metinle aynı
                                          // hizada başlar. AI halesi için
                                          // yalnızca işlem sürerken pay verilir.
                                          const baseHorizontal = 20.0;
                                          final leftPadding = math.max(
                                            baseHorizontal,
                                            glow,
                                          );
                                          final rightPadding = math.max(
                                            baseHorizontal,
                                            glow,
                                          );
                                          final spacing = MediaSpacingController
                                              .instance
                                              .spacing;
                                          // Şerit, sayfanın 20 px'lik iç
                                          // boşluğundan bağımsız olarak ekran
                                          // genişliğine yayılır; gölge nefes
                                          // payı sayfa boşluğuyla iki kez
                                          // eklenmez ve ilk fotoğraf sola
                                          // daha az boşlukla başlar.
                                          // Güvenli alan (çentik) varsa şerit
                                          // ekranın kullanılabilir genişliğine
                                          // yayılır.
                                          final safePadding =
                                              MediaQuery.paddingOf(context);
                                          final stripWidth =
                                              MediaQuery.sizeOf(context).width -
                                              safePadding.left -
                                              safePadding.right;
                                          return SizedBox(
                                            key: _photosSectionKey,
                                            height:
                                                _photoHeight +
                                                top +
                                                bottom +
                                                (hasCaption
                                                    ? captionSpace
                                                    : 0.0),
                                            child: OverflowBox(
                                              alignment: Alignment.center,
                                              minWidth: stripWidth,
                                              maxWidth: stripWidth,
                                              child: ListView.separated(
                                                scrollDirection:
                                                    Axis.horizontal,
                                                // Gölge, 20 px'lik sayfa
                                                // boşluğuna taşabilsin diye
                                                // liste kenarında kırpılmaz.
                                                clipBehavior: Clip.none,
                                                padding: EdgeInsets.only(
                                                  top: top,
                                                  bottom: bottom,
                                                  left: leftPadding,
                                                  right: rightPadding,
                                                ),
                                                itemCount:
                                                    _imageCount +
                                                    (_isSelectingMedia ? 0 : 1),
                                                separatorBuilder: (_, _) =>
                                                    SizedBox(width: spacing),
                                                itemBuilder: (context, index) {
                                                  if (!_isSelectingMedia &&
                                                      index == _imageCount) {
                                                    return Align(
                                                      alignment:
                                                          Alignment.topCenter,
                                                      child: SizedBox(
                                                        height: _photoHeight
                                                            .toDouble(),
                                                        child: InkWell(
                                                          onTap:
                                                              _showImagePickerOptions,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                16,
                                                              ),
                                                          child: Container(
                                                            width: _photoWidth
                                                                .toDouble(),
                                                            decoration: BoxDecoration(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                    alpha: 0.05,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    16,
                                                                  ),
                                                              border: Border.all(
                                                                color: Theme.of(context)
                                                                    .colorScheme
                                                                    .outlineVariant,
                                                                width: 1.5,
                                                              ),
                                                            ),
                                                            child: Column(
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .center,
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .add_a_photo_outlined,
                                                                  size:
                                                                      _photoWidth <
                                                                              104 ||
                                                                          _photoHeight <
                                                                              104
                                                                      ? 24
                                                                      : 36,
                                                                  color:
                                                                      hintColor,
                                                                ),
                                                                if (_photoWidth >=
                                                                        104 &&
                                                                    _photoHeight >=
                                                                        104) ...[
                                                                  const SizedBox(
                                                                    height: 8,
                                                                  ),
                                                                  Text(
                                                                    'Fotoğraf Ekle',
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      color:
                                                                          hintColor,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                  final imagePath =
                                                      _imagesFilePaths[index];
                                                  final imageName =
                                                      _imageDisplayNames[imagePath] ??
                                                      'Fotoğraf ${index + 1}';
                                                  final caption =
                                                      _imageNotes[imagePath];
                                                  final isSelected =
                                                      _isMediaSelected(
                                                        _SelectableMediaType
                                                            .image,
                                                        imagePath,
                                                      );
                                                  final photoOverlayScale =
                                                      (_photoHeight / 210)
                                                          .clamp(0.65, 1.5)
                                                          .toDouble();
                                                  return Stack(
                                                    // Gölge, fotoğrafın kendi
                                                    // sınırlarının dışına taşar; kırpma
                                                    // kapatılmazsa gölge görünmez.
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      GestureDetector(
                                                        onLongPress: () =>
                                                            _beginMediaSelection(
                                                              _SelectableMediaType
                                                                  .image,
                                                              imagePath,
                                                            ),
                                                        onTap: _isSelectingMedia
                                                            ? () => _toggleMediaSelection(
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
                                                            corners:
                                                                photoRadius,
                                                            child: SizedBox(
                                                              width: _photoWidth
                                                                  .toDouble(),
                                                              height: _photoHeight
                                                                  .toDouble(),
                                                              child: ClipRRect(
                                                                borderRadius:
                                                                    photoRadius,
                                                                child: Stack(
                                                                  fit: StackFit
                                                                      .expand,
                                                                  children: [
                                                                    NoteFileImage(
                                                                      path:
                                                                          imagePath,
                                                                      fit: BoxFit
                                                                          .cover,
                                                                    ),
                                                                    if (isSelected)
                                                                      ColoredBox(
                                                                        color: Theme.of(
                                                                          context,
                                                                        ).colorScheme.primary.withValues(alpha: 0.24),
                                                                      ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (caption != null &&
                                                          !caption.isEmpty)
                                                        Positioned(
                                                          left: 0,
                                                          right: 0,
                                                          top:
                                                              _photoHeight
                                                                  .toDouble() +
                                                              6,
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 4,
                                                                  vertical: 2,
                                                                ),
                                                            // Kutu yok: metin
                                                            // doğrudan fotoğrafın
                                                            // gölgesinin üzerinde
                                                            // durur; okunabilirlik
                                                            // için ince gölge taşır.
                                                            child: PhotoNoteText(
                                                              note: caption,
                                                              textColor:
                                                                  textColor,
                                                              accentColor:
                                                                  colorScheme
                                                                      .primary,
                                                              fontSize: 12,
                                                              maxLines: 2,
                                                              shadows: [
                                                                Shadow(
                                                                  color: Colors
                                                                      .black
                                                                      .withValues(
                                                                        alpha:
                                                                            textColor.computeLuminance() >
                                                                                0.5
                                                                            ? 0.6
                                                                            : 0.25,
                                                                      ),
                                                                  blurRadius: 5,
                                                                  offset:
                                                                      const Offset(
                                                                        0,
                                                                        1,
                                                                      ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      if (_imageCount > 1)
                                                        Positioned(
                                                          bottom:
                                                              8 +
                                                              (hasCaption
                                                                  ? captionSpace
                                                                  : 0),
                                                          left: 8,
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 4,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                    alpha: 0.65,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    12,
                                                                  ),
                                                            ),
                                                            child: Text(
                                                              '${index + 1}/$_imageCount',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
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
                                                            scale:
                                                                photoOverlayScale,
                                                            alignment: Alignment
                                                                .topLeft,
                                                            child: AiIndexedBadge(
                                                              busy:
                                                                  _isItemAiBusy(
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
                                                              tooltip: 'Fotoğraf işlemleri',
                                                              shape: RoundedRectangleBorder(
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      16,
                                                                    ),
                                                              ),
                                                              clipBehavior: Clip
                                                                  .antiAlias,
                                                              onSelected: (value) async {
                                                                switch (value) {
                                                                  case 'rename':
                                                                    await _renameImage(
                                                                      imagePath,
                                                                    );
                                                                  case 'note':
                                                                    await _editImageNote(
                                                                      imagePath,
                                                                    );
                                                                  case 'appearance':
                                                                    await _choosePhotoSize();
                                                                  case 'ai':
                                                                    _runOrShowItemAnalysis(
                                                                      itemType: 'image',
                                                                      itemId:
                                                                          imagePath,
                                                                      itemName:
                                                                          imageName,
                                                                    );
                                                                  case 'ai_reanalyze':
                                                                    _runOrShowItemAnalysis(
                                                                      itemType: 'image',
                                                                      itemId:
                                                                          imagePath,
                                                                      itemName:
                                                                          imageName,
                                                                      forceReanalysis:
                                                                          true,
                                                                    );
                                                                  case 'share':
                                                                    _shareFiles(
                                                                      [imagePath],
                                                                      text: _aiShareTextForItem(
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
                                                                      () => _removeImage(
                                                                        index,
                                                                      ),
                                                                    );
                                                                }
                                                              },
                                                              itemBuilder: (ctx) => [
                                                                PopupMenuItem(
                                                                  value: 'note',
                                                                  child: ListTile(
                                                                    leading: Icon(
                                                                      !(_imageNotes[imagePath]?.isEmpty ??
                                                                              true)
                                                                          ? Icons.sticky_note_2_rounded
                                                                          : Icons.notes_rounded,
                                                                    ),
                                                                    title: Text(
                                                                      !(_imageNotes[imagePath]?.isEmpty ??
                                                                              true)
                                                                          ? 'Fotoğraf metnini düzenle'
                                                                          : 'Fotoğraf metni ekle',
                                                                    ),
                                                                    contentPadding:
                                                                        EdgeInsets
                                                                            .zero,
                                                                  ),
                                                                ),
                                                                const PopupMenuItem(
                                                                  value: 'appearance',
                                                                  child: ListTile(
                                                                    leading: Icon(
                                                                      Icons
                                                                          .photo_size_select_actual_outlined,
                                                                    ),
                                                                    title: Text(
                                                                      'Fotoğraf görünümü',
                                                                    ),
                                                                    contentPadding:
                                                                        EdgeInsets
                                                                            .zero,
                                                                  ),
                                                                ),
                                                                const PopupMenuItem(
                                                                  value:
                                                                      'rename',
                                                                  child: ListTile(
                                                                    leading: Icon(
                                                                      Icons
                                                                          .edit_outlined,
                                                                    ),
                                                                    title: Text(
                                                                      'Yeniden Adlandır',
                                                                    ),
                                                                    contentPadding:
                                                                        EdgeInsets
                                                                            .zero,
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
                                                                          ? Icons.auto_awesome
                                                                          : Icons.auto_awesome_outlined,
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
                                                                        EdgeInsets
                                                                            .zero,
                                                                  ),
                                                                ),
                                                                if (_hasAiAnalysisFor(
                                                                  'image',
                                                                  imagePath,
                                                                ))
                                                                  PopupMenuItem(
                                                                    value: 'ai_reanalyze',
                                                                    child: ListTile(
                                                                      leading:
                                                                          const Icon(
                                                                            Icons.refresh_rounded,
                                                                          ),
                                                                      title:
                                                                          const Text(
                                                                            'AI ile yeniden incele',
                                                                          ),
                                                                      contentPadding:
                                                                          EdgeInsets
                                                                              .zero,
                                                                    ),
                                                                  ),
                                                                const PopupMenuItem(
                                                                  value:
                                                                      'share',
                                                                  child: ListTile(
                                                                    leading: Icon(
                                                                      Icons
                                                                          .share_outlined,
                                                                    ),
                                                                    title: Text(
                                                                      'Paylaş',
                                                                    ),
                                                                    contentPadding:
                                                                        EdgeInsets
                                                                            .zero,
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
                                                                        EdgeInsets
                                                                            .zero,
                                                                  ),
                                                                ),
                                                                PopupMenuItem(
                                                                  value:
                                                                      'delete',
                                                                  child: ListTile(
                                                                    leading: Icon(
                                                                      Icons
                                                                          .delete_outline_rounded,
                                                                      color: Theme.of(
                                                                        ctx,
                                                                      ).colorScheme.error,
                                                                    ),
                                                                    title: Text(
                                                                      'Sil',
                                                                      style: TextStyle(
                                                                        color: Theme.of(
                                                                          ctx,
                                                                        ).colorScheme.error,
                                                                      ),
                                                                    ),
                                                                    contentPadding:
                                                                        EdgeInsets
                                                                            .zero,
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
                                                                decoration: BoxDecoration(
                                                                  color: Colors
                                                                      .black
                                                                      .withValues(
                                                                        alpha:
                                                                            0.6,
                                                                      ),
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                                alignment:
                                                                    Alignment
                                                                        .center,
                                                                child: Icon(
                                                                  Icons
                                                                      .more_vert_rounded,
                                                                  color: Colors
                                                                      .white,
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
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                  ),
                                ),

                              // ── Ses Kayıtları ──
                              if (_audios.isNotEmpty)
                                KeyedSubtree(
                                  key: const ValueKey('audios'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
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
                                        aiIndexedIds: _currentAiItemAnalyses
                                            .values
                                            .where(
                                              (analysis) =>
                                                  analysis.members.any(
                                                    (member) =>
                                                        member.itemType ==
                                                        'audio',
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
                                                          (member) =>
                                                              member.itemId,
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
                                        onDelete: (idx) => setState(
                                          () => _audios.removeAt(idx),
                                        ),
                                        onRename: _renameAudio,
                                        onTransfer: (idx) {
                                          final item = _audios[idx];
                                          _transferMedia(
                                            mediaType: 'Ses Dosyası',
                                            mediaName: item.name,
                                            mediaItems: {
                                              (
                                                type:
                                                    _SelectableMediaType.audio,
                                                id: item.id,
                                              ),
                                            },
                                            onAddToTarget: (t) =>
                                                t.audios.add(item.copyWith()),
                                            onRemoveFromCurrentNote:
                                                (current) =>
                                                    current.audios.removeWhere(
                                                      (audio) =>
                                                          audio.id == item.id,
                                                    ),
                                            onRemoveFromCurrent: () =>
                                                _audios.removeWhere(
                                                  (audio) =>
                                                      audio.id == item.id,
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
                                  ),
                                ),

                              // ── Belgeler ──
                              if (_documents.isNotEmpty)
                                KeyedSubtree(
                                  key: const ValueKey('documents'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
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
                                        aiIndexedIds: _currentAiItemAnalyses
                                            .values
                                            .where(
                                              (analysis) =>
                                                  analysis.members.any(
                                                    (member) =>
                                                        member.itemType ==
                                                        'document',
                                                  ) ||
                                                  analysis.itemType ==
                                                      'document',
                                            )
                                            .expand(
                                              (analysis) =>
                                                  analysis.itemType ==
                                                      'document'
                                                  ? [analysis.itemId]
                                                  : analysis.members
                                                        .where(
                                                          (member) =>
                                                              member.itemType ==
                                                              'document',
                                                        )
                                                        .map(
                                                          (member) =>
                                                              member.itemId,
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
                                        onDelete: (idx) => setState(
                                          () => _documents.removeAt(idx),
                                        ),
                                        onRename: _renameDocument,
                                        onTransfer: (idx) {
                                          final doc = _documents[idx];
                                          _transferMedia(
                                            mediaType: 'Belge',
                                            mediaName: doc.name,
                                            mediaItems: {
                                              (
                                                type: _SelectableMediaType
                                                    .document,
                                                id: doc.id,
                                              ),
                                            },
                                            onAddToTarget: (t) =>
                                                t.documents.add(doc.copyWith()),
                                            onRemoveFromCurrentNote:
                                                (current) => current.documents
                                                    .removeWhere(
                                                      (document) =>
                                                          document.id == doc.id,
                                                    ),
                                            onRemoveFromCurrent: () =>
                                                _documents.removeWhere(
                                                  (document) =>
                                                      document.id == doc.id,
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
                                  ),
                                ),

                              // ── Videolar ──
                              if (_videos.isNotEmpty)
                                KeyedSubtree(
                                  key: const ValueKey('videos'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      VideoListWidget(
                                        key: _videosSectionKey,
                                        videos: _videos,
                                        accentColor: textColor,
                                        layout: _videoLayout,
                                        onLayoutChanged: _setVideoLayout,
                                        // Şerit kartları video kartı ölçüsünü
                                        // kullanır; ayarlanmadıysa fotoğraf
                                        // ölçüsünü izler.
                                        cardWidth: _videoWidth.toDouble(),
                                        cardHeight: _videoHeight.toDouble(),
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
                                        aiIndexedIds: _currentAiItemAnalyses
                                            .values
                                            .where(
                                              (analysis) =>
                                                  analysis.members.any(
                                                    (member) =>
                                                        member.itemType ==
                                                        'video',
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
                                                          (member) =>
                                                              member.itemId,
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
                                        onDelete: (idx) => setState(
                                          () => _videos.removeAt(idx),
                                        ),
                                        onRename: _renameVideo,
                                        onTransfer: (idx) {
                                          final vid = _videos[idx];
                                          _transferMedia(
                                            mediaType: 'Video',
                                            mediaName: vid.name,
                                            mediaItems: {
                                              (
                                                type:
                                                    _SelectableMediaType.video,
                                                id: vid.id,
                                              ),
                                            },
                                            onAddToTarget: (t) =>
                                                t.videos.add(vid.copyWith()),
                                            onRemoveFromCurrentNote:
                                                (current) =>
                                                    current.videos.removeWhere(
                                                      (video) =>
                                                          video.id == vid.id,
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
                                  ),
                                ),

                              // ── Konum Kartları ──
                              if (_locations.isNotEmpty)
                                KeyedSubtree(
                                  key: const ValueKey('locations'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Column(
                                        key: _locationsSectionKey,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (
                                            var i = 0;
                                            i < _locations.length;
                                            i++
                                          ) ...[
                                            _buildLocationCard(
                                              _locations[i],
                                              i,
                                            ),
                                            const SizedBox(height: 8),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                  ),
                                ),

                              // ── Alarm / Hatırlatıcı Kartı ──
                              if (_reminderDateTime != null)
                                KeyedSubtree(
                                  key: const ValueKey('alarm'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildAlarmCard(),
                                      const SizedBox(height: 16),
                                    ],
                                  ),
                                ),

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
                            ]),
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
    final selectionId = _locationSelectionId(index);
    final isSelected = _isMediaSelected(
      _SelectableMediaType.location,
      selectionId,
    );
    return NoteLocationCard(
      location: loc,
      isSelected: isSelected,
      selectionMode: _isSelectingMedia,
      selectionIndicator: _buildMediaSelectionIndicator(isSelected),
      overlayTheme: _overlayTheme(context),
      onTap: _isSelectingMedia
          ? () => _toggleMediaSelection(
              _SelectableMediaType.location,
              selectionId,
            )
          : () => _openLocationInMaps(loc),
      onLongPress: _isSelectingMedia
          ? null
          : () => _beginMediaSelection(
              _SelectableMediaType.location,
              selectionId,
            ),
      onOpenInMaps: () => _openLocationInMaps(loc),
      onShowDetails: () => _showLocationDetails(loc),
      onShare: () => _shareLocation(loc),
      onEdit: () => _pickLocation(index: index),
      onTransfer: () => _transferLocation(index),
      onDelete: () => setState(() => _locations.removeAt(index)),
    );
  }

  // ── Alarm Kartı Widget ──
  Widget _buildAlarmCard() {
    return NoteAlarmCard(
      reminderDateTime: _reminderDateTime!,
      onEdit: _pickAlarm,
      onRemove: () => setState(() => _reminderDateTime = null),
    );
  }
}
