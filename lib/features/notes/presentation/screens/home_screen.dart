import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts_lite.dart';

import '../../domain/entities/note.dart';
import '../../data/datasources/local/note_file_storage.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/app_background_service.dart';
import '../../../../services/note_storage.dart';
import '../../../../services/notes_backup_service.dart';
import '../../../../services/security_service.dart';
import '../../../../services/media_import_service.dart';
import '../../../../services/media_thumbnail_service.dart';
import '../../../../widgets/ai_settings_dialog.dart';
import '../../../../widgets/app_theme_settings_dialog.dart';
import '../../../../widgets/backup_password_dialog.dart';
import '../../../../widgets/note_card.dart';
import '../../../../widgets/note_file_image.dart';
import '../../../../widgets/search_appearance_dialog.dart';
import '../../../../widgets/voice_recorder_dialog.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../../../screens/lock_screen.dart';
import 'note_edit_screen.dart';
import 'archive_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Note> _allNotes = [];
  List<Note> _filteredNotes = [];
  bool _isLoading = true;
  bool _isGridView = true;
  bool _isReorderMode = false;
  bool _useUniformListCardHeight = false;
  double _appBarOpacity = 0.94;
  double _bottomBarOpacity = 0.94;
  double _appBarShadow = 0.18;
  double _bottomBarShadow = 0.18;
  int? _appBarColorValue;
  int? _bottomBarColorValue;
  String _searchQuery = '';
  String _searchFontFamily = 'default';
  int? _searchTextColorValue;
  String? _appBackgroundImagePath;
  String? _lockBackgroundImagePath;
  double _homeBackgroundOpacity = 0.18;
  double _lockBackgroundOpacity = 0.18;
  String _homeBackgroundFit = 'cover';
  String _lockBackgroundFit = 'cover';
  String _homeBackgroundAlignment = 'center';
  String _lockBackgroundAlignment = 'center';
  final TextEditingController _searchController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadNotes();
    _loadSearchAppearance();
    _loadAppBackground();
    _loadCardHeightPreference();
    _loadBarAppearance();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotes() async {
    setState(() => _isLoading = true);
    final notes = await NoteStorage.loadNotes();
    if (!mounted) return;
    _sortNotes(notes);
    setState(() {
      _allNotes = notes;
      _applyFilter();
      _isLoading = false;
    });
  }

  Future<void> _loadSearchAppearance() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _searchFontFamily =
          preferences.getString('home_search_font_family') ?? 'default';
      _searchTextColorValue = preferences.getInt('home_search_text_color');
    });
  }

  Future<void> _loadCardHeightPreference() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _useUniformListCardHeight =
          preferences.getBool('uniform_list_note_card_height') ?? false;
    });
  }

  Future<void> _toggleUniformListCardHeight() async {
    final value = !_useUniformListCardHeight;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('uniform_list_note_card_height', value);
    if (!mounted) return;
    setState(() => _useUniformListCardHeight = value);
  }

  Future<void> _loadBarAppearance() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _appBarOpacity = preferences.getDouble('home_app_bar_opacity') ?? 0.94;
      _bottomBarOpacity =
          preferences.getDouble('home_bottom_bar_opacity') ?? 0.94;
      _appBarShadow = preferences.getDouble('home_app_bar_shadow') ?? 0.18;
      _bottomBarShadow =
          preferences.getDouble('home_bottom_bar_shadow') ?? 0.18;
      _appBarColorValue = preferences.getInt('home_app_bar_color');
      _bottomBarColorValue = preferences.getInt('home_bottom_bar_color');
    });
  }

  Future<void> _showBarAppearanceSettings() async {
    var appBarOpacity = _appBarOpacity;
    var bottomBarOpacity = _bottomBarOpacity;
    var appBarShadow = _appBarShadow;
    var bottomBarShadow = _bottomBarShadow;
    var appBarColorValue = _appBarColorValue;
    var bottomBarColorValue = _bottomBarColorValue;
    final result =
        await showDialog<(double, double, double, double, int?, int?)>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Üst ve alt çubuk görünümü'),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Üst çubuk'),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final selected = await showDialog<int>(
                            context: context,
                            builder: (_) => WordColorPickerDialog(
                              selectedColor:
                                  appBarColorValue ??
                                  Theme.of(context).colorScheme.surface
                                      .toARGB32(),
                              allowDefault: true,
                            ),
                          );
                          if (selected != null) {
                            setDialogState(
                              () => appBarColorValue = selected < 0
                                  ? null
                                  : selected,
                            );
                          }
                        },
                        icon: Icon(
                          Icons.circle,
                          color: appBarColorValue == null
                              ? Theme.of(context).colorScheme.surface
                              : Color(appBarColorValue!),
                        ),
                        label: const Text('Renk seç'),
                      ),
                      Text('Opaklık: ${(appBarOpacity * 100).round()}%'),
                      Slider(
                        value: appBarOpacity,
                        min: 0.15,
                        max: 1,
                        divisions: 17,
                        onChanged: (value) =>
                            setDialogState(() => appBarOpacity = value),
                      ),
                      Text(
                        'Alt kenar gölgesi: ${(appBarShadow * 100).round()}%',
                      ),
                      Slider(
                        value: appBarShadow,
                        min: 0,
                        max: 0.5,
                        divisions: 10,
                        onChanged: (value) =>
                            setDialogState(() => appBarShadow = value),
                      ),
                      const Divider(height: 24),
                      const Text('Alt çubuk'),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final selected = await showDialog<int>(
                            context: context,
                            builder: (_) => WordColorPickerDialog(
                              selectedColor:
                                  bottomBarColorValue ??
                                  Theme.of(context).cardColor.toARGB32(),
                              allowDefault: true,
                            ),
                          );
                          if (selected != null) {
                            setDialogState(
                              () => bottomBarColorValue = selected < 0
                                  ? null
                                  : selected,
                            );
                          }
                        },
                        icon: Icon(
                          Icons.circle,
                          color: bottomBarColorValue == null
                              ? Theme.of(context).cardColor
                              : Color(bottomBarColorValue!),
                        ),
                        label: const Text('Renk seç'),
                      ),
                      Text('Opaklık: ${(bottomBarOpacity * 100).round()}%'),
                      Slider(
                        value: bottomBarOpacity,
                        min: 0.15,
                        max: 1,
                        divisions: 17,
                        onChanged: (value) =>
                            setDialogState(() => bottomBarOpacity = value),
                      ),
                      Text(
                        'Üst kenar gölgesi: ${(bottomBarShadow * 100).round()}%',
                      ),
                      Slider(
                        value: bottomBarShadow,
                        min: 0,
                        max: 0.5,
                        divisions: 10,
                        onChanged: (value) =>
                            setDialogState(() => bottomBarShadow = value),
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
                  onPressed: () => Navigator.pop(dialogContext, (
                    appBarOpacity,
                    bottomBarOpacity,
                    appBarShadow,
                    bottomBarShadow,
                    appBarColorValue,
                    bottomBarColorValue,
                  )),
                  child: const Text('Uygula'),
                ),
              ],
            ),
          ),
        );
    if (result == null || !mounted) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble('home_app_bar_opacity', result.$1);
    await preferences.setDouble('home_bottom_bar_opacity', result.$2);
    await preferences.setDouble('home_app_bar_shadow', result.$3);
    await preferences.setDouble('home_bottom_bar_shadow', result.$4);
    if (result.$5 == null) {
      await preferences.remove('home_app_bar_color');
    } else {
      await preferences.setInt('home_app_bar_color', result.$5!);
    }
    if (result.$6 == null) {
      await preferences.remove('home_bottom_bar_color');
    } else {
      await preferences.setInt('home_bottom_bar_color', result.$6!);
    }
    if (!mounted) return;
    setState(() {
      _appBarOpacity = result.$1;
      _bottomBarOpacity = result.$2;
      _appBarShadow = result.$3;
      _bottomBarShadow = result.$4;
      _appBarColorValue = result.$5;
      _bottomBarColorValue = result.$6;
    });
  }

  Future<void> _loadAppBackground() async {
    final paths = await Future.wait([
      AppBackgroundService.loadHomePath(),
      AppBackgroundService.loadLockPath(),
    ]);
    final homeSettings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );
    final lockSettings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: true,
    );
    if (!mounted) return;
    setState(() {
      _appBackgroundImagePath = paths[0];
      _lockBackgroundImagePath = paths[1];
      _homeBackgroundOpacity = homeSettings.opacity;
      _lockBackgroundOpacity = lockSettings.opacity;
      _homeBackgroundFit = homeSettings.fit;
      _lockBackgroundFit = lockSettings.fit;
      _homeBackgroundAlignment = homeSettings.alignment;
      _lockBackgroundAlignment = lockSettings.alignment;
    });
  }

  Future<void> _showSearchAppearance() async {
    final choice = await showDialog<SearchAppearanceChoice>(
      context: context,
      builder: (_) => SearchAppearanceDialog(
        initialFontFamily: _searchFontFamily,
        initialColorValue: _searchTextColorValue,
      ),
    );
    if (choice == null || !mounted) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('home_search_font_family', choice.fontFamily);
    if (choice.colorValue == null) {
      await preferences.remove('home_search_text_color');
    } else {
      await preferences.setInt('home_search_text_color', choice.colorValue!);
    }
    if (!mounted) return;
    setState(() {
      _searchFontFamily = choice.fontFamily;
      _searchTextColorValue = choice.colorValue;
    });
  }

  Future<void> _showAppBackgroundSettings() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Arka plan görselleri'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildBackgroundSettingRow(
                dialogContext,
                title: 'Ana sayfa',
                path: _appBackgroundImagePath,
                isLockScreen: false,
                opacity: _homeBackgroundOpacity,
                fit: _homeBackgroundFit,
                alignment: _homeBackgroundAlignment,
              ),
              const Divider(height: 24),
              _buildBackgroundSettingRow(
                dialogContext,
                title: 'Kilit / PIN ekranı',
                path: _lockBackgroundImagePath,
                isLockScreen: true,
                opacity: _lockBackgroundOpacity,
                fit: _lockBackgroundFit,
                alignment: _lockBackgroundAlignment,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  Widget _buildBackgroundSettingRow(
    BuildContext dialogContext, {
    required String title,
    required String? path,
    required bool isLockScreen,
    required double opacity,
    required String fit,
    required String alignment,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 110,
          width: double.infinity,
          child: path == null
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(child: Icon(Icons.wallpaper_outlined)),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Opacity(
                    opacity: opacity,
                    child: NoteFileImage(
                      path: path,
                      fit: _backgroundBoxFit(fit),
                      alignment: _backgroundAlignment(alignment),
                    ),
                  ),
                ),
        ),
        Row(
          children: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                unawaited(_showBackgroundDisplaySettings(isLockScreen));
              },
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Görünüm'),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                unawaited(_chooseAppBackgroundSource(isLockScreen));
              },
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Değiştir'),
            ),
            if (path != null)
              TextButton.icon(
                onPressed: () async {
                  if (isLockScreen) {
                    await AppBackgroundService.clearLockPath();
                  } else {
                    await AppBackgroundService.clearHomePath();
                  }
                  if (!mounted) return;
                  setState(() {
                    if (isLockScreen) {
                      _lockBackgroundImagePath = null;
                    } else {
                      _appBackgroundImagePath = null;
                    }
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Kaldır'),
              ),
          ],
        ),
      ],
    );
  }

  BoxFit _backgroundBoxFit(String fit) => switch (fit) {
    'contain' => BoxFit.contain,
    'fill' => BoxFit.fill,
    _ => BoxFit.cover,
  };

  Alignment _backgroundAlignment(String alignment) => switch (alignment) {
    'top' => Alignment.topCenter,
    'bottom' => Alignment.bottomCenter,
    _ => Alignment.center,
  };

  Future<void> _showBackgroundDisplaySettings(bool isLockScreen) async {
    var opacity = isLockScreen
        ? _lockBackgroundOpacity
        : _homeBackgroundOpacity;
    var fit = isLockScreen ? _lockBackgroundFit : _homeBackgroundFit;
    var alignment = isLockScreen
        ? _lockBackgroundAlignment
        : _homeBackgroundAlignment;
    final imagePath = isLockScreen
        ? _lockBackgroundImagePath
        : _appBackgroundImagePath;
    final result = await showDialog<BackgroundDisplaySettings>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            isLockScreen ? 'Kilit ekranı görünümü' : 'Ana sayfa görünümü',
          ),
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
                      child: imagePath == null
                          ? const Center(
                              child: Icon(Icons.wallpaper_outlined, size: 36),
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Opacity(
                                opacity: opacity,
                                child: NoteFileImage(
                                  path: imagePath,
                                  fit: _backgroundBoxFit(fit),
                                  alignment: _backgroundAlignment(alignment),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Görsel opaklığı: ${(opacity * 100).round()}%'),
                  Slider(
                    value: opacity,
                    min: 0,
                    max: 1,
                    divisions: 20,
                    label: '${(opacity * 100).round()}%',
                    onChanged: (value) => setDialogState(() => opacity = value),
                  ),
                  const SizedBox(height: 8),
                  const Text('Görselin ekrana yerleşimi'),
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
                  const SizedBox(height: 8),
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
              onPressed: () => Navigator.pop(
                dialogContext,
                BackgroundDisplaySettings(
                  opacity: opacity,
                  fit: fit,
                  alignment: alignment,
                ),
              ),
              child: const Text('Uygula'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await AppBackgroundService.saveDisplaySettings(
      lockScreen: isLockScreen,
      settings: result,
    );
    setState(() {
      if (isLockScreen) {
        _lockBackgroundOpacity = result.opacity;
        _lockBackgroundFit = result.fit;
        _lockBackgroundAlignment = result.alignment;
      } else {
        _homeBackgroundOpacity = result.opacity;
        _homeBackgroundFit = result.fit;
        _homeBackgroundAlignment = result.alignment;
      }
    });
  }

  Future<void> _chooseAppBackgroundSource(bool isLockScreen) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Telefondaki fotoğraflar'),
              onTap: () => Navigator.pop(sheetContext, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.collections_outlined),
              title: const Text('Notlarımdaki fotoğraflar'),
              onTap: () => Navigator.pop(sheetContext, 'notes'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || source == null) return;
    if (source == 'gallery') {
      await _pickAppBackgroundImage(isLockScreen);
    } else {
      await _chooseBackgroundFromNotes(isLockScreen);
    }
  }

  Future<void> _chooseBackgroundFromNotes(bool isLockScreen) async {
    final notes = await NoteStorage.loadNotes();
    final imagePaths = <String>{};
    for (final note in notes) {
      imagePaths.addAll(note.imagesFilePaths.where((path) => path.isNotEmpty));
      imagePaths.addAll(
        note.videos
            .map((video) => video.thumbnailFilePath)
            .where((path) => path.isNotEmpty),
      );
    }
    if (!mounted) return;
    if (imagePaths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notlarda kullanılabilir fotoğraf bulunamadı.'),
        ),
      );
      return;
    }
    final selectedPath = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Notlarımdaki fotoğraflar'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: imagePaths.length,
            itemBuilder: (context, index) {
              final path = imagePaths.elementAt(index);
              return InkWell(
                onTap: () => Navigator.pop(dialogContext, path),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: NoteFileImage(path: path, fit: BoxFit.cover),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
    if (selectedPath != null) {
      await _saveAppBackground(
        selectedPath,
        isLockScreen,
        copyToAppStorage: true,
      );
    }
  }

  Future<void> _pickAppBackgroundImage(bool isLockScreen) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null) return;
      final extension = picked.name.contains('.')
          ? picked.name.split('.').last
          : 'jpg';
      final storedPath = await NoteFileStorage.saveAttachment(
        'app_settings',
        extension,
        'app_background_${isLockScreen ? 'lock' : 'home'}_${DateTime.now().microsecondsSinceEpoch}',
        await picked.readAsBytes(),
      );
      await _saveAppBackground(storedPath, isLockScreen);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Arka plan resmi seçilemedi: $error')),
      );
    }
  }

  Future<void> _saveAppBackground(
    String path,
    bool isLockScreen, {
    bool copyToAppStorage = false,
  }) async {
    if (copyToAppStorage) {
      final sourceName = path.split('/').last;
      final extension = sourceName.contains('.')
          ? sourceName.split('.').last
          : 'jpg';
      path = await NoteFileStorage.saveAttachment(
        'app_settings',
        extension,
        'app_background_${isLockScreen ? 'lock' : 'home'}_${DateTime.now().microsecondsSinceEpoch}',
        await NoteFileStorage.readBytes(path),
      );
    }
    if (isLockScreen) {
      await AppBackgroundService.saveLockPath(path);
    } else {
      await AppBackgroundService.saveHomePath(path);
    }
    if (!mounted) return;
    setState(() {
      if (isLockScreen) {
        _lockBackgroundImagePath = path;
      } else {
        _appBackgroundImagePath = path;
      }
    });
  }

  Future<void> _openArchive() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const ArchiveScreen()),
    );
    if (mounted) await _loadNotes();
  }

  Future<void> _archiveNote(Note note) async {
    setState(() {
      note.isArchived = true;
      _applyFilter();
    });
    await NoteStorage.saveNotes(_allNotes);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('“${note.title}” arşive kaldırıldı.'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () => _restoreArchivedNote(note),
        ),
      ),
    );
  }

  Future<void> _restoreArchivedNote(Note note) async {
    setState(() {
      note.isArchived = false;
      _applyFilter();
    });
    await NoteStorage.saveNotes(_allNotes);
  }

  /// Sıralama: pinliler üstte → orderIndex → güncellenme tarihi
  void _sortNotes(List<Note> notes) {
    notes.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      if (a.orderIndex != b.orderIndex) {
        return a.orderIndex.compareTo(b.orderIndex);
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
  }

  void _applyFilter() {
    final activeNotes = _allNotes.where((note) => !note.isArchived);
    if (_searchQuery.trim().isEmpty) {
      _filteredNotes = activeNotes.toList();
    } else {
      final q = _searchQuery.toLowerCase();
      _filteredNotes = activeNotes.where((note) {
        return note.title.toLowerCase().contains(q) ||
            note.content.toLowerCase().contains(q) ||
            note.documents.any((d) => d.name.toLowerCase().contains(q)) ||
            note.audios.any((a) => a.name.toLowerCase().contains(q)) ||
            note.videos.any((v) => v.name.toLowerCase().contains(q)) ||
            (note.location?.displayName.toLowerCase().contains(q) ?? false) ||
            note.searchableAiText.contains(q);
      }).toList();
    }
  }

  Future<void> _addNewNote() async {
    _dismissTransientSnackBars();
    final newNote = await Navigator.push<Note>(
      context,
      MaterialPageRoute(builder: (context) => const NoteEditScreen()),
    );
    final freshNotes = await NoteStorage.loadNotes();
    if (newNote != null && !freshNotes.any((n) => n.id == newNote.id)) {
      newNote.orderIndex = 0;
      for (final n in freshNotes) {
        n.orderIndex++;
      }
      freshNotes.insert(0, newNote);
      await NoteStorage.saveNotes(freshNotes);
    }
    if (!mounted) return;
    _sortNotes(freshNotes);
    setState(() {
      _allNotes = freshNotes;
      _applyFilter();
    });
  }

  Future<void> _editNote(Note note) async {
    _dismissTransientSnackBars();
    final updatedNote = await Navigator.push<Note>(
      context,
      MaterialPageRoute(
        builder: (context) => NoteEditScreen(
          note: note,
          navigationNotes: _allNotes.where((item) => !item.isArchived).toList(),
        ),
      ),
    );

    // Her halükarda en güncel notları diskten yükle
    final freshNotes = await NoteStorage.loadNotes();
    if (updatedNote != null && !freshNotes.any((n) => n.id == updatedNote.id)) {
      freshNotes.insert(0, updatedNote);
      await NoteStorage.saveNotes(freshNotes);
    }
    if (!mounted) return;
    _sortNotes(freshNotes);
    setState(() {
      _allNotes = freshNotes;
      _applyFilter();
    });
  }

  void _dismissTransientSnackBars() {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.clearSnackBars();
  }

  Future<void> _togglePin(Note note) async {
    setState(() {
      note.isPinned = !note.isPinned;
      _sortNotes(_allNotes);
      _applyFilter();
    });
    await NoteStorage.saveNotes(_allNotes);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            note.isPinned ? '📌 Not sabitlendi' : 'Sabitleme kaldırıldı',
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _deleteNote(Note note) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Notu Sil'),
        content: Text(
          '"${note.title}" başlıklı notu silmek istediğinize emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AlarmService.cancelAlarm(note.id);
      setState(() {
        _allNotes.removeWhere((n) => n.id == note.id);
        _applyFilter();
      });
      await NoteStorage.saveNotes(_allNotes);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Not silindi.')));
      }
    }
  }

  Future<void> _duplicateNote(Note note) async {
    final notes = await NoteStorage.loadNotes();
    final now = DateTime.now();
    final existingTitles = notes.map((item) => item.title).toSet();
    final baseTitle = '${note.title} (Kopya)';
    var copyTitle = baseTitle;
    var suffix = 2;
    while (existingTitles.contains(copyTitle)) {
      copyTitle = '$baseTitle $suffix';
      suffix++;
    }

    var copyId = now.microsecondsSinceEpoch.toString();
    while (notes.any((item) => item.id == copyId)) {
      copyId = '${now.microsecondsSinceEpoch}-${suffix++}';
    }
    // Note IDs are immutable, so construct the duplicate with the new identity.
    final duplicate = Note.fromMap({
      ...note.toMap(),
      'content': note.content,
      'id': copyId,
      'title': copyTitle,
      'contentFilePath': '',
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
      'isPinned': false,
      'isArchived': false,
      'orderIndex': 0,
      'reminderDateTime': null,
      'changeLogs': [
        ChangeLogEntry(
          timestamp: now,
          description: 'Not kopyasından oluşturuldu',
        ).toMap(),
      ],
    });

    for (final item in notes) {
      item.orderIndex++;
    }
    notes.insert(0, duplicate);
    await NoteStorage.saveNotes(notes);
    if (!mounted) return;
    _sortNotes(notes);
    setState(() {
      _allNotes = notes;
      _applyFilter();
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('“$copyTitle” oluşturuldu.')));
  }

  // ── Dışarıdan Hızlı Alarm Kurma ──────────────────────────────────────────
  Future<void> _quickSetAlarm(Note note) async {
    final picked = await AlarmService.showAlarmPicker(
      context,
      currentReminder: note.reminderDateTime,
    );

    if (picked != null) {
      if (picked.year == 1970) {
        // Kaldır
        await AlarmService.cancelAlarm(note.id);
        setState(() => note.reminderDateTime = null);
        await NoteStorage.saveNotes(_allNotes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Hatırlatıcı alarmı kaldırıldı.')),
          );
        }
      } else {
        // Yeni alarm
        setState(() => note.reminderDateTime = picked);
        await AlarmService.scheduleAlarm(note);
        await NoteStorage.saveNotes(_allNotes);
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

  // ── Sürükle-bırak sıralama ───────────────────────────────────────────────
  void _onReorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _filteredNotes.length) return;
    setState(() {
      final note = _filteredNotes.removeAt(oldIndex);
      final targetIndex = newIndex.clamp(0, _filteredNotes.length);
      _filteredNotes.insert(targetIndex, note);

      final visibleIds = _filteredNotes.map((n) => n.id).toSet();
      final slotIndices = <int>[];
      for (int i = 0; i < _allNotes.length; i++) {
        if (visibleIds.contains(_allNotes[i].id)) {
          slotIndices.add(i);
        }
      }
      for (
        int i = 0;
        i < slotIndices.length && i < _filteredNotes.length;
        i++
      ) {
        _allNotes[slotIndices[i]] = _filteredNotes[i];
      }

      for (int i = 0; i < _allNotes.length; i++) {
        _allNotes[i].orderIndex = i;
      }
    });
    NoteStorage.saveNotes(_allNotes);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HIZLI EYLEMLER
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _quickVoiceNote() async {
    final result = await showDialog<VoiceRecordingResult>(
      context: context,
      builder: (_) => const VoiceRecorderDialog(),
    );
    if (result != null) {
      final now = DateTime.now();
      final audioId = 'audio_${now.microsecondsSinceEpoch}';
      final imported = await mediaImportService.importFile(
        'media/audio',
        'm4a',
        audioId,
        sourcePath: result.filePath,
        bytes: result.bytes,
      );
      final dateStr = DateFormat('d MMMM, HH:mm', 'tr_TR').format(now);
      final newNote = Note(
        id: now.millisecondsSinceEpoch.toString(),
        title: 'Sesli Not - $dateStr',
        content: '',
        createdAt: now,
        updatedAt: now,
        audios: [
          AudioItem(
            id: audioId,
            name: 'Ses Kaydı 1',
            filePath: imported.filePath,
            durationSeconds: result.durationSeconds,
          ),
        ],
        colorValue: 0xFFE1BEE7,
      );
      await _insertQuickNote(newNote);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hızlı sesli not oluşturuldu!')),
        );
      }
    }
  }

  Future<void> _quickPhotoNote() async {
    try {
      final source = await showModalBottomSheet<ImageSource>(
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
                    'Hızlı Fotoğraf Çek / Seç',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt,
                    color: Colors.deepOrangeAccent,
                  ),
                  title: const Text('Kamerayla Yeni Çek'),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library,
                    color: Colors.blueAccent,
                  ),
                  title: const Text('Galeriden Seç'),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      );
      if (source == null) return;
      List<XFile> files;
      if (source == ImageSource.gallery) {
        files = await _picker.pickMultiImage(
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
      } else {
        final file = await _picker.pickImage(
          source: source,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
        files = [?file];
      }
      if (files.isNotEmpty) {
        final now = DateTime.now();
        final imagePaths = <String>[];
        var duplicateCount = 0;
        for (final file in files) {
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
            currentNotePaths: imagePaths,
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          imagePaths.add(imported.filePath);
        }
        _showDuplicateQuickItems(duplicateCount);
        if (imagePaths.isEmpty) return;
        final dateStr = DateFormat('d MMMM, HH:mm', 'tr_TR').format(now);
        final newNote = Note(
          id: now.millisecondsSinceEpoch.toString(),
          title: 'Fotoğraf Notu - $dateStr',
          content: '',
          createdAt: now,
          updatedAt: now,
          imagesFilePaths: imagePaths,
          colorValue: 0xFFFFF9C4,
        );
        await _insertQuickNote(newNote);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${imagePaths.length} fotoğraflı hızlı not oluşturuldu!',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fotoğraf eklenirken hata: $e')));
      }
    }
  }

  Future<void> _quickVideoNote() async {
    try {
      final source = await showModalBottomSheet<String>(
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
                    'Hızlı Video Ekle',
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
                    onTap: () => Navigator.pop(ctx, 'camera'),
                  ),
                ListTile(
                  leading: const Icon(
                    Icons.video_library,
                    color: Colors.blueAccent,
                  ),
                  title: const Text('Galeriden Video Seç'),
                  onTap: () => Navigator.pop(ctx, 'gallery'),
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open, color: Colors.orange),
                  title: const Text('Dosyadan Ekle (MP4, MOV...)'),
                  onTap: () => Navigator.pop(ctx, 'file'),
                ),
              ],
            ),
          ),
        ),
      );

      if (source == null) return;

      final videos = <VideoItem>[];
      var duplicateCount = 0;
      if (source == 'camera') {
        final file = await _picker.pickVideo(source: ImageSource.camera);
        if (file != null) {
          final bytes = kIsWeb ? await file.readAsBytes() : null;
          final video = await _storeQuickVideo(
            name: file.name,
            sourcePath: kIsWeb ? null : file.path,
            bytes: bytes,
            sizeBytes: await file.length(),
            currentNotePaths: videos.map((item) => item.filePath),
          );
          if (video == null) {
            duplicateCount++;
          } else {
            videos.add(video);
          }
        }
      } else {
        final files = await FilePicker.pickFiles(
          type: source == 'gallery' ? FileType.video : FileType.custom,
          allowedExtensions: source == 'file'
              ? ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp']
              : null,
        );
        for (final file in files) {
          final knownSize = await file.length();
          if (kIsWeb && (knownSize ?? 0) > 4 * 1024 * 1024) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Web tarayıcısında video sınırı 4 MB. Büyük videoları Android uygulamasında ekleyin.',
                  ),
                ),
              );
            }
            continue;
          }
          final bytes = kIsWeb || file.path == null
              ? await file.readAsBytes()
              : null;
          final video = await _storeQuickVideo(
            name: file.name,
            sourcePath: file.path,
            bytes: bytes,
            sizeBytes: knownSize ?? bytes?.length ?? 0,
            currentNotePaths: videos.map((item) => item.filePath),
          );
          if (video == null) {
            duplicateCount++;
          } else {
            videos.add(video);
          }
        }
      }
      _showDuplicateQuickItems(duplicateCount);

      if (videos.isNotEmpty) {
        final now = DateTime.now();
        final dateStr = DateFormat('d MMMM, HH:mm', 'tr_TR').format(now);
        final newNote = Note(
          id: now.millisecondsSinceEpoch.toString(),
          title: 'Video Notu - $dateStr',
          content: '',
          createdAt: now,
          updatedAt: now,
          videos: videos,
          colorValue: 0xFFFFCDD2,
        );
        await _insertQuickNote(newNote);
        for (final video in videos) {
          unawaited(
            _generateQuickVideoThumbnail(
              noteId: newNote.id,
              videoId: video.id,
              videoPath: video.filePath,
            ),
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${videos.length} videolu not oluşturuldu!'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Video eklenirken hata: $e')));
      }
    }
  }

  Future<VideoItem?> _storeQuickVideo({
    required String name,
    required String? sourcePath,
    required List<int>? bytes,
    required int sizeBytes,
    Iterable<String> currentNotePaths = const [],
  }) async {
    final videoId =
        'video_${DateTime.now().microsecondsSinceEpoch}_${name.hashCode}';
    final extension = name.contains('.') ? name.split('.').last : 'mp4';
    final imported = await mediaImportService.importFile(
      'media/video',
      extension,
      videoId,
      sourcePath: kIsWeb ? null : sourcePath,
      bytes: bytes,
      currentNotePaths: currentNotePaths,
    );
    if (imported.alreadyInCurrentNote) return null;
    return VideoItem(
      id: videoId,
      name: name,
      filePath: imported.filePath,
      sizeBytes: sizeBytes,
    );
  }

  Future<void> _generateQuickVideoThumbnail({
    required String noteId,
    required String videoId,
    required String videoPath,
  }) async {
    try {
      final thumbnailPath = await MediaThumbnailService.createVideoThumbnail(
        videoPath: videoPath,
        videoId: videoId,
      );
      if (thumbnailPath.isEmpty) return;

      var attached = false;
      final updated = await NoteStorage.updateNoteById(noteId, (note) {
        final videoIndex = note.videos.indexWhere(
          (video) => video.id == videoId,
        );
        if (videoIndex != -1) {
          note.videos[videoIndex].thumbnailFilePath = thumbnailPath;
          attached = true;
        }
      });
      if (!updated || !attached) {
        final notes = await NoteStorage.loadNotes();
        await NoteFileStorage.deleteUnreferenced({
          thumbnailPath,
        }, NoteFileStorage.pathsForNotes(notes));
        return;
      }

      if (!mounted) return;
      final noteIndex = _allNotes.indexWhere((note) => note.id == noteId);
      if (noteIndex == -1) return;
      setState(() {
        final videoIndex = _allNotes[noteIndex].videos.indexWhere(
          (video) => video.id == videoId,
        );
        if (videoIndex != -1) {
          _allNotes[noteIndex].videos[videoIndex].thumbnailFilePath =
              thumbnailPath;
        }
        _applyFilter();
      });
    } catch (error) {
      debugPrint('Quick video thumbnail update failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Video eklendi; önizleme görseli kaydedilemedi.'),
          ),
        );
      }
    }
  }

  Future<void> _quickDocumentNote() async {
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
        ],
      );
      if (files.isNotEmpty) {
        final documents = <DocumentItem>[];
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
            currentNotePaths: documents.map((item) => item.filePath),
          );
          if (imported.alreadyInCurrentNote) {
            duplicateCount++;
            continue;
          }
          documents.add(
            DocumentItem(
              id: documentId,
              name: file.name,
              extension: ext.toLowerCase(),
              sizeBytes: size,
              filePath: imported.filePath,
            ),
          );
        }

        _showDuplicateQuickItems(duplicateCount);
        if (documents.isEmpty) return;
        final now = DateTime.now();
        final newNote = Note(
          id: now.millisecondsSinceEpoch.toString(),
          title: documents.length == 1
              ? documents.single.name
              : '${documents.length} Belgeli Not',
          content: '',
          createdAt: now,
          updatedAt: now,
          documents: documents,
          colorValue: 0xFFE0F2F1,
        );
        await _insertQuickNote(newNote);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${documents.length} belgeli not oluşturuldu!'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Belge eklenirken hata: $e')));
      }
    }
  }

  Future<void> _insertQuickNote(Note note) async {
    _allNotes.insert(0, note);
    _sortNotes(_allNotes);
    setState(() => _applyFilter());
    await NoteStorage.saveNotes(_allNotes);
  }

  // ── Güvenlik ──────────────────────────────────────────────────────────────
  Future<void> _showSecuritySettings() async {
    final isPinSet = await SecurityService.isPinSet();
    final hasBiometrics = await SecurityService.isBiometricsAvailable();
    bool biometricsEnabled = await SecurityService.isBiometricsEnabled();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0),
            child: Wrap(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.shield_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 28,
                  ),
                  title: Text(
                    'Güvenlik & Kilit Ayarları',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                const Divider(),
                if (isPinSet) ...[
                  ListTile(
                    leading: const Icon(
                      Icons.lock_reset,
                      color: Colors.blueAccent,
                    ),
                    title: const Text('PIN Kodunu Değiştir'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LockScreen(
                            mode: LockScreenMode.changePin,
                            canCancel: true,
                          ),
                        ),
                      );
                    },
                  ),
                  if (hasBiometrics)
                    SwitchListTile(
                      secondary: Icon(
                        Icons.fingerprint,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: const Text('Parmak İzi ile Giriş'),
                      value: biometricsEnabled,
                      onChanged: (val) async {
                        await SecurityService.setBiometricsEnabled(val);
                        setModalState(() => biometricsEnabled = val);
                      },
                    ),
                  ListTile(
                    leading: const Icon(
                      Icons.lock_outline,
                      color: Colors.orangeAccent,
                    ),
                    title: const Text('Uygulamayı Hemen Kilitle'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _lockApp();
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.no_encryption_outlined,
                      color: Colors.redAccent,
                    ),
                    title: const Text(
                      'PIN Kilidini Kaldır',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('PIN Kilidini Kaldır'),
                          content: const Text(
                            'PIN kilidini kaldırmak istediğinize emin misiniz?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Vazgeç'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                              ),
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text(
                                'Kaldır',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) await SecurityService.removePin();
                    },
                  ),
                ] else ...[
                  ListTile(
                    leading: Icon(
                      Icons.lock_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: const Text('PIN Kilidi Oluştur'),
                    subtitle: const Text(
                      'Notlarınızı korumak için 4 haneli şifre belirleyin',
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LockScreen(
                            mode: LockScreenMode.setup,
                            canCancel: true,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // YEDEKLEME / GERİ YÜKLEME
  // ──────────────────────────────────────────────────────────────────────────

  Future<void> _exportBackup() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const BackupPasswordDialog(confirmPassword: true),
    );
    if (password == null || !mounted) return;

    try {
      final exported = await _withBackupProgress<bool>('Şifreli yedek hazırlanıyor...', () async {
        final notes = await NoteStorage.loadNotes();
        if (kIsWeb) {
          final bytes = await NotesBackupService.createBackupBytes(
            notes,
            password,
          );
          final savedFile = await FilePicker.saveFile(
            fileName:
                'foto-notlar-${DateTime.now().millisecondsSinceEpoch}.fnbackup',
            bytes: bytes,
            mimeType: 'application/octet-stream',
            dialogTitle: 'Şifreli yedeği kaydet',
          );
          return savedFile != null;
        }

        final path = await NotesBackupService.createBackupFile(notes, password);
        try {
          final shareResult = await SharePlus.instance.share(
            ShareParams(
              files: [XFile(path, mimeType: 'application/octet-stream')],
              subject: 'Foto Notlar şifreli yedeği',
              text: 'Yedeği açmak için oluştururken belirlediğiniz parola gerekir.',
            ),
          );
          return shareResult.status != ShareResultStatus.dismissed;
        } finally {
          await NotesBackupService.deleteTemporaryBackup(path);
        }
      });
      if (!mounted) return;
      if (!exported) {
        _showBackupMessage(
          kIsWeb
              ? 'Yedek kaydetme iptal edildi.'
              : 'Yedek paylaşımı iptal edildi.',
        );
        return;
      }
      _showBackupMessage(
        kIsWeb
            ? 'Şifreli yedek kaydedildi.'
            : 'Yedek paylaşım menüsünde açıldı; bir yere kaydetmeyi unutmayın.',
      );
    } catch (error) {
      _showBackupError(error);
    }
  }

  Future<void> _importBackup() async {
    final pickedFile = await FilePicker.pickFile(
      dialogTitle: 'Şifreli yedek dosyasını seç',
      type: FileType.custom,
      allowedExtensions: ['fnbackup'],
    );
    if (pickedFile == null || !mounted) return;

    final password = await showDialog<String>(
      context: context,
      builder: (_) => const BackupPasswordDialog(confirmPassword: false),
    );
    if (password == null || !mounted) return;

    final currentNotes = await NoteStorage.loadNotes();
    if (!mounted) return;
    final mode = await _chooseBackupImportMode();
    if (mode == null || !mounted) return;
    if (mode == BackupImportMode.replace && currentNotes.isNotEmpty) {
      final confirmed = await _confirmBackupReplace(currentNotes.length);
      if (!confirmed || !mounted) return;
    }

    try {
      final result = await _withBackupProgress<BackupRestoreResult>(
        'Yedek doğrulanıyor ve geri yükleniyor...',
        () async {
          Future<void> saveNotes(List<Note> notes) async {
            final saved = await NoteStorage.saveNotes(notes);
            if (!saved) throw StateError('Notlar kaydedilemedi.');
          }

          if (!kIsWeb && pickedFile.path != null) {
            return NotesBackupService.restoreBackupFile(
              path: pickedFile.path!,
              password: password,
              existingNotes: currentNotes,
              mode: mode,
              saveNotes: saveNotes,
            );
          }
          if (!kIsWeb && pickedFile.path == null) {
            return NotesBackupService.restoreBackupStream(
              chunks: pickedFile.readAsByteStream(),
              password: password,
              existingNotes: currentNotes,
              mode: mode,
              saveNotes: saveNotes,
            );
          }
          return NotesBackupService.restoreBackupBytes(
            bytes: await pickedFile.readAsBytes(),
            password: password,
            existingNotes: currentNotes,
            mode: mode,
            saveNotes: saveNotes,
          );
        },
      );

      await _loadNotes();
      if (!mounted) return;
      if (mode == BackupImportMode.replace) {
        for (final note in currentNotes) {
          await AlarmService.cancelAlarm(note.id);
        }
      }
      for (final note in result.addedNotes) {
        if (note.reminderDateTime != null) {
          await AlarmService.scheduleAlarm(note);
        }
      }
      final message = mode == BackupImportMode.replace
          ? '${result.addedNotes.length} not geri yüklendi.'
          : '${result.addedNotes.length} yeni not eklendi, '
                '${result.skippedNotes} mevcut not korundu.';
      _showBackupMessage(message);
    } catch (error) {
      _showBackupError(error);
    }
  }

  Future<void> _exportSqliteDatabase() async {
    if (kIsWeb) {
      _showBackupMessage(
        'Web sürümünde SQLite kullanılmıyor. Tarayıcıdaki notlar için '
        '“Şifreli yedek oluştur” seçeneğini kullanın.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('SQLite veritabanını dışa aktar?'),
        content: const Text(
          'Bu dosya parola ile korunmaz. Not metinleri ve medya dosyaları '
          'SQLite dışında saklandığı için tek başına tam yedek değildir. '
          'Tam yedek için “Şifreli yedek oluştur” seçeneğini kullanın.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Dışa aktar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final shared = await _withBackupProgress<bool>(
        'SQLite veritabanı hazırlanıyor...',
        () async {
          final temporaryDirectory = await getTemporaryDirectory();
          final databaseFile = File(
            '${temporaryDirectory.path}${Platform.pathSeparator}'
            'foto-notlar-${DateTime.now().microsecondsSinceEpoch}.sqlite',
          );
          try {
            await NoteStorage.exportSqliteDatabaseTo(databaseFile.path);
            final shareResult = await SharePlus.instance.share(
              ShareParams(
                files: [
                  XFile(databaseFile.path, mimeType: 'application/vnd.sqlite3'),
                ],
                subject: 'Foto Notlar SQLite veritabanı',
                text:
                    'Not metinleri ve medya dosyaları SQLite dışında saklanır; '
                    'veritabanı dosyası şifrelenmemiştir.',
              ),
            );
            return shareResult.status != ShareResultStatus.dismissed;
          } finally {
            if (await databaseFile.exists()) await databaseFile.delete();
          }
        },
      );
      if (!mounted) return;
      _showBackupMessage(
        shared
            ? 'Veritabanı paylaşım menüsünde açıldı; kaydetmeyi unutmayın.'
            : 'Veritabanı paylaşımı iptal edildi.',
      );
    } catch (error) {
      debugPrint('SQLite export failed: $error');
      if (mounted) {
        _showBackupMessage('SQLite veritabanı dışa aktarılamadı: $error');
      }
    }
  }

  Future<BackupImportMode?> _chooseBackupImportMode() {
    return showDialog<BackupImportMode>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Yedek nasıl yüklensin?'),
        content: const Text(
          'Birleştirme, aynı kimliğe sahip mevcut notları korur. '
          'Değiştirme, telefondaki notları yedekteki notlarla değiştirir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, BackupImportMode.merge),
            child: const Text('Birleştir'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, BackupImportMode.replace),
            child: const Text('Mevcut notları değiştir'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmBackupReplace(int noteCount) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Mevcut notlar değiştirilsin mi?'),
            content: Text(
              'Telefondaki $noteCount not ve bu notlara bağlı dosyalar '
              'yedekteki içerikle değiştirilecek. Bu işlem geri alınamaz.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('İptal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Değiştir'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<T> _withBackupProgress<T>(
    String message,
    Future<T> Function() task,
  ) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
    try {
      return await task();
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  void _showBackupMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showDuplicateQuickItems(int count) {
    if (mounted && count > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count dosya bu nota zaten eklendiği için tekrar eklenmedi.',
          ),
        ),
      );
    }
  }

  void _showBackupError(Object error) {
    debugPrint('Backup operation failed: $error');
    final message = switch (error) {
      BackupWrongPasswordException() =>
        'Parola yanlış veya yedek doğrulanamadı.',
      InvalidBackupException(:final message) => message,
      ArgumentError(:final message) => message?.toString() ?? 'Geçersiz bilgi.',
      _ => 'Yedek işlemi başarısız oldu: $error',
    };
    if (mounted) _showBackupMessage(message);
  }

  void _lockApp() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => LockScreen(
          mode: LockScreenMode.unlock,
          onSuccess: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()),
            );
          },
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final searchTextColor = _searchTextColorValue == null
        ? Theme.of(context).colorScheme.onSurface
        : Color(_searchTextColorValue!);
    final searchTextStyle = _searchFontFamily == 'default'
        ? TextStyle(color: searchTextColor)
        : GoogleFontsLite.getFont(_searchFontFamily, color: searchTextColor);
    final hasAppBackground = _appBackgroundImagePath != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
        if (hasAppBackground)
          Opacity(
            opacity: _homeBackgroundOpacity,
            child: NoteFileImage(
              path: _appBackgroundImagePath!,
              fit: _backgroundBoxFit(_homeBackgroundFit),
              alignment: _backgroundAlignment(_homeBackgroundAlignment),
            ),
          ),
        Scaffold(
          extendBody: true,
          extendBodyBehindAppBar: true,
          backgroundColor: hasAppBackground
              ? Colors.transparent
              : Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Color(
              _appBarColorValue ??
                  Theme.of(context).colorScheme.surface.toARGB32(),
            ).withValues(alpha: _appBarOpacity),
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: _appBarShadow == 0 ? 0 : 8,
            shadowColor: Colors.black.withValues(alpha: _appBarShadow),
            surfaceTintColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
            ),
            title: const Text(
              'Notlarım',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            actions: [
              // Yapay Zeka Arama & İndeks Ayarları
              IconButton(
                icon: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.amber,
                ),
                tooltip: 'Yapay Zeka (AI) Arama & İndeks',
                onPressed: () async {
                  final updated = await showDialog<bool>(
                    context: context,
                    builder: (context) => const AiSettingsDialog(),
                  );
                  if (updated == true) {
                    _loadNotes();
                  }
                },
              ),
              // Sırala modu
              IconButton(
                icon: Icon(
                  _isReorderMode
                      ? Icons.check_circle_rounded
                      : Icons.swap_vert_rounded,
                  color: _isReorderMode ? Colors.green : null,
                ),
                tooltip: _isReorderMode
                    ? 'Sıralamayı Bitir'
                    : 'Sürükleyerek Sırala',
                onPressed: () =>
                    setState(() => _isReorderMode = !_isReorderMode),
              ),
              // Grid/List toggle
              IconButton(
                icon: Icon(
                  _isGridView
                      ? Icons.view_list_rounded
                      : Icons.grid_view_rounded,
                ),
                tooltip: _isGridView ? 'Liste Görünümü' : 'Izgara Görünümü',
                onPressed: () => setState(() {
                  _isGridView = !_isGridView;
                  _isReorderMode = false;
                }),
              ),
              IconButton(
                icon: Badge(
                  isLabelVisible: _allNotes.any((note) => note.isArchived),
                  label: Text(
                    '${_allNotes.where((note) => note.isArchived).length}',
                  ),
                  child: const Icon(Icons.archive_outlined),
                ),
                tooltip: 'Arşiv',
                onPressed: _openArchive,
              ),
              PopupMenuButton<String>(
                tooltip: 'Güvenlik ve yedekleme',
                icon: const Icon(Icons.shield_outlined),
                onSelected: (action) {
                  switch (action) {
                    case 'theme':
                      showDialog<void>(
                        context: context,
                        builder: (context) => const AppThemeSettingsDialog(),
                      );
                      break;
                    case 'searchAppearance':
                      _showSearchAppearance();
                      break;
                    case 'appBackground':
                      _showAppBackgroundSettings();
                      break;
                    case 'uniformCardHeight':
                      _toggleUniformListCardHeight();
                      break;
                    case 'barAppearance':
                      _showBarAppearanceSettings();
                      break;
                    case 'security':
                      _showSecuritySettings();
                      break;
                    case 'export':
                      _exportBackup();
                      break;
                    case 'import':
                      _importBackup();
                      break;
                    case 'sqlite-export':
                      _exportSqliteDatabase();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'theme',
                    child: ListTile(
                      leading: Icon(Icons.palette_outlined),
                      title: Text('Tema ve renkler'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'searchAppearance',
                    child: ListTile(
                      leading: Icon(Icons.manage_search_rounded),
                      title: Text('Arama görünümü'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'appBackground',
                    child: ListTile(
                      leading: Icon(Icons.wallpaper_outlined),
                      title: Text('Ana sayfa ve kilit ekranı arka planı'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'barAppearance',
                    child: ListTile(
                      leading: Icon(Icons.tune_rounded),
                      title: Text('Üst ve alt çubuk görünümü'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'security',
                    child: ListTile(
                      leading: Icon(Icons.lock_outline_rounded),
                      title: Text('Güvenlik ayarları'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'export',
                    child: ListTile(
                      leading: Icon(Icons.lock_person_outlined),
                      title: Text('Şifreli yedek oluştur'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'import',
                    child: ListTile(
                      leading: Icon(Icons.settings_backup_restore_rounded),
                      title: Text('Yedekten geri yükle'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'sqlite-export',
                    child: ListTile(
                      leading: Icon(Icons.storage_rounded),
                      title: Text('SQLite veritabanını dışa aktar'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  CheckedPopupMenuItem<String>(
                    value: 'uniformCardHeight',
                    checked: _useUniformListCardHeight,
                    child: Text('Liste kartları eşit yükseklikte'),
                  ),
                ],
              ),
            ],
          ),
          body: Stack(
            children: [
              Positioned.fill(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _filteredNotes.isEmpty
                    ? _buildEmptyState()
                    : _isReorderMode
                    ? _buildReorderList()
                    : (_isGridView ? _buildGridView() : _buildListView()),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + kToolbarHeight,
                left: 0,
                right: 0,
                child: _buildSearchBar(searchTextColor, searchTextStyle),
              ),
            ],
          ),

          // Alt Hızlı Eylem Paneli
          bottomNavigationBar: Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: Color(
                _bottomBarColorValue ?? Theme.of(context).cardColor.toARGB32(),
              ).withValues(alpha: _bottomBarOpacity),
              boxShadow: [
                if (_bottomBarShadow > 0)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: _bottomBarShadow),
                    blurRadius: 6 + _bottomBarShadow * 28,
                    offset: const Offset(0, -3),
                  ),
              ],
              borderRadius: BorderRadius.circular(20),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildQuickButton(
                    icon: Icons.mic_rounded,
                    label: 'Ses',
                    color: Colors.purple.shade700,
                    onTap: _quickVoiceNote,
                  ),
                  _buildQuickButton(
                    icon: Icons.camera_alt_rounded,
                    label: 'Foto',
                    color: Colors.orange.shade800,
                    onTap: _quickPhotoNote,
                  ),
                  _buildQuickButton(
                    icon: Icons.videocam_rounded,
                    label: 'Video',
                    color: Colors.red.shade700,
                    onTap: _quickVideoNote,
                  ),
                  _buildQuickButton(
                    icon: Icons.attach_file_rounded,
                    label: 'Belge',
                    color: Colors.blue.shade700,
                    onTap: _quickDocumentNote,
                  ),
                  // Yeni Not butonu
                  InkWell(
                    onTap: _addNewNote,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, color: Colors.white, size: 18),
                          SizedBox(width: 4),
                          Text(
                            'Yeni Not',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final isSearching = _searchQuery.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSearching ? Icons.search_off_rounded : Icons.note_add_outlined,
              size: 80,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              isSearching ? 'Eşleşen not bulunamadı' : 'Henüz not eklemediniz',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSearching ? 'Farklı bir arama terimi deneyebilirsiniz.' : 'Aşağıdaki panelden anında ses, foto veya belge ekleyerek başlayın!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Sürükle-bırak ─────────────────────────────────────────────────────────
  Widget _buildReorderList() {
    return ReorderableListView.builder(
      primary: false,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + kToolbarHeight + 72,
        16,
        128,
      ),
      itemCount: _filteredNotes.length,
      buildDefaultDragHandles: false,
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final scale =
                1.0 + (0.02 * Curves.easeInOut.transform(animation.value));
            return Transform.scale(
              scale: scale,
              child: Material(
                type: MaterialType.transparency,
                child: child,
              ),
            );
          },
          child: child,
        );
      },
      onReorderItem: (oldIndex, newIndex) => _onReorder(oldIndex, newIndex),
      itemBuilder: (context, index) {
        final note = _filteredNotes[index];
        return Padding(
          key: ValueKey(note.id),
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            color: Color(note.colorValue),
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: ReorderableDragStartListener(
                index: index,
                child: SizedBox(
                  width: 40,
                  height: 48,
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              title: Row(
                children: [
                  if (note.isPinned) ...[
                    Icon(
                      Icons.push_pin_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                note.content,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: note.isPinned ? 'Sabitlemeyi kaldır' : 'Notu sabitle',
                onPressed: () => _togglePin(note),
                icon: Icon(
                  note.isPinned
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  color: note.isPinned
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Grid ──────────────────────────────────────────────────────────────────
  Widget _buildGridView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 4
            : constraints.maxWidth > 600
            ? 3
            : 2;
        return GridView.builder(
          primary: false,
          padding: EdgeInsets.fromLTRB(
            12,
            MediaQuery.paddingOf(context).top + kToolbarHeight + 72,
            12,
            128,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.76,
          ),
          itemCount: _filteredNotes.length,
          itemBuilder: (context, index) =>
              _buildNoteCard(_filteredNotes[index]),
        );
      },
    );
  }

  // ── List ──────────────────────────────────────────────────────────────────
  Widget _buildListView() {
    return ListView.builder(
      primary: false,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + kToolbarHeight + 72,
        16,
        128,
      ),
      itemCount: _filteredNotes.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 12.0),
        child: _buildNoteCard(_filteredNotes[index], isCompact: true),
      ),
    );
  }

  // ── Not Kartı ─────────────────────────────────────────────────────────────
  Widget _buildNoteCard(Note note, {bool isCompact = false}) {
    return NoteCard(
      note: note,
      isCompact: isCompact,
      equalCompactHeight: isCompact && _useUniformListCardHeight,
      onTap: () => _editNote(note),
      onArchive: () => _archiveNote(note),
      onLongPress: () => _showNoteOptions(note),
    );
  }

  Widget _buildSearchBar(Color searchTextColor, TextStyle searchTextStyle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant
                .withValues(alpha: 0.45),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.055),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          style: searchTextStyle,
          decoration: InputDecoration(
            hintText: 'Metin, foto veya seste ara (AI destekli)...',
            hintStyle: searchTextStyle.copyWith(
              color: searchTextColor.withValues(alpha: 0.68),
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: searchTextColor.withValues(alpha: 0.82),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.clear, color: searchTextColor),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _applyFilter();
                      });
                    },
                  )
                : null,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          onChanged: (value) => setState(() {
            _searchQuery = value;
            _applyFilter();
          }),
        ),
      ),
    );
  }

  // ── Uzun basınca seçenekler ───────────────────────────────────────────────
  void _showNoteOptions(Note note) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Wrap(
            children: [
              ListTile(
                leading: Icon(
                  Icons.edit_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Düzenle'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editNote(note);
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_all_outlined),
                title: const Text('Notu kopyala'),
                subtitle: const Text('Başlığa “(Kopya)” eklenir'),
                onTap: () {
                  Navigator.pop(ctx);
                  _duplicateNote(note);
                },
              ),
              ListTile(
                leading: Icon(
                  note.hasReminder
                      ? Icons.alarm_on_rounded
                      : Icons.alarm_add_rounded,
                  color: Colors.amber.shade800,
                ),
                title: Text(
                  note.hasReminder
                      ? 'Alarm: ${DateFormat('d MMM HH:mm', 'tr_TR').format(note.reminderDateTime!)} (Değiştir / Kaldır)'
                      : 'Alarm / Hatırlatıcı Kur',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _quickSetAlarm(note);
                },
              ),
              ListTile(
                leading: Icon(
                  note.isPinned
                      ? Icons.push_pin_outlined
                      : Icons.push_pin_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  note.isPinned ? 'Sabitlik Kaldır' : 'En Üste Sabitle',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _togglePin(note);
                },
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Arşive kaldır'),
                onTap: () {
                  Navigator.pop(ctx);
                  _archiveNote(note);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
                title: const Text(
                  'Sil',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteNote(note);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
