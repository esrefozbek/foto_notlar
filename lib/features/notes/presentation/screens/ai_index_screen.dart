import 'package:material_ui/material_ui.dart';

import '../../../../services/ai_service.dart';
import '../../../../services/app_background_service.dart';
import '../../../../services/note_storage.dart';
import '../../../../widgets/ai_activity_indicator.dart';
import '../../../../widgets/app_background_image_layer.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../domain/entities/note.dart';

enum _IndexFilter { all, online, offline }

class AiIndexScreen extends StatefulWidget {
  const AiIndexScreen({super.key});

  @override
  State<AiIndexScreen> createState() => _AiIndexScreenState();
}

class _AiIndexScreenState extends State<AiIndexScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _reindexing = <String>{};

  List<Note> _notes = [];
  bool _isLoading = true;
  String _query = '';
  _IndexFilter _filter = _IndexFilter.all;
  String? _appBackgroundImagePath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadAppBackground();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<void> _loadData() async {
    final notes = await NoteStorage.loadNotes();
    if (mounted) {
      setState(() {
        // Sadece AI tarafından indekslenmiş olanları göster.
        _notes = notes.where((n) => n.hasAiIndex).toList();
        _isLoading = false;
      });
    }
  }

  /// Arama ve model filtresini uygular.
  List<Note> get _filteredNotes {
    final query = _query.trim().toLowerCase();
    return _notes.where((note) {
      final matchesFilter = switch (_filter) {
        _IndexFilter.all => true,
        _IndexFilter.online =>
          (note.aiEngine != null && note.aiEngine != 'offline') ||
              note.aiItemAnalyses.values.any(
                (item) => item.engine != 'offline',
              ),
        _IndexFilter.offline =>
          note.aiEngine == 'offline' ||
              note.aiItemAnalyses.values.any(
                (item) => item.engine == 'offline',
              ),
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return note.title.toLowerCase().contains(query) ||
          note.searchableAiText.contains(query);
    }).toList();
  }

  /// Tek bir notu yeniden indeksler ve kartı günceller.
  Future<void> _reindexNote(Note note) async {
    if (_reindexing.contains(note.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _reindexing.add(note.id));

    try {
      final result = await AiService.indexSingleNote(note);
      if (!mounted) return;
      setState(() {
        _reindexing.remove(note.id);
        if (!note.hasAiIndex) {
          _notes.removeWhere((item) => item.id == note.id);
        }
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.engine == 'offline'
                ? '⚠️ "${note.title}" çevrimdışı indekslendi.'
                : '✅ "${note.title}" • ${result.engineModel ?? result.engine}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _reindexing.remove(note.id));
      messenger.showSnackBar(
        SnackBar(content: Text('❌ İndeksleme hatası: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filteredNotes;

    int totalKeywords = 0;
    for (final note in _notes) {
      totalKeywords += note.aiKeywords.length;
      totalKeywords += note.aiItemAnalyses.values.fold<int>(
        0,
        (sum, item) => sum + item.keywords.length,
      );
    }

    final backgroundColor = theme.scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: backgroundColor),
        if (_appBackgroundImagePath != null)
          AppBackgroundImageLayer(
            path: _appBackgroundImagePath!,
            settings: _backgroundSettings,
          ),
        Scaffold(
          backgroundColor: _appBackgroundImagePath == null
              ? backgroundColor
              : Colors.transparent,
          appBar: AppBar(
            backgroundColor: _appBackgroundImagePath == null
                ? null
                : Colors.transparent,
            title: const Text('AI Bilgi Haritası'),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  setState(() => _isLoading = true);
                  _loadData();
                },
              ),
            ],
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _notes.isEmpty
              ? const Center(
                  child: Text('Henüz indekslenmiş bir not bulunmuyor.'),
                )
              : Column(
                  children: [
                    // İstatistik kartı
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: MatGlassPanel(
                        radius: 16,
                        color: theme.colorScheme.primaryContainer.withValues(
                          alpha: 0.6,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  Text(
                                    '${_notes.length}',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const Text(
                                    'İndekslenmiş Not',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                              Container(
                                width: 1,
                                height: 40,
                                color: theme.colorScheme.onPrimaryContainer
                                    .withValues(alpha: 0.2),
                              ),
                              Column(
                                children: [
                                  Text(
                                    '$totalKeywords',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const Text(
                                    'Toplam Kelime',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Model durumu
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _buildAiStatusBadge(),
                      ),
                    ),

                    // Arama alanı
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Başlık, özet veya etiket ara…',
                          hintStyle: const TextStyle(fontSize: 12),
                          isDense: true,
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                          filled: true,
                          fillColor: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),

                    // Model filtresi
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _filterChip(
                              label: 'Tümü (${_notes.length})',
                              value: _IndexFilter.all,
                            ),
                            _filterChip(
                              label:
                                  'Online (${_notes.where((n) => n.aiEngine != 'offline').length})',
                              value: _IndexFilter.online,
                            ),
                            _filterChip(
                              label:
                                  'Çevrimdışı (${_notes.where((n) => n.aiEngine == 'offline').length})',
                              value: _IndexFilter.offline,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Liste
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'Bu filtreye uyan not bulunamadı.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildNoteCard(filtered[index]),
                                );
                              },
                            ),
                    ),
                  ],
                ),
        ),
        if (_reindexing.isNotEmpty)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 72,
            right: 16,
            child: const IgnorePointer(child: AiActivityIndicator()),
          ),
      ],
    );
  }

  Widget _filterChip({required String label, required _IndexFilter value}) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: _filter == value,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _buildAiStatusBadge() {
    return ValueListenableBuilder<AiStatusSnapshot>(
      valueListenable: AiService.statusNotifier,
      builder: (context, status, _) {
        final color = switch (status.status) {
          AiStatus.ready => Colors.green,
          AiStatus.quota => Colors.orange,
          AiStatus.offline => Colors.redAccent,
          AiStatus.unknown => Colors.blueGrey,
        };
        final provider = AiService.providerLabelFor(status.providerId);
        final label = switch (status.status) {
          AiStatus.ready =>
            status.modelId.isEmpty
                ? '$provider bağlı'
                : '$provider • ${status.modelId}',
          AiStatus.quota => '$provider • kota dolu',
          AiStatus.offline => '$provider • çevrimdışı',
          AiStatus.unknown => 'Model durumu: test edilmedi',
        };

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNoteCard(Note note) {
    final theme = Theme.of(context);
    final isBusy = _reindexing.contains(note.id);
    final hasNoteAnalysis =
        (note.aiVisualSummary?.isNotEmpty ?? false) ||
        (note.aiAudioTranscript?.isNotEmpty ?? false) ||
        note.aiKeywords.isNotEmpty;
    final isOffline =
        note.aiEngine == 'offline' ||
        (note.aiEngine == null &&
            note.aiItemAnalyses.isNotEmpty &&
            note.aiItemAnalyses.values.every(
              (item) => item.engine == 'offline',
            ));

    return MatGlassPanel(
      radius: 16,
      opacity: 0.66,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  note.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isOffline)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'çevrimdışı',
                    style: TextStyle(fontSize: 9, color: Colors.orange),
                  ),
                ),
              IconButton(
                tooltip: 'Bu notu yeniden indeksle',
                visualDensity: VisualDensity.compact,
                icon: isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
                onPressed: isBusy ? null : () => _reindexNote(note),
              ),
              if (hasNoteAnalysis)
                IconButton(
                  tooltip: 'Notun AI sonucunu sil',
                  visualDensity: VisualDensity.compact,
                  onPressed: isBusy ? null : () => _deleteNoteAnalysis(note),
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: theme.colorScheme.error,
                ),
            ],
          ),
          if (note.aiVisualSummary != null &&
              note.aiVisualSummary!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Notun genel yorumu',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              note.aiVisualSummary!,
              style: TextStyle(
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (note.aiKeywords.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: note.aiKeywords.map((kw) {
                return Chip(
                  label: Text(kw, style: const TextStyle(fontSize: 12)),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
          ],
          if (note.aiItemAnalyses.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Eklerin AI incelemeleri',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            ...note.aiItemAnalyses.values.map(
              (analysis) => _buildItemAnalysisCard(note, analysis, theme),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _deleteNoteAnalysis(Note note) async {
    final messenger = ScaffoldMessenger.of(context);
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => MatTransparentAlertDialog(
        title: const Text('Notun AI sonucunu sil?'),
        content: const Text(
          'Notun genel özeti ve anahtar kelimeleri silinecek. Eklerin ayrı AI analizleri korunur.',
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
    try {
      final removed = await NoteStorage.updateNoteById(note.id, (storedNote) {
        storedNote.aiVisualSummary = null;
        storedNote.aiAudioTranscript = null;
        storedNote.aiKeywords.clear();
        storedNote.aiEngine = null;
      });
      if (!mounted) return;
      if (!removed) throw StateError('Not artık bulunamadı.');
      setState(() {
        note.aiVisualSummary = null;
        note.aiAudioTranscript = null;
        note.aiKeywords.clear();
        note.aiEngine = null;
        if (!note.hasAiIndex) _notes.removeWhere((item) => item.id == note.id);
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Notun AI özeti ve etiketleri silindi.')),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Not AI sonucu silinemedi: $error')),
      );
    }
  }

  Future<void> _deleteItemAnalysis(Note note, AiItemAnalysis analysis) async {
    final messenger = ScaffoldMessenger.of(context);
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
    try {
      final removed = await NoteStorage.updateNoteById(
        note.id,
        (storedNote) => storedNote.aiItemAnalyses.remove(key),
      );
      if (!mounted) return;
      if (!removed) throw StateError('Not artık bulunamadı.');
      setState(() {
        note.aiItemAnalyses.remove(key);
        if (!note.hasAiIndex) {
          _notes.removeWhere((item) => item.id == note.id);
        }
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('AI analiz kaydı silindi.')),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('AI analiz kaydı silinemedi: $error')),
      );
    }
  }

  Future<void> _reindexItemAnalysis(Note note, AiItemAnalysis analysis) async {
    final progressKey = 'item:${analysis.itemType}:${analysis.itemId}';
    if (_reindexing.contains(progressKey)) return;
    setState(() => _reindexing.add(progressKey));
    try {
      final updated = await AiService.reanalyzeItemAnalysis(note, analysis);
      if (!mounted) return;
      setState(() {
        note.aiItemAnalyses[aiItemAnalysisKey(
              updated.itemType,
              updated.itemId,
            )] =
            updated;
        _reindexing.remove(progressKey);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _reindexing.remove(progressKey));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('AI yeniden incelemesi başarısız: $error')),
      );
    }
  }

  Widget _buildItemAnalysisCard(
    Note note,
    AiItemAnalysis analysis,
    ThemeData theme,
  ) {
    final reindexKey = 'item:${analysis.itemType}:${analysis.itemId}';
    final icon = switch (analysis.itemType) {
      'image' => Icons.photo_outlined,
      'video' => Icons.videocam_outlined,
      'audio' => Icons.audiotrack_rounded,
      _ => Icons.description_outlined,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color:
            (analysis.members.isNotEmpty
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest)
                .withValues(alpha: analysis.members.isNotEmpty ? 0.55 : 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (analysis.members.isNotEmpty) ...[
            Text(
              'BİRLİKTE AI İNCELENEN EKLER',
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: analysis.members
                  .map(
                    (member) => Chip(
                      avatar: Icon(
                        switch (member.itemType) {
                          'image' => Icons.photo_outlined,
                          'video' => Icons.videocam_outlined,
                          'audio' => Icons.audiotrack_rounded,
                          _ => Icons.description_outlined,
                        },
                        size: 15,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(
                        member.itemName,
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      backgroundColor: theme.colorScheme.surface.withValues(
                        alpha: 0.65,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              Icon(icon, size: 17, color: theme.colorScheme.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  analysis.itemName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                analysis.engine.toUpperCase(),
                style: TextStyle(
                  fontSize: 9,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: 'AI sonucunu sil',
                visualDensity: VisualDensity.compact,
                onPressed: _reindexing.contains(reindexKey)
                    ? null
                    : () => _deleteItemAnalysis(note, analysis),
                icon: const Icon(Icons.delete_outline_rounded),
                color: theme.colorScheme.error,
              ),
              IconButton(
                tooltip: 'AI ile yeniden incele',
                onPressed: _reindexing.contains(reindexKey)
                    ? null
                    : () => _reindexItemAnalysis(note, analysis),
                icon: _reindexing.contains(reindexKey)
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.replay_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            analysis.summary,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (analysis.keywords.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: analysis.keywords
                  .map(
                    (keyword) => Chip(
                      label: Text(
                        keyword,
                        style: const TextStyle(fontSize: 10),
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
