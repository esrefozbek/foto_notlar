import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';

/// Not içindeki bir bölümün sıralama sayfasındaki temsili.
class NoteOrderSection {
  const NoteOrderSection({
    required this.id,
    required this.label,
    required this.icon,
    required this.count,
  });

  final String id;
  final String label;
  final IconData icon;
  final int count;
}

/// Sıralanabilir tek öğe (fotoğraf, belge, video, ses).
class NoteOrderItem {
  const NoteOrderItem({
    required this.id,
    required this.label,
    this.thumbnailPath,
    this.icon = Icons.insert_drive_file_outlined,
  });

  /// Fotoğrafta dosya yolu, diğer öğelerde öğe kimliği.
  final String id;
  final String label;

  /// Varsa resim (fotoğraf ya da video kapağı) küçük resim olarak gösterilir.
  final String? thumbnailPath;
  final IconData icon;
}

/// Not içi sıralama sayfasını açar.
///
/// Bölümler, fotoğraflar, belgeler, videolar ve sesler ayrı sekmelerde
/// sürükle-bırak ile sıralanır. Sekmelere uzun basıp sürüklemek de medya
/// bölümlerinin nottaki sırasını değiştirir. Her değişiklik anında geri
/// bildirilir; kullanıcı "Kaydet"e basmayı beklemeden notun sırası güncellenir.
Future<void> showNoteOrderSheet(
  BuildContext context, {
  required List<NoteOrderSection> sections,
  required List<String> sectionOrder,
  required List<NoteOrderItem> photos,
  required List<NoteOrderItem> documents,
  required List<NoteOrderItem> videos,
  required List<NoteOrderItem> audios,
  required ValueChanged<List<String>> onSectionsChanged,
  required ValueChanged<List<String>> onPhotosChanged,
  required ValueChanged<List<String>> onDocumentsChanged,
  required ValueChanged<List<String>> onVideosChanged,
  required ValueChanged<List<String>> onAudiosChanged,
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 600;
  final sheet = NoteOrderSheet(
    sections: sections,
    sectionOrder: sectionOrder,
    photos: photos,
    documents: documents,
    videos: videos,
    audios: audios,
    showHandle: !wide,
    onSectionsChanged: onSectionsChanged,
    onPhotosChanged: onPhotosChanged,
    onDocumentsChanged: onDocumentsChanged,
    onVideosChanged: onVideosChanged,
    onAudiosChanged: onAudiosChanged,
  );

  if (!wide) {
    return showMatTransparentSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.74,
        child: sheet,
      ),
    );
  }

  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
        child: SizedBox(
          height: 560,
          child: MatGlassPanel(radius: 28, child: sheet),
        ),
      ),
    ),
  );
}

/// Sıralama sayfasının içeriği.
class NoteOrderSheet extends StatefulWidget {
  const NoteOrderSheet({
    super.key,
    required this.sections,
    required this.sectionOrder,
    required this.photos,
    required this.documents,
    required this.videos,
    required this.audios,
    required this.onSectionsChanged,
    required this.onPhotosChanged,
    required this.onDocumentsChanged,
    required this.onVideosChanged,
    required this.onAudiosChanged,
    this.showHandle = true,
  });

  /// Notta bulunan bölümler (içeriği olanlar), etkin sıraya göre.
  final List<NoteOrderSection> sections;

  /// Tüm bölüm kimliklerinin etkin sırası (boş bölümler dahil).
  final List<String> sectionOrder;

  final List<NoteOrderItem> photos;
  final List<NoteOrderItem> documents;
  final List<NoteOrderItem> videos;
  final List<NoteOrderItem> audios;
  final ValueChanged<List<String>> onSectionsChanged;
  final ValueChanged<List<String>> onPhotosChanged;
  final ValueChanged<List<String>> onDocumentsChanged;
  final ValueChanged<List<String>> onVideosChanged;
  final ValueChanged<List<String>> onAudiosChanged;
  final bool showHandle;

  @override
  State<NoteOrderSheet> createState() => _NoteOrderSheetState();
}

