import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/note.dart';
import '../../../../core/providers.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/app_background_service.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';

class ArchiveScreen extends ConsumerStatefulWidget {
  const ArchiveScreen({super.key});

  @override
  ConsumerState<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends ConsumerState<ArchiveScreen> {
  String? _appBackgroundImagePath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();

  @override
  void initState() {
    super.initState();
    _loadAppBackground();
    // HomeScreen hâlâ notları doğrudan NoteStorage'a yazdığı için provider
    // önbelleği bayatlayabilir. Arşiv her açıldığında güncel listeyi yükle.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(notesProvider);
    });
  }

  Future<void> _loadAppBackground() async {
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

  /// Arşivlenmiş notları en güncel önce olacak şekilde süzer.
  List<Note> _archivedNotesFrom(List<Note> notes) =>
      notes.where((note) => note.isArchived).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Future<void> _restore(Note note) async {
    final updated = await ref
        .read(notesProvider.notifier)
        .updateNote(note.id, (stored) => stored.isArchived = false);
    if (!updated || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('“${note.title}” notu arşivden çıkarıldı.')),
    );
  }

  Future<void> _deletePermanently(Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MatTransparentAlertDialog(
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
    await AlarmService.cancelAlarm(note.id);
    await ref.read(notesProvider.notifier).delete(note.id);
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(notesProvider);
    final archivedNotes = notesAsync.maybeWhen(
      data: _archivedNotesFrom,
      orElse: () => const <Note>[],
    );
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
            title: Text('Arşiv (${archivedNotes.length})'),
          ),
          body: notesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 48,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Arşiv yüklenemedi',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            data: (_) => archivedNotes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.archive_outlined,
                            size: 48,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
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
                    itemCount: archivedNotes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final note = archivedNotes[index];
                      final preview = note.content.trim().isNotEmpty
                          ? note.content
                          : combineNoteTextBlocks(note.textBlocks);
                      final cardImagePath = note.backgroundImagePath;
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
                                  opacity: note.backgroundImageOpacity,
                                  child: NoteFileImage(
                                    path: cardImagePath,
                                    fit: switch (note.backgroundImageFit) {
                                      'contain' => BoxFit.contain,
                                      'fill' => BoxFit.fill,
                                      _ => BoxFit.cover,
                                    },
                                    alignment:
                                        switch (note.backgroundImageAlignment) {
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
        ),
      ],
    );
  }
}
