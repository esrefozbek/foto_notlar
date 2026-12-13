import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts_lite.dart';

import '../models/note.dart';
import 'note_file_image.dart';

TextStyle _noteFontStyle(String family, {required TextStyle base}) {
  switch (family) {
    case 'default':
      return base;
    case 'serif':
      return base.copyWith(fontFamily: 'Georgia');
    case 'monospace':
      return base.copyWith(fontFamily: 'RobotoMono');
    case 'cursive':
      return base.copyWith(fontFamily: 'DancingScript');
    case 'rounded':
      return GoogleFontsLite.getFont('Nunito', textStyle: base);
    default:
      return GoogleFontsLite.getFont(family, textStyle: base);
  }
}

/// Not listesinde ve ızgara görünümünde kullanılan kart widget'ı.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onArchive,
    required this.onLongPress,
    this.isCompact = false,
    this.equalCompactHeight = false,
  });

  final Note note;
  final bool isCompact;
  final bool equalCompactHeight;
  final VoidCallback onTap;
  final VoidCallback onArchive;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final backgroundPath = note.backgroundImagePath;
    final colorScheme = Theme.of(context).colorScheme;
    final hasCustomNoteColor = note.colorValue != 0xFFFFFFFF;
    final cardColor = hasCustomNoteColor
        ? Color(note.colorValue)
        : colorScheme.surface;
    final isDark =
        ThemeData.estimateBrightnessForColor(cardColor) == Brightness.dark;
    final textColor = hasCustomNoteColor
        ? isDark
              ? Colors.white
              : Colors.black87
        : colorScheme.onSurface;
    final secondaryTextColor = hasCustomNoteColor
        ? isDark
              ? Colors.white70
              : Colors.black54
        : colorScheme.onSurfaceVariant;

    return GestureDetector(
      onLongPress: onLongPress,
      child: Card(
        color: cardColor,
        elevation: note.isPinned ? 4 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: note.isPinned
                ? colorScheme.primary.withValues(alpha: 0.5)
                : colorScheme.outline.withValues(alpha: 0.2),
            width: note.isPinned ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (backgroundPath != null)
                Positioned.fill(
                  child: Opacity(
                    opacity: note.backgroundImageOpacity,
                    child: NoteFileImage(
                      path: backgroundPath,
                      fit: switch (note.backgroundImageFit) {
                        'contain' => BoxFit.contain,
                        'fill' => BoxFit.fill,
                        _ => BoxFit.cover,
                      },
                      alignment: switch (note.backgroundImageAlignment) {
                        'top' => Alignment.topCenter,
                        'bottom' => Alignment.bottomCenter,
                        _ => Alignment.center,
                      },
                    ),
                  ),
                ),
              if (isCompact)
                _CompactLayout(
                  note: note,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                  onArchive: onArchive,
                  equalHeight: equalCompactHeight,
                )
              else
                _GridLayout(
                  note: note,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                  onArchive: onArchive,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Kompakt (liste) düzen ────────────────────────────────────────────────────

class _CompactLayout extends StatelessWidget {
  const _CompactLayout({
    required this.note,
    required this.textColor,
    required this.secondaryTextColor,
    required this.onArchive,
    required this.equalHeight,
  });

  final Note note;
  final Color textColor;
  final Color secondaryTextColor;
  final VoidCallback onArchive;
  final bool equalHeight;

  @override
  Widget build(BuildContext context) {
    final sectionTitles = _extractSectionTitles(note);
    final hasContent = note.content.trim().isNotEmpty;
    final hasBadges =
        note.hasAudio ||
        note.hasDocuments ||
        note.hasVideos ||
        note.hasLocation ||
        note.hasReminder ||
        note.hasAiIndex;
    final hasKeywords = note.hasAiIndex && note.aiKeywords.isNotEmpty;
    // Sabit yükseklikli (equalHeight) kompakt kartlarda tüm satırlar
    // sığmadığı için yalnızca öncelikli bilgiler gösterilir.
    final showSectionTitles = sectionTitles.isNotEmpty && !equalHeight;
    final showKeywords = hasKeywords && !equalHeight;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (note.coverPath != null) _ThumbnailBox(note: note),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TitleRow(note: note, textColor: textColor),
                if (hasBadges) ...[
                  const SizedBox(height: 4),
                  _BadgeRow(note: note, singleLine: equalHeight),
                ],
                if (showSectionTitles) ...[
                  const SizedBox(height: 4),
                  _SectionTitlesLine(
                    titles: sectionTitles,
                    textColor: textColor,
                    fontFamily: note.fontFamily,
                  ),
                ],

                // SADECE ETİKETLER (TEK SATIR)
                if (showKeywords) _AiInsightSection(note: note),

                if (!equalHeight || (!showSectionTitles && !showKeywords)) ...[
                  const SizedBox(height: 4),
                  _MarkdownSnippet(
                    data: hasContent ? note.content : '',
                    maxLines: equalHeight
                        ? 1
                        : (sectionTitles.isNotEmpty ? 1 : 2),
                    style: _noteFontStyle(
                      note.fontFamily,
                      base: TextStyle(fontSize: 13, color: secondaryTextColor),
                    ),
                  ),
                ],
                const Spacer(),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DateFormat(
                        'd MMM yyyy, HH:mm',
                        'tr_TR',
                      ).format(note.updatedAt),
                      style: TextStyle(fontSize: 11, color: secondaryTextColor),
                    ),
                    _ArchiveButton(
                      secondaryTextColor: secondaryTextColor,
                      onArchive: onArchive,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
    return equalHeight
        ? SizedBox(height: 120, child: row)
        : IntrinsicHeight(child: row);
  }
}

// ── Izgara düzen ─────────────────────────────────────────────────────────────

class _GridLayout extends StatelessWidget {
  const _GridLayout({
    required this.note,
    required this.textColor,
    required this.secondaryTextColor,
    required this.onArchive,
  });

  final Note note;
  final Color textColor;
  final Color secondaryTextColor;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final sectionTitles = _extractSectionTitles(note);
    final hasBadges =
        note.hasAudio ||
        note.hasDocuments ||
        note.hasVideos ||
        note.hasLocation ||
        note.hasReminder ||
        note.hasAiIndex;
    final hasKeywords = note.hasAiIndex && note.aiKeywords.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note.coverPath != null)
          Expanded(
            flex: 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                NoteFileImage(path: note.coverPath!, fit: BoxFit.cover),
                if (note.isPinned)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.push_pin_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                if (note.imagesFilePaths.length > 1)
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.photo_library,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '+${note.imagesFilePaths.length - 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          flex: note.coverPath != null ? 3 : 5,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            // Kart yüksekliği sabit olduğu için hangi satırların
            // gösterileceği mevcut alana göre belirlenir (taşma önlenir).
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tight = constraints.maxHeight < 140;
                final veryTight = constraints.maxHeight < 90;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TitleRow(
                      note: note,
                      textColor: textColor,
                      hidePinWhenImagePresent: true,
                    ),
                    if (hasBadges) ...[
                      const SizedBox(height: 3),
                      // Rozetler ızgarada tek satırda kaydırılır; böylece
                      // kart yüksekliği sabit kalır ve taşma olmaz.
                      _BadgeRow(note: note, singleLine: true),
                    ],
                    if (!tight && sectionTitles.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      _SectionTitlesLine(
                        titles: sectionTitles,
                        textColor: textColor,
                        fontFamily: note.fontFamily,
                      ),
                    ],

                    // SADECE ETİKETLER (TEK SATIR)
                    if (!tight && hasKeywords) _AiInsightSection(note: note),

                    if (!veryTight) ...[
                      const SizedBox(height: 4),
                      Expanded(
                        child: _MarkdownSnippet(
                          data: note.content,
                          maxLines: note.coverPath != null
                              ? (tight ? 1 : 2)
                              : 4, // Eski ferah hali
                          style: _noteFontStyle(
                            note.fontFamily,
                            base: TextStyle(
                              fontSize: 13,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormat(
                            'd MMM yyyy',
                            'tr_TR',
                          ).format(note.updatedAt),
                          style: TextStyle(
                            fontSize: 10,
                            color: secondaryTextColor,
                          ),
                        ),
                        _ArchiveButton(
                          secondaryTextColor: secondaryTextColor,
                          onArchive: onArchive,
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// ── YENİ EKLENEN: SADECE ETİKETLERİ GÖSTEREN KOMPAKT ALAN ──────────────────

class _AiInsightSection extends StatelessWidget {
  const _AiInsightSection({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    final keywords = note.aiKeywords;
    if (keywords.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 2),
      height: 22, // Yükseklik sabit, kartı şişirmez
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: keywords
              .map(
                (kw) => Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      kw,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

// ── Küçük yardımcı widget'lar ────────────────────────────────────────────────

List<String> _extractSectionTitles(Note note) => note.textBlocks
    .map(
      (block) => block.title
          .replaceAll(RegExp(r'^[#>\-\s]+'), '')
          .replaceAll(RegExp(r'[*_`]+'), '')
          .trim(),
    )
    .where((title) => title.isNotEmpty)
    .toList();

class _SectionTitlesLine extends StatelessWidget {
  const _SectionTitlesLine({
    required this.titles,
    required this.textColor,
    required this.fontFamily,
  });

  final List<String> titles;
  final Color textColor;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          Icons.segment_rounded,
          size: 14,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            titles.join(' • '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _noteFontStyle(
              fontFamily,
              base: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textColor.withValues(alpha: 0.85),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kartlarda Markdown işaretlerini gizleyip kısa, biçimlendirilmiş bir özet gösterir.
class _MarkdownSnippet extends StatelessWidget {
  const _MarkdownSnippet({
    required this.data,
    required this.maxLines,
    required this.style,
  });

  final String data;
  final int maxLines;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final normalized = data
        .replaceAllMapped(
          RegExp(r'^\s{0,3}#{1,6}\s+', multiLine: true),
          (_) => '',
        )
        .replaceAllMapped(RegExp(r'^\s*>\s?', multiLine: true), (_) => '')
        .replaceAllMapped(RegExp(r'^\s*[-*+]\s+', multiLine: true), (_) => '• ')
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\([^)]+\)'),
          (match) => match.group(1) ?? '',
        );
    final spans = <TextSpan>[];
    final markdownPattern = RegExp(
      r'(\*\*\*.+?\*\*\*|\*\*.+?\*\*|~~.+?~~|`[^`]+`|\*[^*]+\*)',
      dotAll: true,
    );
    var cursor = 0;
    for (final match in markdownPattern.allMatches(normalized)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: normalized.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('***') && token.endsWith('***')) {
        spans.add(
          TextSpan(
            text: token.substring(3, token.length - 3),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      } else if (token.startsWith('~~')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(decoration: TextDecoration.lineThrough),
          ),
        );
      } else if (token.startsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < normalized.length) {
      spans.add(TextSpan(text: normalized.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Listte thumbnail; birden fazla foto varsa "+N" rozeti gösterir.
class _ThumbnailBox extends StatelessWidget {
  const _ThumbnailBox({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      child: Stack(
        fit: StackFit.expand,
        children: [
          NoteFileImage(path: note.coverPath!, fit: BoxFit.cover),
          if (note.imagesFilePaths.length > 1)
            Positioned(
              bottom: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '+${note.imagesFilePaths.length - 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Başlık satırı; pin ikonu ve başlığı içerir.
class _TitleRow extends StatelessWidget {
  const _TitleRow({
    required this.note,
    required this.textColor,
    this.hidePinWhenImagePresent = false,
  });

  final Note note;
  final Color textColor;
  final bool hidePinWhenImagePresent;

  @override
  Widget build(BuildContext context) {
    final titleColor = note.pageTextColorValue == null
        ? textColor
        : Color(note.pageTextColorValue!);
    final titleStyle = _noteFontStyle(
      note.fontFamily,
      base: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: titleColor,
      ),
    );
    final showPin = hidePinWhenImagePresent
        ? (note.isPinned && note.coverPath == null)
        : note.isPinned;

    return Row(
      children: [
        if (showPin) ...[
          Icon(
            Icons.push_pin_rounded,
            size: 14,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            note.title,
            key: ValueKey(
              'note-title-${note.id}-${note.fontFamily}-${note.pageTextColorValue}',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          ),
        ),
      ],
    );
  }
}

/// Medya ve AI rozet satırı.
class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.note, this.singleLine = false});

  final Note note;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final badges = <Widget>[
      if (note.hasAudio)
        _Badge(
          icon: Icons.graphic_eq_rounded,
          label: '${note.audios.length} Ses',
          color: Colors.purple,
        ),
      if (note.hasDocuments)
        _Badge(
          icon: Icons.attach_file_rounded,
          label: '${note.documents.length} Belge',
          color: Colors.blue,
        ),
      if (note.hasVideos)
        _Badge(
          icon: Icons.videocam_rounded,
          label: '${note.videos.length} Video',
          color: Colors.red,
        ),
      if (note.hasLocation)
        _Badge(
          icon: Icons.location_on_rounded,
          label: note.locations.length > 1
              ? '${note.locations.length} Konum'
              : 'Konum',
          color: Colors.green,
        ),
      if (note.hasReminder)
        _Badge(
          icon: Icons.alarm_rounded,
          label: DateFormat(
            'd MMM HH:mm',
            'tr_TR',
          ).format(note.reminderDateTime!),
          color: note.isReminderExpired ? Colors.grey : Colors.amber,
        ),
      if (note.hasAiIndex)
        const _Badge(
          icon: Icons.auto_awesome_rounded,
          label: 'AI',
          color: Colors.teal,
        ),
    ];
    if (singleLine) {
      return SizedBox(
        height: 16,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: badges),
        ),
      );
    }
    return Wrap(spacing: 4, runSpacing: 2, children: badges);
  }
}

/// Tekil rozet.
class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final MaterialColor color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color.shade700),
          const SizedBox(width: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: color.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Arşiv ikonu butonu.
class _ArchiveButton extends StatelessWidget {
  const _ArchiveButton({
    required this.secondaryTextColor,
    required this.onArchive,
  });

  final Color secondaryTextColor;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Arşive kaldır',
      icon: Icon(Icons.archive_outlined, size: 18, color: secondaryTextColor),
      onPressed: onArchive,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
    );
  }
}