class _NoteOrderSheetState extends State<NoteOrderSheet> {
  static const Set<String> _mediaIds = {
    'photos',
    'audios',
    'documents',
    'videos',
  };

  static const Map<String, ({String label, IconData icon})> _mediaMeta = {
    'photos': (label: 'Fotoğraflar', icon: Icons.photo_library_outlined),
    'documents': (label: 'Belgeler', icon: Icons.description_outlined),
    'videos': (label: 'Videolar', icon: Icons.videocam_outlined),
    'audios': (label: 'Sesler', icon: Icons.mic_none_rounded),
  };

  late List<NoteOrderSection> _sections;
  late List<String> _fullOrder;
  late List<String> _mediaOrder;
  late List<NoteOrderItem> _photos;
  late List<NoteOrderItem> _documents;
  late List<NoteOrderItem> _videos;
  late List<NoteOrderItem> _audios;
  String _selectedTab = 'overview';

  @override
  void initState() {
    super.initState();
    _sections = List<NoteOrderSection>.from(widget.sections);
    _photos = List<NoteOrderItem>.from(widget.photos);
    _documents = List<NoteOrderItem>.from(widget.documents);
    _videos = List<NoteOrderItem>.from(widget.videos);
    _audios = List<NoteOrderItem>.from(widget.audios);

    _fullOrder = [];
    final seen = <String>{};
    void addId(String id) {
      if (seen.add(id)) _fullOrder.add(id);
    }

    for (final id in widget.sectionOrder) {
      addId(id);
    }
    for (final id in _mediaIds) {
      addId(id);
    }
    for (final section in _sections) {
      addId(section.id);
    }
    _mediaOrder = [
      for (final id in _fullOrder)
        if (_mediaIds.contains(id)) id,
    ];
  }

