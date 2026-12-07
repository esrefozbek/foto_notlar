import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/note.dart';
import '../../../../services/alarm_service.dart';
import '../../../../services/note_storage.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  bool _isLoading = true;
  List<Note> _archivedNotes = [];

  @override
  void initState() {
    super.initState();
    _loadArchivedNotes();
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
    return Scaffold(
      appBar: AppBar(title: Text('Arşiv (${_archivedNotes.length})')),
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
                    const Text('Arşive kaldırdığınız notlar burada görünür.'),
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
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.archive_outlined),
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
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => _deletePermanently(note),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
