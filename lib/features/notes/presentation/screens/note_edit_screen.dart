import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import '../../../../services/app_background_service.dart';
import '../../../../services/media_import_service.dart';
import '../../../../services/media_thumbnail_service.dart';

class NoteEditScreen extends StatefulWidget {
  final Note? note;
  final List<Note> navigationNotes;

  const NoteEditScreen({super.key, this.note, this.navigationNotes = const []});

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

void _prependChangeLog(List<ChangeLogEntry> logs, ChangeLogEntry entry) {
  logs.insert(0, entry);
  if (logs.length > 50) {
    logs.removeRange(50, logs.length);
  }
}

enum _SelectableMediaType { image, audio, document, video }

enum _PhotoSizeChoice { compact, medium, custom }

typedef _SelectedMedia = ({_SelectableMediaType type, String id});

Future<String?> _showFontPicker(BuildContext context, String initialFont) {
  final searchController = TextEditingController();
  var temporaryFont = initialFont;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final query = searchController.text.trim().toLowerCase();
        final options = _NoteEditScreenState._fontOptions
            .where((option) => option['label']!.toLowerCase().contains(query))
            .toList();
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              12 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.78,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Yazı tipi seç',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: searchController,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Fontlarda ara',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Örnek metin: Güzel bir gün, yeni bir not.',
                      style: _NoteEditScreenState._styleForFont(
                        temporaryFont,
                        base: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final key = option['key']!;
                        final selected = temporaryFont == key;
                        return ListTile(
                          dense: true,
                          title: Text(
                            option['label']!,
                            style: _NoteEditScreenState._styleForFont(
                              key,
                              base: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_circle,
                                  color: Theme.of(ctx).colorScheme.primary,
                                )
                              : null,
                          onTap: () => setSheetState(() {
                            temporaryFont = key;
                          }),
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Vazgeç'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, temporaryFont),
                        child: const Text('Uygula'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  ).whenComplete(searchController.dispose);
}

class _TextBlockStyleDialog extends StatefulWidget {
  const _TextBlockStyleDialog({required this.block});

  final NoteTextBlock block;

  @override
  State<_TextBlockStyleDialog> createState() => _TextBlockStyleDialogState();
}

class _TextBlockStyleDialogState extends State<_TextBlockStyleDialog> {
  late NoteTextBlock _block;

  @override
  void initState() {
    super.initState();
    _block = widget.block.copyWith();
  }

  String _fontLabel(String family) =>
      _NoteEditScreenState._fontOptions.firstWhere(
        (option) => option['key'] == family,
        orElse: () => {'label': family},
      )['label']!;

  Future<int?> _chooseColor(int color) => showDialog<int>(
    context: context,
    builder: (context) => WordColorPickerDialog(selectedColor: color),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Metin görünümü'),
    content: SizedBox(
      width: 380,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Başlık yazı tipi'),
              subtitle: Text(
                _fontLabel(_block.titleFontFamily),
                style: _NoteEditScreenState._styleForFont(
                  _block.titleFontFamily,
                  base: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final font = await _showFontPicker(
                  context,
                  _block.titleFontFamily,
                );
                if (font != null) setState(() => _block.titleFontFamily = font);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Metin yazı tipi'),
              subtitle: Text(
                _fontLabel(_block.textFontFamily),
                style: _NoteEditScreenState._styleForFont(
                  _block.textFontFamily,
                  base: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final font = await _showFontPicker(
                  context,
                  _block.textFontFamily,
                );
                if (font != null) setState(() => _block.textFontFamily = font);
              },
            ),
            const SizedBox(height: 16),
            _ColorSettingRow(
              label: 'Başlık rengi',
              color: _block.titleColorValue,
              onTap: () async {
                final color = await _chooseColor(_block.titleColorValue);
                if (color != null) {
                  setState(() => _block.titleColorValue = color);
                }
              },
            ),
            _ColorSettingRow(
              label: 'Metin rengi',
              color: _block.textColorValue,
              onTap: () async {
                final color = await _chooseColor(_block.textColorValue);
                if (color != null) {
                  setState(() => _block.textColorValue = color);
                }
              },
            ),
            const SizedBox(height: 8),
            Text('Başlık boyutu: ${_block.titleFontSize.round()} px'),
            Slider(
              min: 14,
              max: 32,
              divisions: 18,
              value: _block.titleFontSize,
              onChanged: (value) =>
                  setState(() => _block.titleFontSize = value),
            ),
            Text('Metin boyutu: ${_block.fontSize.round()} px'),
            Slider(
              min: 12,
              max: 28,
              divisions: 16,
              value: _block.fontSize,
              onChanged: (value) => setState(() => _block.fontSize = value),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: markdown.MarkdownBody(
                data: _block.title.trim().isEmpty
                    ? 'Bölüm başlığı önizlemesi'
                    : _block.title,
                styleSheet: markdown.MarkdownStyleSheet(
                  p: _NoteEditScreenState._styleForFont(
                    _block.titleFontFamily,
                    base: TextStyle(
                      color: Color(_block.titleColorValue),
                      fontSize: _block.titleFontSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  strong: TextStyle(
                    color: Color(_block.titleColorValue),
                    fontSize: _block.titleFontSize,
                    fontWeight: FontWeight.w900,
                  ),
                  em: TextStyle(
                    color: Color(_block.titleColorValue),
                    fontSize: _block.titleFontSize,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('İptal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _block),
        child: const Text('Uygula'),
      ),
    ],
  );
}

class _ColorSettingRow extends StatelessWidget {
  const _ColorSettingRow({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Color(color),
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
      ),
    ),
  );
}

class _CustomPhotoSizeDialog extends StatefulWidget {
  const _CustomPhotoSizeDialog({
    required this.initialWidth,
    required this.initialHeight,
  });

  final int initialWidth;
  final int initialHeight;

  @override
  State<_CustomPhotoSizeDialog> createState() => _CustomPhotoSizeDialogState();
}

class _CustomPhotoSizeDialogState extends State<_CustomPhotoSizeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _widthController;
  late final TextEditingController _heightController;

  @override
  void initState() {
    super.initState();
    _widthController = TextEditingController(text: '${widget.initialWidth}');
    _heightController = TextEditingController(text: '${widget.initialHeight}');
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  String? _validateDimension(String? value) {
    final dimension = int.tryParse(value ?? '');
    if (dimension == null || dimension < 72 || dimension > 512) {
      return '72–512 px girin';
    }
    return null;
  }

  void _apply() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, (
      width: int.parse(_widthController.text),
      height: int.parse(_heightController.text),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Özel fotoğraf ölçüsü'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Genişlik ve yükseklik 72–512 px arasında olmalı. '
            'Bu ayar dosyayı değil, not içindeki görünümü değiştirir.',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _widthController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Genişlik',
                    suffixText: 'px',
                  ),
                  validator: _validateDimension,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Yükseklik',
                    suffixText: 'px',
                  ),
                  validator: _validateDimension,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('İptal'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Uygula')),
    ],
  );
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  late TextEditingController _titleController;
  final ImagePicker _picker = ImagePicker();
  final List<NoteTextBlock> _textBlocks = [];
  final Map<String, TextEditingController> _blockTitleControllers = {};
  final Map<String, TextEditingController> _blockContentControllers = {};
  final Map<String, FocusNode> _blockContentFocusNodes = {};
  final Set<String> _previewBlockIds = {};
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
  LocationItem? _location;
  String? _coverThumbnailPath;
  String? _backgroundImagePath;
  bool _hideAppBackground = false;
  String? _appBackgroundImagePath = AppBackgroundService.cachedHomePath;
  double _appBackgroundOpacity =
      AppBackgroundService.cachedHomeDisplaySettings?.opacity ?? 0.18;
  String _appBackgroundFit =
      AppBackgroundService.cachedHomeDisplaySettings?.fit ?? 'cover';
  String _appBackgroundAlignment =
      AppBackgroundService.cachedHomeDisplaySettings?.alignment ?? 'center';
  double _noteBackgroundOpacity = 0.18;
  String _noteBackgroundFit = 'cover';
  String _noteBackgroundAlignment = 'center';
  bool _hasCustomNoteBackgroundAppearance = false;
  DateTime? _reminderDateTime;
  bool _isSaving = false;
  bool _isLoadingPageFont = false;
  bool _isNavigatingNotes = false;
  bool _isExiting = false;
  bool _showBackButton = false;
  double _bottomToolbarOpacity = 0.94;
  double _bottomToolbarShadow = 0.18;
  int? _bottomToolbarColorValue;
  int _photoWidth = 210;
  int _photoHeight = 210;
  String? _aiVisualSummary;
  String? _aiAudioTranscript;
  List<String> _aiKeywords = [];
  late List<ChangeLogEntry> _changeLogs;

  // ── Değişiklik tespiti için orijinal değerler ──
  late String _originalTitle;
  late String _originalTextBlocksSnapshot;
  late int _originalColor;
  int? _originalPageTextColor;
  int? _originalTextSectionsHeaderColorValue;
  late double _originalTextSectionsHeaderFontSize;
  late String _originalFont;
  late List<String> _originalImagesFilePaths;
  late List<({String id, String name})> _originalAudioRefs;
  late List<({String id, String name})> _originalDocRefs;
  late List<({String id, String name})> _originalVideoRefs;
  LocationItem? _originalLocation;
  String? _originalCoverThumbnailPath;
  String? _originalBackgroundImagePath;
  late bool _originalHideAppBackground;
  late double _originalNoteBackgroundOpacity;
  late String _originalNoteBackgroundFit;
  late String _originalNoteBackgroundAlignment;
  late bool _originalHasCustomNoteBackgroundAppearance;
  late double _originalBottomToolbarOpacity;
  late double _originalBottomToolbarShadow;
  int? _originalBottomToolbarColorValue;
  DateTime? _originalReminder;
  late bool _originalPinned;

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
      builder: (dialogContext) => AlertDialog(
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
    setState(() => _selectedMedia.add((type: type, id: id)));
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

  Widget _buildMediaSelectionIndicator(bool isSelected) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: isSelected
            ? Theme.of(context).colorScheme.primary
            : Colors.black54,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Icon(
        isSelected ? Icons.check_rounded : Icons.add_rounded,
        color: Colors.white,
        size: 20,
      ),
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

  void _syncOriginalMediaSnapshots() {
    _originalImagesFilePaths = List<String>.from(_imagesFilePaths);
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
        _hasCustomNoteBackgroundAppearance !=
            _originalHasCustomNoteBackgroundAppearance) {
      return true;
    }
    if (_bottomToolbarOpacity != _originalBottomToolbarOpacity ||
        _bottomToolbarShadow != _originalBottomToolbarShadow ||
        _bottomToolbarColorValue != _originalBottomToolbarColorValue) {
      return true;
    }
    if (!_locationsEqual(_location, _originalLocation)) return true;
    if (_reminderDateTime != _originalReminder) return true;
    if (_isPinned != _originalPinned) return true;
    return false;
  }

  // Font seçenekleri
  static const List<Map<String, String>> _featuredFontOptions = [
    {'key': 'default', 'label': 'Varsayılan', 'sample': 'Aa'},
    {'key': 'serif', 'label': 'Kitap / Serif', 'sample': 'Aa'},
    {'key': 'monospace', 'label': 'Daktilo / Kod', 'sample': 'Aa'},
    {'key': 'cursive', 'label': 'El yazısı', 'sample': 'Aa'},
    {'key': 'rounded', 'label': 'Modern', 'sample': 'Aa'},
    {'key': 'Inter', 'label': 'Inter', 'sample': 'Aa'},
    {'key': 'Roboto', 'label': 'Roboto', 'sample': 'Aa'},
    {'key': 'Open Sans', 'label': 'Open Sans', 'sample': 'Aa'},
    {'key': 'Lato', 'label': 'Lato', 'sample': 'Aa'},
    {'key': 'Nunito', 'label': 'Nunito', 'sample': 'Aa'},
    {'key': 'Poppins', 'label': 'Poppins', 'sample': 'Aa'},
    {'key': 'Montserrat', 'label': 'Montserrat', 'sample': 'Aa'},
    {'key': 'Source Sans 3', 'label': 'Source Sans 3', 'sample': 'Aa'},
    {'key': 'Merriweather', 'label': 'Merriweather', 'sample': 'Aa'},
    {'key': 'Lora', 'label': 'Lora', 'sample': 'Aa'},
    {'key': 'Playfair Display', 'label': 'Playfair Display', 'sample': 'Aa'},
    {'key': 'Roboto Mono', 'label': 'Roboto Mono', 'sample': 'Aa'},
    {'key': 'Dancing Script', 'label': 'Dancing Script', 'sample': 'Aa'},
    {'key': 'Caveat', 'label': 'Caveat', 'sample': 'Aa'},
    {'key': 'Abel', 'label': 'Abel', 'sample': 'Aa'},
    {'key': 'Alegreya', 'label': 'Alegreya', 'sample': 'Aa'},
    {'key': 'Archivo', 'label': 'Archivo', 'sample': 'Aa'},
    {'key': 'Arimo', 'label': 'Arimo', 'sample': 'Aa'},
    {'key': 'Asap', 'label': 'Asap', 'sample': 'Aa'},
    {'key': 'Assistant', 'label': 'Assistant', 'sample': 'Aa'},
    {'key': 'Barlow', 'label': 'Barlow', 'sample': 'Aa'},
    {'key': 'Bebas Neue', 'label': 'Bebas Neue', 'sample': 'Aa'},
    {'key': 'Bitter', 'label': 'Bitter', 'sample': 'Aa'},
    {'key': 'Cabin', 'label': 'Cabin', 'sample': 'Aa'},
    {'key': 'Comfortaa', 'label': 'Comfortaa', 'sample': 'Aa'},
    {'key': 'Crimson Text', 'label': 'Crimson Text', 'sample': 'Aa'},
    {'key': 'DM Sans', 'label': 'DM Sans', 'sample': 'Aa'},
    {'key': 'DM Serif Display', 'label': 'DM Serif Display', 'sample': 'Aa'},
    {'key': 'Fira Code', 'label': 'Fira Code', 'sample': 'Aa'},
    {'key': 'Fira Sans', 'label': 'Fira Sans', 'sample': 'Aa'},
    {'key': 'IBM Plex Mono', 'label': 'IBM Plex Mono', 'sample': 'Aa'},
    {'key': 'IBM Plex Sans', 'label': 'IBM Plex Sans', 'sample': 'Aa'},
    {'key': 'IBM Plex Serif', 'label': 'IBM Plex Serif', 'sample': 'Aa'},
    {'key': 'Inconsolata', 'label': 'Inconsolata', 'sample': 'Aa'},
    {'key': 'Josefin Sans', 'label': 'Josefin Sans', 'sample': 'Aa'},
    {'key': 'Karla', 'label': 'Karla', 'sample': 'Aa'},
    {'key': 'Libre Baskerville', 'label': 'Libre Baskerville', 'sample': 'Aa'},
    {'key': 'Manrope', 'label': 'Manrope', 'sample': 'Aa'},
    {'key': 'Mulish', 'label': 'Mulish', 'sample': 'Aa'},
    {'key': 'Noto Sans', 'label': 'Noto Sans', 'sample': 'Aa'},
    {'key': 'Noto Serif', 'label': 'Noto Serif', 'sample': 'Aa'},
    {'key': 'Oswald', 'label': 'Oswald', 'sample': 'Aa'},
    {'key': 'Outfit', 'label': 'Outfit', 'sample': 'Aa'},
    {'key': 'Overpass', 'label': 'Overpass', 'sample': 'Aa'},
    {'key': 'PT Sans', 'label': 'PT Sans', 'sample': 'Aa'},
    {'key': 'PT Serif', 'label': 'PT Serif', 'sample': 'Aa'},
    {'key': 'Quicksand', 'label': 'Quicksand', 'sample': 'Aa'},
    {'key': 'Raleway', 'label': 'Raleway', 'sample': 'Aa'},
    {'key': 'Roboto Slab', 'label': 'Roboto Slab', 'sample': 'Aa'},
    {'key': 'Rubik', 'label': 'Rubik', 'sample': 'Aa'},
    {'key': 'Space Grotesk', 'label': 'Space Grotesk', 'sample': 'Aa'},
    {'key': 'Ubuntu', 'label': 'Ubuntu', 'sample': 'Aa'},
    {'key': 'Work Sans', 'label': 'Work Sans', 'sample': 'Aa'},
    {'key': 'Zilla Slab', 'label': 'Zilla Slab', 'sample': 'Aa'},
  ];

  static final List<Map<String, String>> _fontOptions = _buildFontOptions();

  static List<Map<String, String>> _buildFontOptions() {
    final options = List<Map<String, String>>.from(_featuredFontOptions);
    final existingFamilies = options.map((option) => option['key']).toSet();
    final googleFamilies = GoogleFontsLite.fontsMap.keys.toList()..sort();
    for (final family in googleFamilies) {
      if (existingFamilies.add(family)) {
        options.add({'key': family, 'label': family, 'sample': 'Aa'});
      }
    }
    return options;
  }

  static TextStyle _styleForFont(String key, {TextStyle? base}) {
    switch (key) {
      case 'serif':
        return (base ?? const TextStyle()).copyWith(fontFamily: 'Georgia');
      case 'monospace':
        return (base ?? const TextStyle()).copyWith(fontFamily: 'RobotoMono');
      case 'cursive':
        return (base ?? const TextStyle()).copyWith(
          fontFamily: 'DancingScript',
        );
      case 'rounded':
        return GoogleFontsLite.getFont('Nunito', textStyle: base);
      case 'default':
        return base ?? const TextStyle();
      default:
        return GoogleFontsLite.getFont(key, textStyle: base);
    }
  }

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
    final font = await _showFontPicker(context, _selectedFont);
    if (font == null || !mounted) return;
    setState(() => _isLoadingPageFont = true);
    Object? fontLoadError;
    if (!{'default', 'serif', 'monospace', 'cursive'}.contains(font)) {
      try {
        await GoogleFontsLite.pendingFonts([_styleForFont(font)]);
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
          final previewStyle = _styleForFont(
            _selectedFont,
            base: theme.textTheme.titleMedium?.copyWith(
              color: previewColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
            ),
          );
          return AlertDialog(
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
      builder: (context) => _TextBlockStyleDialog(block: block),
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

  Widget _buildTextBlockCard(NoteTextBlock block, int index) {
    final theme = Theme.of(context);
    final titleController = _blockTitleControllers[block.id]!;
    final contentController = _blockContentControllers[block.id]!;
    final isPreview = _previewBlockIds.contains(block.id);
    final bodyStyle = _styleForFont(
      block.textFontFamily,
      base: TextStyle(
        color: Color(block.textColorValue),
        fontSize: block.fontSize,
        height: 1.55,
      ),
    );
    final titleStyle = _styleForFont(
      block.titleFontFamily,
      base: TextStyle(
        color: Color(block.titleColorValue),
        fontSize: block.titleFontSize,
        fontWeight: FontWeight.w700,
      ),
    );

    return Column(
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
                    Tooltip(
                      message: 'Sıralamak için basılı tutup sürükleyin',
                      child: LongPressDraggable<int>(
                        data: index,
                        feedback: Material(
                          color: Colors.transparent,
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        childWhenDragging: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: theme.colorScheme.onSurfaceVariant,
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
                  PopupMenuButton<String>(
                    tooltip: 'Bölüm işlemleri',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (action) {
                      switch (action) {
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
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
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
  }

  Widget _buildTextBlocksEditor() {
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
                style: _styleForFont(
                  _selectedFont,
                  base: theme.textTheme.titleMedium?.copyWith(
                    color: sectionHeaderColor,
                    fontSize: _textSectionsHeaderFontSize,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _addTextBlock,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Bölüm ekle'),
            ),
          ],
        ),
        if (_textBlocks.isEmpty)
          OutlinedButton.icon(
            onPressed: _addTextBlock,
            icon: const Icon(Icons.notes_rounded),
            label: const Text('İlk metin bölümünü ekle'),
          )
        else
          Column(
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
                builder: (context, candidates, rejected) =>
                    _buildTextBlockCard(_textBlocks[index], index),
              );
            }),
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
    _loadBackButtonPreference();
    _loadPhotoSizePreference();
    _loadAppBackground();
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
    _location = widget.note?.location;
    _coverThumbnailPath = widget.note?.coverThumbnailPath;
    _backgroundImagePath = widget.note?.backgroundImagePath;
    _hideAppBackground = widget.note?.hideAppBackground ?? false;
    _noteBackgroundOpacity = widget.note?.backgroundImageOpacity ?? 0.18;
    _noteBackgroundFit = widget.note?.backgroundImageFit ?? 'cover';
    _noteBackgroundAlignment =
        widget.note?.backgroundImageAlignment ?? 'center';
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
      _audios.addAll(widget.note!.audios.map((a) => a.copyWith()));
      _documents.addAll(widget.note!.documents.map((d) => d.copyWith()));
      _videos.addAll(widget.note!.videos.map((v) => v.copyWith()));
      // Mevcut AI verilerini yükle
      _aiVisualSummary = widget.note!.aiVisualSummary;
      _aiAudioTranscript = widget.note!.aiAudioTranscript;
      _aiKeywords = List<String>.from(widget.note!.aiKeywords);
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
    _originalTitle = _titleController.text.trim();
    _originalTextBlocksSnapshot = _textBlocksSnapshot(_currentTextBlocks);
    _originalColor = _selectedColor;
    _originalPageTextColor = _selectedPageTextColor;
    _originalTextSectionsHeaderColorValue = _textSectionsHeaderColorValue;
    _originalTextSectionsHeaderFontSize = _textSectionsHeaderFontSize;
    _originalFont = _selectedFont;
    _syncOriginalMediaSnapshots();
    _originalLocation = _location;
    _originalCoverThumbnailPath = _coverThumbnailPath;
    _originalBackgroundImagePath = _backgroundImagePath;
    _originalHideAppBackground = _hideAppBackground;
    _originalNoteBackgroundOpacity = _noteBackgroundOpacity;
    _originalNoteBackgroundFit = _noteBackgroundFit;
    _originalNoteBackgroundAlignment = _noteBackgroundAlignment;
    _originalHasCustomNoteBackgroundAppearance =
        _hasCustomNoteBackgroundAppearance;
    _originalBottomToolbarOpacity = _bottomToolbarOpacity;
    _originalBottomToolbarShadow = _bottomToolbarShadow;
    _originalBottomToolbarColorValue = _bottomToolbarColorValue;
    _originalReminder = _reminderDateTime;
    _originalPinned = _isPinned;
  }


  Future<void> _loadAppBackground() async {
    final path = await AppBackgroundService.loadHomePath();
    final settings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );
    if (!mounted) return;
    setState(() {
      _appBackgroundImagePath = path;
      _appBackgroundOpacity = settings.opacity;
      _appBackgroundFit = settings.fit;
      _appBackgroundAlignment = settings.alignment;
    });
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
    final preferences = await SharedPreferences.getInstance();
    final storedSize = preferences.getString('note_editor_photo_size');
    if (storedSize == null) return;

    final parts = storedSize.split('x');
    if (parts.length != 2) return;
    final width = int.tryParse(parts[0]);
    final height = int.tryParse(parts[1]);
    if (width == null ||
        height == null ||
        width < 72 ||
        width > 512 ||
        height < 72 ||
        height > 512) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _photoWidth = width;
      _photoHeight = height;
    });
  }

  Future<void> _choosePhotoSize() async {
    final choice = await showDialog<_PhotoSizeChoice>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Fotoğraf boyutu'),
        children: [
          _photoSizeOption(
            dialogContext,
            _PhotoSizeChoice.compact,
            '72 × 72 px',
            selected: _photoWidth == 72 && _photoHeight == 72,
          ),
          _photoSizeOption(
            dialogContext,
            _PhotoSizeChoice.medium,
            '128 × 128 px',
            selected: _photoWidth == 128 && _photoHeight == 128,
          ),
          _photoSizeOption(
            dialogContext,
            _PhotoSizeChoice.custom,
            'Özel ölçüler',
            selected:
                !((_photoWidth == 72 && _photoHeight == 72) ||
                    (_photoWidth == 128 && _photoHeight == 128)),
            subtitle: 'Şu an: $_photoWidth × $_photoHeight px',
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case _PhotoSizeChoice.compact:
        await _savePhotoSize(72, 72);
      case _PhotoSizeChoice.medium:
        await _savePhotoSize(128, 128);
      case _PhotoSizeChoice.custom:
        await _showCustomPhotoSizeDialog();
    }
  }

  Widget _photoSizeOption(
    BuildContext dialogContext,
    _PhotoSizeChoice choice,
    String title, {
    required bool selected,
    String? subtitle,
  }) {
    return SimpleDialogOption(
      onPressed: () => Navigator.pop(dialogContext, choice),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: selected
            ? Icon(
                Icons.check_rounded,
                color: Theme.of(context).colorScheme.primary,
              )
            : null,
      ),
    );
  }

  Future<void> _showCustomPhotoSizeDialog() async {
    final size = await showDialog<({int width, int height})>(
      context: context,
      builder: (_) => _CustomPhotoSizeDialog(
        initialWidth: _photoWidth,
        initialHeight: _photoHeight,
      ),
    );
    if (size != null) {
      await _savePhotoSize(size.width, size.height);
    }
  }

  Future<void> _savePhotoSize(int width, int height) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      'note_editor_photo_size',
      '${width}x$height',
    );
    if (!saved) {
      if (mounted) _showError('Fotoğraf boyutu kaydedilemedi.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _photoWidth = width;
      _photoHeight = height;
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
    if (_speechToText.isListening) unawaited(_speechToText.cancel());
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
                leading: Icon(
                  Icons.mic,
                  color: Theme.of(context).colorScheme.primary,
                ),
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

  Future<void> _showNoteBottomBarSettings() async {
    var opacity = _bottomToolbarOpacity;
    var shadow = _bottomToolbarShadow;
    var colorValue = _bottomToolbarColorValue;
    final result = await showDialog<(double, double, int?)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bu notun alt çubuğu'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final selected = await showDialog<int>(
                      context: context,
                      builder: (_) => WordColorPickerDialog(
                        selectedColor:
                            colorValue ??
                            Theme.of(context).cardColor.toARGB32(),
                        allowDefault: true,
                      ),
                    );
                    if (selected != null) {
                      setDialogState(
                        () => colorValue = selected < 0 ? null : selected,
                      );
                    }
                  },
                  icon: Icon(
                    Icons.circle,
                    color: colorValue == null
                        ? Theme.of(context).cardColor
                        : Color(colorValue!),
                  ),
                  label: const Text('Renk seç'),
                ),
                Text('Opaklık: ${(opacity * 100).round()}%'),
                Slider(
                  value: opacity,
                  min: 0.15,
                  max: 1,
                  divisions: 17,
                  onChanged: (value) => setDialogState(() => opacity = value),
                ),
                Text('Gölge: ${(shadow * 100).round()}%'),
                Slider(
                  value: shadow,
                  min: 0,
                  max: 0.5,
                  divisions: 10,
                  onChanged: (value) => setDialogState(() => shadow = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, (opacity, shadow, colorValue)),
              child: const Text('Uygula'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _bottomToolbarOpacity = result.$1;
      _bottomToolbarShadow = result.$2;
      _bottomToolbarColorValue = result.$3;
    });
  }

  Future<void> _showNoteBackgroundAppearance() async {
    var opacity = _noteBackgroundOpacity;
    var fit = _noteBackgroundFit;
    var alignment = _noteBackgroundAlignment;
    final previewPath =
        _backgroundImagePath ??
        (_hideAppBackground ? null : _appBackgroundImagePath);
    final result = await showDialog<(double, String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bu notun arka plan görünümü'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 130,
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: previewPath == null
                          ? const Center(
                              child: Icon(Icons.wallpaper_outlined, size: 36),
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Opacity(
                                opacity: opacity,
                                child: NoteFileImage(
                                  path: previewPath,
                                  fit: switch (fit) {
                                    'contain' => BoxFit.contain,
                                    'fill' => BoxFit.fill,
                                    _ => BoxFit.cover,
                                  },
                                  alignment: switch (alignment) {
                                    'top' => Alignment.topCenter,
                                    'bottom' => Alignment.bottomCenter,
                                    _ => Alignment.center,
                                  },
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Görsel opaklığı: ${(opacity * 100).round()}%'),
                  Slider(
                    value: opacity,
                    min: 0,
                    max: 1,
                    divisions: 20,
                    label: '${(opacity * 100).round()}%',
                    onChanged: (value) => setDialogState(() => opacity = value),
                  ),
                  const Text('Yerleşim'),
                  DropdownButton<String>(
                    value: fit,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'cover',
                        child: Text('Ekranı kapla, gerekirse kırp'),
                      ),
                      DropdownMenuItem(
                        value: 'contain',
                        child: Text('Tamamını göster, ortala'),
                      ),
                      DropdownMenuItem(
                        value: 'fill',
                        child: Text('Ekrana yay, esnet'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => fit = value);
                    },
                  ),
                  const Text('Dikey konum'),
                  DropdownButton<String>(
                    value: alignment,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'top', child: Text('Üst')),
                      DropdownMenuItem(value: 'center', child: Text('Orta')),
                      DropdownMenuItem(value: 'bottom', child: Text('Alt')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => alignment = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, (opacity, fit, alignment)),
              child: const Text('Uygula'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _noteBackgroundOpacity = result.$1;
      _noteBackgroundFit = result.$2;
      _noteBackgroundAlignment = result.$3;
      _hasCustomNoteBackgroundAppearance = true;
    });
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
      builder: (dialogContext) => AlertDialog(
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
          if (_backgroundImagePath != null ||
              (_appBackgroundImagePath != null && !_hideAppBackground))
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, '__disable_background__'),
              child: const Text('Bu notta arka planı kapat'),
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

    try {
      for (final targetNote in targetNotes) {
        final hasDuplicate = await mediaImportService.hasDuplicateContentInNote(
          targetNote: targetNote,
          incomingPaths: mediaItems.map(_pathForSelectedMedia),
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
    }
  }

  Future<void> _transferSelectedMedia() async {
    final selectedMedia = Set<_SelectedMedia>.from(_selectedMedia);
    if (selectedMedia.isEmpty) return;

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
      },
      onRemoveFromCurrent: () {
        _imagesFilePaths.removeWhere(
          (path) => selectedMedia.contains((
            type: _SelectableMediaType.image,
            id: path,
          )),
        );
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
      },
    );

    if (transferred && mounted) {
      setState(_selectedMedia.clear);
    }
  }

  void _transferImage(int index) {
    final path = _imagesFilePaths[index];
    _transferMedia(
      mediaType: 'Fotoğraf',
      mediaName: 'Fotoğraf ${index + 1}',
      mediaItems: {(type: _SelectableMediaType.image, id: path)},
      onAddToTarget: (target) {
        if (!target.imagesFilePaths.contains(path)) {
          target.imagesFilePaths.add(path);
        }
      },
      onRemoveFromCurrentNote: (current) =>
          current.imagesFilePaths.remove(path),
      onRemoveFromCurrent: () => _imagesFilePaths.remove(path),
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
        useSafeArea: false,
        builder: (dialogContext) {
          var currentIndex = initialIndex;
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final safeInsets = MediaQuery.viewPaddingOf(context);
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
                        top: safeInsets.top + 8,
                        right: safeInsets.right + 8,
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
                        top: safeInsets.top + 12,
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
                          left: safeInsets.left + 10,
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
                          right: safeInsets.right + 10,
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
              );
            },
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
      id: widget.note?.id ?? now.millisecondsSinceEpoch.toString(),
      title: title.isEmpty ? 'Başlıksız Not' : title,
      content: content,
      createdAt: widget.note?.createdAt ?? now,
      // Değişiklik yoksa eski tarihi koru
      updatedAt: changed ? now : (widget.note?.updatedAt ?? now),
      imagesFilePaths: _imagesFilePaths,
      coverThumbnailPath: _coverThumbnailPath,
      backgroundImagePath: _backgroundImagePath,
      hideAppBackground: _hideAppBackground,
      backgroundImageOpacity: _noteBackgroundOpacity,
      backgroundImageFit: _noteBackgroundFit,
      backgroundImageAlignment: _noteBackgroundAlignment,
      hasCustomBackgroundAppearance: _hasCustomNoteBackgroundAppearance,
      bottomBarOpacity: _bottomToolbarOpacity,
      bottomBarShadow: _bottomToolbarShadow,
      bottomBarColorValue: _bottomToolbarColorValue,
      audios: _audios,
      documents: _documents,
      videos: _videos,
      colorValue: _selectedColor,
      fontFamily: _selectedFont,
      pageTextColorValue: _selectedPageTextColor,
      textSectionsHeaderColorValue: _textSectionsHeaderColorValue,
      textSectionsHeaderFontSize: _textSectionsHeaderFontSize,
      isPinned: _isPinned,
      isArchived: widget.note?.isArchived ?? false,
      orderIndex: widget.note?.orderIndex ?? 0,
      location: _location,
      changeLogs: changed ? _buildChangeLogs() : _changeLogs,
      reminderDateTime: _reminderDateTime,
      aiVisualSummary: _aiVisualSummary,
      aiAudioTranscript: _aiAudioTranscript,
      aiKeywords: _aiKeywords,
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
    final logs = _changeLogs;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
    final pageFontFamily = _styleForFont(_selectedFont).fontFamily;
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
    final effectiveBackgroundPath =
        _backgroundImagePath ??
        (_hideAppBackground ? null : _appBackgroundImagePath);
    final useNoteBackgroundAppearance =
        _hasCustomNoteBackgroundAppearance || _backgroundImagePath != null;
    final backgroundOpacity = useNoteBackgroundAppearance
        ? _noteBackgroundOpacity
        : _appBackgroundOpacity;
    final backgroundFit = useNoteBackgroundAppearance
        ? _noteBackgroundFit
        : _appBackgroundFit;
    final backgroundAlignment = useNoteBackgroundAppearance
        ? _noteBackgroundAlignment
        : _appBackgroundAlignment;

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
              Opacity(
                opacity: backgroundOpacity,
                child: NoteFileImage(
                  path: effectiveBackgroundPath,
                  fit: switch (backgroundFit) {
                    'contain' => BoxFit.contain,
                    'fill' => BoxFit.fill,
                    _ => BoxFit.cover,
                  },
                  alignment: switch (backgroundAlignment) {
                    'top' => Alignment.topCenter,
                    'bottom' => Alignment.bottomCenter,
                    _ => Alignment.center,
                  },
                ),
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
                    ? Text('${_selectedMedia.length} öğe seçildi')
                    : TextField(
                        controller: _titleController,
                        maxLines: 1,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        style: _styleForFont(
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
                        IconButton(
                          icon: const Icon(Icons.drive_file_move_outlined),
                          tooltip: 'Seçilenleri başka nota kopyala veya taşı',
                          onPressed: _transferSelectedMedia,
                        ),
                        const SizedBox(width: 8),
                      ]
                    : [
                        // Sık kullanılan eylemler araç çubuğunda kalır.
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
                              case 'backgroundImage':
                                _chooseBackgroundImage();
                                break;
                              case 'backgroundAppearance':
                                _showNoteBackgroundAppearance();
                                break;
                              case 'photoSize':
                                _choosePhotoSize();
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
                                _videos.any(
                                  (video) => video.thumbnailFilePath.isNotEmpty,
                                ))
                              const PopupMenuItem(
                                value: 'cover',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.photo_size_select_actual_outlined,
                                  ),
                                  title: Text('Not kapağını seç'),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            PopupMenuItem(
                              value: 'backgroundImage',
                              child: ListTile(
                                leading: const Icon(Icons.wallpaper_outlined),
                                title: Text(
                                  _backgroundImagePath == null
                                      ? 'Arka plan resmi seç'
                                      : 'Arka plan resmini değiştir',
                                ),
                                subtitle: const Text(
                                  'Ekli medyadan veya telefondan',
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            PopupMenuItem(
                              value: 'backgroundAppearance',
                              child: ListTile(
                                leading: const Icon(Icons.tune_rounded),
                                title: const Text('Arka plan görünümü'),
                                subtitle: const Text(
                                  'Opaklık, yerleşim ve hizalama',
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            PopupMenuItem(
                              value: 'photoSize',
                              child: ListTile(
                                leading: const Icon(
                                  Icons.photo_size_select_actual_outlined,
                                ),
                                title: const Text('Fotoğraf boyutu'),
                                subtitle: Text(
                                  '$_photoWidth × $_photoHeight px',
                                ),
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
                                leading: Icon(
                                  Icons.add_photo_alternate_outlined,
                                ),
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
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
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
                              _buildTextBlocksEditor(),

                              // ── Fotoğraf Şeridi ──
                              if (_imageCount > 0) ...[
                                SizedBox(
                                  height: _photoHeight.toDouble(),
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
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
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: Container(
                                            width: _photoWidth.toDouble(),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(
                                                alpha: 0.05,
                                              ),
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
                                                  Icons.add_a_photo_outlined,
                                                  size:
                                                      _photoWidth < 104 ||
                                                          _photoHeight < 104
                                                      ? 24
                                                      : 36,
                                                  color: hintColor,
                                                ),
                                                if (_photoWidth >= 104 &&
                                                    _photoHeight >= 104) ...[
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
                                      final imagePath = _imagesFilePaths[index];
                                      final isSelected = _isMediaSelected(
                                        _SelectableMediaType.image,
                                        imagePath,
                                      );
                                      return Stack(
                                        children: [
                                          GestureDetector(
                                            onLongPress: () =>
                                                _beginMediaSelection(
                                                  _SelectableMediaType.image,
                                                  imagePath,
                                                ),
                                            onTap: _isSelectingMedia
                                                ? () => _toggleMediaSelection(
                                                    _SelectableMediaType.image,
                                                    imagePath,
                                                  )
                                                : () => _openFullScreenImage(
                                                    index,
                                                  ),
                                            child: SizedBox(
                                              width: _photoWidth.toDouble(),
                                              height: _photoHeight.toDouble(),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    NoteFileImage(
                                                      path: imagePath,
                                                      fit: BoxFit.cover,
                                                    ),
                                                    if (isSelected)
                                                      ColoredBox(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .primary
                                                            .withValues(
                                                              alpha: 0.24,
                                                            ),
                                                      ),
                                                  ],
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
                                                color: Colors.black.withValues(
                                                  alpha: 0.65,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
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
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                            alpha: 0.6,
                                                          ),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: IconButton(
                                                      icon: const Icon(
                                                        Icons
                                                            .drive_file_move_outlined,
                                                        color: Colors.white,
                                                        size: 16,
                                                      ),
                                                      tooltip:
                                                          'Başka Nota Aktar',
                                                      padding:
                                                          const EdgeInsets.all(
                                                            4,
                                                          ),
                                                      constraints:
                                                          const BoxConstraints(),
                                                      onPressed: () =>
                                                          _transferImage(index),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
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
                                                      tooltip:
                                                          'Bu Fotoğrafı Sil',
                                                      padding:
                                                          const EdgeInsets.all(
                                                            4,
                                                          ),
                                                      constraints:
                                                          const BoxConstraints(),
                                                      onPressed: () => setState(
                                                        () =>
                                                            _removeImage(index),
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
                                  onDelete: (idx) =>
                                      setState(() => _audios.removeAt(idx)),
                                  onRename: (idx, newName) => setState(
                                    () => _audios[idx].name = newName,
                                  ),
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
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Belgeler ──
                              if (_documents.isNotEmpty) ...[
                                DocumentListWidget(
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
                                  onDelete: (idx) =>
                                      setState(() => _documents.removeAt(idx)),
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
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ── Videolar ──
                              if (_videos.isNotEmpty) ...[
                                VideoListWidget(
                                  videos: _videos,
                                  accentColor: textColor,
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
                                  onGenerateThumbnail:
                                      _regenerateVideoThumbnail,
                                  onDelete: (idx) =>
                                      setState(() => _videos.removeAt(idx)),
                                  onRename: (idx, newName) => setState(
                                    () => _videos[idx].name = newName,
                                  ),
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

                    // ── Alt Araç Çubuğu: Font + Renk ──
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Color(
                          _bottomToolbarColorValue ??
                              Theme.of(context).cardColor.toARGB32(),
                        ).withValues(alpha: _bottomToolbarOpacity),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          if (_bottomToolbarShadow > 0)
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: _bottomToolbarShadow,
                              ),
                              blurRadius: 6 + _bottomToolbarShadow * 28,
                              offset: const Offset(0, -2),
                            ),
                        ],
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Sayfadaki tüm yazı tiplerini değiştir',
                            onPressed: _isLoadingPageFont
                                ? null
                                : _choosePageFont,
                            icon: _isLoadingPageFont
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    'Aa',
                                    style: _styleForFont(
                                      _selectedFont,
                                      base: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
                                    ),
                                  ),
                          ),
                          IconButton(
                            tooltip: 'Metin bölümleri rengi ve boyutu',
                            onPressed: _chooseTextSectionsHeaderStyle,
                            icon: Icon(
                              Icons.text_fields_rounded,
                              color: _textSectionsHeaderColorValue == null
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                  : Color(_textSectionsHeaderColorValue!),
                            ),
                          ),
                          IconButton(
                            tooltip:
                                'Sayfadaki tüm metinlerin rengini değiştir',
                            onPressed: _choosePageTextColor,
                            icon: Icon(
                              Icons.format_color_text_rounded,
                              color: _selectedPageTextColor == null
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                  : Color(_selectedPageTextColor!),
                            ),
                          ),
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
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.palette_outlined,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: Color(_selectedColor),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_drop_down,
                                    size: 16,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Bu notun alt çubuğunu düzenle',
                            onPressed: _showNoteBottomBarSettings,
                            icon: const Icon(Icons.tune_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