  /// `onReorderItem` hedef sırayı öğe çıkarıldıktan sonraki liste için
  /// verir; bu yüzden ek bir düzeltme gerekmez ([oldIndex] == [newIndex] ise
  /// liste değişmez).
  void _move<T>(List<T> list, int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), item);
  }

  void _syncFromFullOrder() {
    final byId = {for (final section in _sections) section.id: section};
    _sections = [
      for (final id in _fullOrder)
        if (byId.containsKey(id)) byId[id]!,
    ];
    _mediaOrder = [
      for (final id in _fullOrder)
        if (_mediaIds.contains(id)) id,
    ];
  }

  /// Sekme çubuğundaki medya bölümlerini sıralar; medya dışı bölümlerin
  /// yerleri korunarak yeni sıra nota yansıtılır.
  void _onMediaTabReorder(int oldIndex, int newIndex) {
    setState(() {
      _move(_mediaOrder, oldIndex, newIndex);
      final slots = <int>[];
      for (var i = 0; i < _fullOrder.length; i++) {
        if (_mediaIds.contains(_fullOrder[i])) slots.add(i);
      }
      for (var i = 0; i < slots.length && i < _mediaOrder.length; i++) {
        _fullOrder[slots[i]] = _mediaOrder[i];
      }
      _syncFromFullOrder();
    });
    widget.onSectionsChanged(List<String>.from(_fullOrder));
  }

  /// "Bölümler" sekmesindeki listede sıralama; sekme sırası da güncellenir.
  void _onSectionReorder(int oldIndex, int newIndex) {
    setState(() {
      _move(_sections, oldIndex, newIndex);
      final presentIds = {for (final section in _sections) section.id};
      final slots = <int>[];
      for (var i = 0; i < _fullOrder.length; i++) {
        if (presentIds.contains(_fullOrder[i])) slots.add(i);
      }
      for (var i = 0; i < slots.length && i < _sections.length; i++) {
        _fullOrder[slots[i]] = _sections[i].id;
      }
      _mediaOrder = [
        for (final id in _fullOrder)
          if (_mediaIds.contains(id)) id,
      ];
    });
    widget.onSectionsChanged(List<String>.from(_fullOrder));
  }

  int _countFor(String id) {
    switch (id) {
      case 'photos':
        return _photos.length;
      case 'documents':
        return _documents.length;
      case 'videos':
        return _videos.length;
      case 'audios':
        return _audios.length;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Column(
        children: [
          if (widget.showHandle)
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
            child: Row(
              children: [
                Icon(Icons.swap_vert_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sırala',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Sekmelere uzun basıp sürükleyerek bölüm sırasını, '
                'tutamaçlardan öğeleri sırala. Değişiklik hemen nota yansır.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Center(
                    child: ChoiceChip(
                      label: Text('Bölümler (${_sections.length})'),
                      selected: _selectedTab == 'overview',
                      onSelected: (_) =>
                          setState(() => _selectedTab = 'overview'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ReorderableListView.builder(
                      scrollDirection: Axis.horizontal,
                      buildDefaultDragHandles: false,
                      padding: EdgeInsets.zero,
                      itemCount: _mediaOrder.length,
                      onReorderItem: _onMediaTabReorder,
                      itemBuilder: (context, index) {
                        final id = _mediaOrder[index];
                        final meta = _mediaMeta[id]!;
                        return ReorderableDelayedDragStartListener(
                          key: ValueKey('tab-$id'),
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Center(
                              child: ChoiceChip(
                                label: Text('${meta.label} (${_countFor(id)})'),
                                selected: _selectedTab == id,
                                onSelected: (_) =>
                                    setState(() => _selectedTab = id),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 16),
          Expanded(child: _buildActiveList(theme, scheme)),
        ],
      ),
    );
  }

  Widget _buildActiveList(ThemeData theme, ColorScheme scheme) {
    switch (_selectedTab) {
      case 'overview':
        return _buildSectionList();
      case 'photos':
        return _buildItemList(
          items: _photos,
          emptyText: 'Bu notta fotoğraf yok.',
          showThumbnail: true,
          onChanged: (ordered) => widget.onPhotosChanged(ordered),
        );
      case 'documents':
        return _buildItemList(
          items: _documents,
          emptyText: 'Bu notta belge yok.',
          icon: Icons.insert_drive_file_outlined,
          onChanged: (ordered) => widget.onDocumentsChanged(ordered),
        );
      case 'videos':
        return _buildItemList(
          items: _videos,
          emptyText: 'Bu notta video yok.',
          showThumbnail: true,
          icon: Icons.movie_outlined,
          onChanged: (ordered) => widget.onVideosChanged(ordered),
        );
      default:
        return _buildItemList(
          items: _audios,
          emptyText: 'Bu notta ses kaydı yok.',
          icon: Icons.audiotrack_rounded,
          onChanged: (ordered) => widget.onAudiosChanged(ordered),
        );
    }
  }

  Widget _buildSectionList() {
    if (_sections.isEmpty) return _buildEmpty('Sıralanacak bölüm yok.');
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      itemCount: _sections.length,
      onReorderItem: _onSectionReorder,
      itemBuilder: (context, index) {
        final section = _sections[index];
        return Material(
          key: ValueKey('section-${section.id}'),
          color: Colors.transparent,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: Icon(section.icon),
            title: Text(section.label),
            subtitle: Text('${section.count} öğe'),
            trailing: ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle_rounded),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildItemList({
    required List<NoteOrderItem> items,
    required String emptyText,
    required ValueChanged<List<String>> onChanged,
    bool showThumbnail = false,
    IconData? icon,
  }) {
    if (items.isEmpty) return _buildEmpty(emptyText);
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      itemCount: items.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          _move(items, oldIndex, newIndex);
        });
        onChanged([for (final item in items) item.id]);
      },
      itemBuilder: (context, index) {
        final item = items[index];
        return Material(
          key: ValueKey('item-${item.id}'),
          color: Colors.transparent,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: _buildLeading(item, showThumbnail, icon),
            title: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle_rounded),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLeading(
    NoteOrderItem item,
    bool showThumbnail,
    IconData? fallbackIcon,
  ) {
    final thumb = item.thumbnailPath;
    if (showThumbnail && thumb != null && thumb.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 40,
          height: 40,
          child: NoteFileImage(path: thumb, fit: BoxFit.cover),
        ),
      );
    }
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        fallbackIcon ?? item.icon,
        size: 20,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _buildEmpty(String message) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
