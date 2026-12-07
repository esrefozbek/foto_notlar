import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/note.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/app_background_service.dart';
import '../../../../services/note_storage.dart';
import '../../../../widgets/note_file_image.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  bool _isLoading = true;
  List<Note> _archivedNotes = [];
  String? _appBackgroundImagePath;
  BackgroundDisplaySettings _backgroundSettings =
      const BackgroundDisplaySettings();

  @override
  void initState() {
    super.initState();
    _loadArchivedNotes();
    _loadBackground();
  }

  Future<void> _loadBackground() async {
    final path = await AppBackgroundService.loadHomePath();
    final settings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );
    if (!mounted) return;
    setState(() {
      _appBackgroundImagePath = path;
      _backgroundSettings = settings;
    });
  }

  Future<void> _loadArchivedNotes() async {
    final notes = await NoteStorage.loadNotes();
    if (!mounted) return;
    setState(() {
      _archivedNotes = notes.where((note) => note.isArchived).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _isLoading = false;
    });
  }

  Future<void> _restore(Note note) async {
    final notes = await NoteStorage.loadNotes();
    Note? storedNote;
    for (final item in notes) {
      if (item.id == note.id) {
        storedNote = item;
        break;
      }
    }
    if (storedNote == null) return;
    storedNote.isArchived = false;
    await NoteStorage.saveNotes(notes);
    if (!mounted) return;
    setState(() => _archivedNotes.removeWhere((item) => item.id == note.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('“${note.title}” notu arşivden çıkarıldı.')),
    );
  }

  Future<void> _deletePermanently(Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Not kalıcı olarak silinsin mi?'),
        content: Text('“${note.title}” notu arşivden ve cihazdan silinecek.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kalıcı sil'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final notes = await NoteStorage.loadNotes();
    notes.removeWhere((item) => item.id == note.id);
    await AlarmService.cancelAlarm(note.id);
    await NoteStorage.saveNotes(notes);
    if (!mounted) return;
    setState(() => _archivedNotes.removeWhere((item) => item.id == note.id));
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: backgroundColor),
        if (_appBackgroundImagePath != null)
          Opacity(
            opacity: _backgroundSettings.opacity,
            child: NoteFileImage(
              path: _appBackgroundImagePath!,
              fit: switch (_backgroundSettings.fit) {
                'contain' => BoxFit.contain,
                'fill' => BoxFit.fill,
                _ => BoxFit.cover,
              },
              alignment: switch (_backgroundSettings.alignment) {
                'top' => Alignment.topCenter,
                'bottom' => Alignment.bottomCenter,
                _ => Alignment.center,
              },
            ),
          ),
        Scaffold(
          backgroundColor: _appBackgroundImagePath == null
              ? backgroundColor
              : Colors.transparent,
          appBar: AppBar(
            backgroundColor: _appBackgroundImagePath == null
                ? null
                : Colors.transparent,
            title: Text('Arşiv (${_archivedNotes.length})'),
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _archivedNotes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.archive_outlined,
                          size: 48,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Arşiv boş',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Arşive kaldırdığınız notlar burada görünür.',
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _archivedNotes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final note = _archivedNotes[index];
                    final preview = note.content.trim().isNotEmpty
                        ? note.content
                        : combineNoteTextBlocks(note.textBlocks);
                    final cardImagePath =
                        note.backgroundImagePath ?? _appBackgroundImagePath;
                    final cardSettings = note.hasCustomBackgroundAppearance
                        ? BackgroundDisplaySettings(
                            opacity: note.backgroundImageOpacity,
                            fit: note.backgroundImageFit,
                            alignment: note.backgroundImageAlignment,
                          )
                        : _backgroundSettings;
                    final cardColor = note.colorValue == 0xFFFFFFFF
                        ? Theme.of(context).colorScheme.surface
                        : Color(note.colorValue);
                    return Card(
                      color: cardColor,
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          if (cardImagePath != null)
                            Positioned.fill(
                              child: Opacity(
                                opacity: cardSettings.opacity,
                                child: NoteFileImage(
                                  path: cardImagePath,
                                  fit: switch (cardSettings.fit) {
                                    'contain' => BoxFit.contain,
                                    'fill' => BoxFit.fill,
                                    _ => BoxFit.cover,
                                  },
                                  alignment: switch (cardSettings.alignment) {
                                    'top' => Alignment.topCenter,
                                    'bottom' => Alignment.bottomCenter,
                                    _ => Alignment.center,
                                  },
                                ),
                              ),
                            ),
                          ListTile(
                            leading: SizedBox(
                              width: 72,
                              height: 72,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: note.coverPath != null
                                    ? NoteFileImage(
                                        path: note.coverPath!,
                                        fit: BoxFit.cover,
                                      )
                                    : ColoredBox(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHighest,
                                        child: Icon(
                                          Icons.archive_outlined,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                              ),
                            ),
                            title: Text(
                              note.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              preview.isNotEmpty
                                  ? preview
                                  : DateFormat(
                                      'd MMM yyyy',
                                      'tr_TR',
                                    ).format(note.updatedAt),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Wrap(
                              spacing: 0,
                              children: [
                                IconButton(
                                  tooltip: 'Arşivden çıkar',
                                  icon: const Icon(Icons.unarchive_outlined),
                                  onPressed: () => _restore(note),
                                ),
                                IconButton(
                                  tooltip: 'Kalıcı sil',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                  onPressed: () => _deletePermanently(note),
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
      ],
    );
  }
}
