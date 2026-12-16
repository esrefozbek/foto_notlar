import 'package:material_ui/material_ui.dart';

import '../../domain/entities/note.dart';

/// Fotoğraf altı metnini seçilen biçime göre çizer.
///
/// Üç biçim desteklenir:
/// * [PhotoNoteFormat.plain]: metin olduğu gibi gösterilir.
/// * [PhotoNoteFormat.markdown]: başlık, liste, alıntı, kalın, italik, kod,
///   vurgu ve bağlantı işaretleri yorumlanır.
/// * [PhotoNoteFormat.rich]: ilk satır başlık olur; kalan satırlarda aynı
///   satır içi işaretler desteklenir.
///
/// Şeritte küçük (2 satır), tam ekranda geniş metin için kullanılır.
class PhotoNoteText extends StatelessWidget {
  const PhotoNoteText({
    super.key,
    required this.note,
    required this.textColor,
    this.accentColor,
    this.fontSize = 13,
    this.maxLines,
    this.shadows,
  });

  final PhotoNote note;
  final Color textColor;
  final Color? accentColor;
  final double fontSize;
  final int? maxLines;

  /// Kutu kullanılmayan yerlerde okunabilirlik için metin gölgesi.
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final text = note.text.trim();
    if (text.isEmpty) return const SizedBox.shrink();

    final accent = accentColor ?? Theme.of(context).colorScheme.primary;
    // Fotoğraf metninde seçilen renkler varsa temanın/notun rengini ezer.
    final baseColor = note.textColorValue != null
        ? Color(note.textColorValue!)
        : textColor;
    final titleColor = note.titleColorValue != null
        ? Color(note.titleColorValue!)
        : accent;
    final base = TextStyle(
      fontSize: fontSize,
      height: 1.35,
      color: baseColor,
      shadows: shadows,
    );
    final overflow = maxLines == null ? null : TextOverflow.ellipsis;

    if (note.format == PhotoNoteFormat.plain) {
      return Text(text, style: base, maxLines: maxLines, overflow: overflow);
    }

    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      _appendLine(
        spans,
        lines[i],
        base,
        accent,
        titleColor,
        rich: note.format == PhotoNoteFormat.rich,
        isFirst: i == 0,
      );
    }

    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  void _appendLine(
    List<InlineSpan> spans,
    String raw,
    TextStyle base,
    Color accent,
    Color titleColor, {
    required bool rich,
    required bool isFirst,
  }) {
    final line = raw.trimRight();
    final trimmed = line.trimLeft();
    final indent = line.substring(0, line.length - trimmed.length);

    if (trimmed.isEmpty) {
      spans.add(TextSpan(text: line));
      return;
    }

    // Zengin biçimde ilk satır başlık gibi görünür.
    if (rich && isFirst) {
      final titleStyle = base.copyWith(
        fontSize: (base.fontSize ?? 13) + 3,
        fontWeight: FontWeight.w800,
        color: titleColor,
        height: 1.25,
      );
      spans.addAll(_inlineSpans(trimmed, titleStyle, accent));
      return;
    }

    if (trimmed.startsWith('#')) {
      final level = trimmed.split(' ').first.length;
      final content = trimmed.replaceFirst(RegExp(r'^#+\s*'), '');
      final extra = level >= 3 ? 0.0 : (level == 2 ? 1.0 : 3.0);
      final headingStyle = base.copyWith(
        fontSize: (base.fontSize ?? 13) + extra,
        fontWeight: FontWeight.w800,
        color: titleColor,
        height: 1.3,
      );
      if (indent.isNotEmpty) spans.add(TextSpan(text: indent));
      spans.addAll(_inlineSpans(content, headingStyle, accent));
      return;
    }

    final bulletMatch = RegExp(r'^([-*+]|\d+\.)\s+').firstMatch(trimmed);
    if (bulletMatch != null) {
      final content = trimmed.substring(bulletMatch.end);
      final marker = bulletMatch.group(1)!;
      final isOrdered = RegExp(r'\d').hasMatch(marker);
      if (indent.isNotEmpty) spans.add(TextSpan(text: indent));
      spans.add(
        TextSpan(
          text: isOrdered ? '$marker ' : '•  ',
          style: base.copyWith(color: accent, fontWeight: FontWeight.w700),
        ),
      );
      spans.addAll(_inlineSpans(content, base, accent));
      return;
    }

    if (trimmed.startsWith('> ')) {
      final quoteStyle = base.copyWith(
        fontStyle: FontStyle.italic,
        color: (base.color ?? accent).withValues(alpha: 0.78),
      );
      if (indent.isNotEmpty) spans.add(TextSpan(text: indent));
      spans.add(
        TextSpan(
          text: '▏ ',
          style: base.copyWith(color: accent.withValues(alpha: 0.6)),
        ),
      );
      spans.addAll(_inlineSpans(trimmed.substring(2), quoteStyle, accent));
      return;
    }

    if (indent.isNotEmpty) spans.add(TextSpan(text: indent));
    spans.addAll(_inlineSpans(trimmed, base, accent));
  }

  static final RegExp _inlinePattern = RegExp(
    r'\*\*(.+?)\*\*|__(.+?)__|==(.+?)==|`([^`]+)`|\*(.+?)\*|_(.+?)_|\[([^\]]+)\]\(([^)]+)\)',
  );

  List<InlineSpan> _inlineSpans(String text, TextStyle style, Color accent) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final match in _inlinePattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      final bold = match.group(1) ?? match.group(2);
      final highlight = match.group(3);
      final code = match.group(4);
      final italic = match.group(5) ?? match.group(6);
      final linkText = match.group(7);
      if (bold != null) {
        spans.add(
          TextSpan(
            text: bold,
            style: style.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (highlight != null) {
        spans.add(
          TextSpan(
            text: highlight,
            style: style.copyWith(
              backgroundColor: accent.withValues(alpha: 0.22),
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: style.copyWith(
              fontFamily: 'monospace',
              backgroundColor: (style.color ?? accent).withValues(alpha: 0.08),
              fontSize: (style.fontSize ?? 13) - 0.5,
            ),
          ),
        );
      } else if (italic != null) {
        spans.add(
          TextSpan(
            text: italic,
            style: style.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (linkText != null) {
        spans.add(
          TextSpan(
            text: linkText,
            style: style.copyWith(
              color: accent,
              decoration: TextDecoration.underline,
              decorationColor: accent,
            ),
          ),
        );
      }
      last = match.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }
}
