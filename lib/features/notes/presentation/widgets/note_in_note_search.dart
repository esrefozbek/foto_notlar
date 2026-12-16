import 'package:material_ui/material_ui.dart';

import '../../../../services/note_share_service.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../domain/entities/note.dart';

enum NoteSearchKind {
  title,
  textBlock,
  image,
  audio,
  document,
  video,
  location,
}

extension NoteSearchKindIcon on NoteSearchKind {
  IconData get icon => switch (this) {
    NoteSearchKind.title => Icons.title_rounded,
    NoteSearchKind.textBlock => Icons.notes_rounded,
    NoteSearchKind.image => Icons.photo_outlined,
    NoteSearchKind.audio => Icons.audiotrack_rounded,
    NoteSearchKind.document => Icons.description_outlined,
    NoteSearchKind.video => Icons.videocam_outlined,
    NoteSearchKind.location => Icons.location_on_outlined,
  };
}

class NoteSearchResult {
  const NoteSearchResult({
    required this.kind,
    required this.id,
    required this.label,
    required this.snippet,
  });

  final NoteSearchKind kind;
  final String id;
  final String label;
  final String snippet;

  IconData get icon => kind.icon;
}

Future<NoteSearchResult?> showInNoteSearchSheet({
  required BuildContext context,
  required List<NoteSearchResult> Function(String query) collectResults,
}) async {
  final controller = TextEditingController();
  final result = await showModalBottomSheet<NoteSearchResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    useSafeArea: true,
    builder: (sheetContext) => MatTransparentSheet(
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final query = controller.text.trim();
          final results = collectResults(query);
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
                                subtitle: _HighlightedSnippet(
                                  snippet: item.snippet,
                                  query: query,
                                ),
                                onTap: () => Navigator.pop(sheetContext, item),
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
  return result;
}

List<NoteSearchResult> collectInNoteSearchResults({
  required String rawQuery,
  required String title,
  required List<({String id, String title, String content})> textBlocks,
  required List<String> imagePaths,
  required List<AudioItem> audios,
  required List<DocumentItem> documents,
  required List<VideoItem> videos,
  required List<LocationItem> locations,
}) {
  final query = rawQuery.trim();
  if (query.isEmpty) return const [];
  final needle = query.toLowerCase();

  bool matches(String value) => value.toLowerCase().contains(needle);

  final results = <NoteSearchResult>[];
  if (matches(title.trim())) {
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.title,
        id: 'title',
        label: 'Not başlığı',
        snippet: title.trim(),
      ),
    );
  }

  for (final block in textBlocks) {
    final blockTitle = block.title.trim();
    final blockBody = block.content.trim();
    if (!matches('$blockTitle\n$blockBody')) continue;
    final snippetSource = matches(blockBody) ? blockBody : blockTitle;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.textBlock,
        id: block.id,
        label: 'Metin bölümü • ${blockTitle.isEmpty ? 'Başlıksız' : blockTitle}',
        snippet: _snippetFor(snippetSource, needle),
      ),
    );
  }

  for (var i = 0; i < imagePaths.length; i++) {
    final path = imagePaths[i];
    final name = NoteShareService.fileNameForPath(path);
    if (!matches(name)) continue;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.image,
        id: path,
        label: 'Fotoğraf ${i + 1}',
        snippet: name,
      ),
    );
  }

  for (final audio in audios) {
    if (!matches(audio.name)) continue;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.audio,
        id: audio.id,
        label: 'Ses kaydı',
        snippet: audio.name,
      ),
    );
  }

  for (final document in documents) {
    if (!matches(document.name)) continue;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.document,
        id: document.id,
        label: 'Belge',
        snippet: document.name,
      ),
    );
  }

  for (final video in videos) {
    if (!matches(video.name)) continue;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.video,
        id: video.id,
        label: 'Video',
        snippet: video.name,
      ),
    );
  }

  for (var i = 0; i < locations.length; i++) {
    final location = locations[i];
    final searchable = [
      location.placeName ?? '',
      location.address ?? '',
      location.displayName,
      location.googleMapsUri.toString(),
    ].join(' ');
    if (!matches(searchable)) continue;
    results.add(
      NoteSearchResult(
        kind: NoteSearchKind.location,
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

class _HighlightedSnippet extends StatelessWidget {
  const _HighlightedSnippet({required this.snippet, required this.query});

  final String snippet;
  final String query;

  @override
  Widget build(BuildContext context) {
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
}
