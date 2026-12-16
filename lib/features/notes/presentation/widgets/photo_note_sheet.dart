import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../domain/entities/note.dart';
import 'photo_note_text.dart';

/// Fotoğraf altı metnini düzenleme sayfasını açar.
///
/// `null` dönerse kullanıcı vazgeçmiştir. Boş metinli bir [PhotoNote]
/// dönerse mevcut metin silinmek istenmiştir.
Future<PhotoNote?> showPhotoNoteSheet(
  BuildContext context, {
  PhotoNote? initial,
  String? photoName,
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 600;
  final sheet = PhotoNoteSheet(
    initial: initial,
    photoName: photoName,
    showHandle: !wide,
  );

  if (!wide) {
    return showMatTransparentSheet<PhotoNote>(
      context: context,
      isScrollControlled: true,
      builder: (_) => sheet,
    );
  }

  return showDialog<PhotoNote>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: MatGlassPanel(radius: 28, child: sheet),
      ),
    ),
  );
}

/// Fotoğraf altı metni düzenleyicisinin içeriği.
class PhotoNoteSheet extends StatefulWidget {
  const PhotoNoteSheet({
    super.key,
    this.initial,
    this.photoName,
    this.showHandle = true,
  });

  final PhotoNote? initial;
  final String? photoName;
  final bool showHandle;

  @override
  State<PhotoNoteSheet> createState() => _PhotoNoteSheetState();
}

class _PhotoNoteSheetState extends State<PhotoNoteSheet> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late PhotoNoteFormat _format;
  int? _titleColorValue;
  int? _textColorValue;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial?.text ?? '');
    _format = widget.initial?.format ?? PhotoNoteFormat.plain;
    _titleColorValue = widget.initial?.titleColorValue;
    _textColorValue = widget.initial?.textColorValue;
    _focusNode = FocusNode();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  PhotoNote get _current => PhotoNote(
    text: _controller.text,
    format: _format,
    titleColorValue: _titleColorValue,
    textColorValue: _textColorValue,
  );

  /// Başlık ya da gövde rengini seçtirir. "Otomatik" seçilirse renk temizlenir.
  Future<void> _pickColor({required bool title}) async {
    final theme = Theme.of(context);
    final fallback = title
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface;
    final current = title ? _titleColorValue : _textColorValue;
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(
        selectedColor: current ?? fallback.toARGB32(),
        allowDefault: true,
        title: title ? 'Başlık rengi' : 'Metin rengi',
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (title) {
        _titleColorValue = picked == -1 ? null : picked;
      } else {
        _textColorValue = picked == -1 ? null : picked;
      }
    });
  }

  void _save() {
    Navigator.of(context).pop(_current);
  }

  /// Seçili metni (yoksa imleci) verilen işaretlerin arasına alır.
  void _wrapSelection(String before, String after) {
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    if (!selection.isValid) {
      final newText = '$text$before$after';
      _controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: text.length + before.length),
      );
      return;
    }
    final selected = text.substring(selection.start, selection.end);
    final newText = text.replaceRange(
      selection.start,
      selection.end,
      '$before$selected$after',
    );
    _controller.value = value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(
        offset:
            selection.start + before.length + selected.length + after.length,
      ),
      composing: TextRange.empty,
    );
  }

  /// İmlecin bulunduğu satırın başına bir işaret ekler (başlık, liste...).
  void _prefixCurrentLine(String prefix) {
    final value = _controller.value;
    final text = value.text;
    final offset = value.selection.isValid
        ? value.selection.start
        : text.length;
    final lineStart = offset <= 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    final newText = text.replaceRange(lineStart, lineStart, prefix);
    _controller.value = value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: offset + prefix.length),
      composing: TextRange.empty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final screen = MediaQuery.sizeOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final wide = screen.width >= 600;
    final availableHeight = screen.height - viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? 480 : double.infinity,
            maxHeight: availableHeight * 0.9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showHandle)
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.notes_rounded, size: 20, color: accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Fotoğraf metni',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (widget.photoName != null &&
                              widget.photoName!.trim().isNotEmpty)
                            Text(
                              widget.photoName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final format in PhotoNoteFormat.values)
                      _FormatChip(
                        format: format,
                        selected: _format == format,
                        onTap: () => setState(() => _format = format),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  switch (_format) {
                    PhotoNoteFormat.plain =>
                      'Düz metin: yazdığın gibi görünür.',
                    PhotoNoteFormat.markdown => '**kalın**, *italik*, ==vurgu==, `kod`, # başlık, - liste',
                    PhotoNoteFormat.rich => 'İlk satır başlık olur. Altında **kalın**, ==vurgu==, `kod` kullanabilirsin.',
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Renkler',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _ColorField(
                        label: 'Başlık',
                        colorValue: _titleColorValue,
                        fallbackColor: theme.colorScheme.primary,
                        onTap: () => _pickColor(title: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ColorField(
                        label: 'Metin',
                        colorValue: _textColorValue,
                        fallbackColor: theme.colorScheme.onSurface,
                        onTap: () => _pickColor(title: false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Başlık rengi; Zengin biçimin ilk satırına ve Markdown '
                  'başlıklarına uygulanır.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  minLines: 4,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                  decoration: InputDecoration(
                    hintText: _format == PhotoNoteFormat.rich
                        ? 'Kısa başlık\nSonra açıklama...'
                        : 'Bu fotoğraf için not...',
                    filled: true,
                    fillColor: theme.colorScheme.surface.withValues(
                      alpha: 0.55,
                    ),
                    contentPadding: const EdgeInsets.all(14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_format != PhotoNoteFormat.plain) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ToolButton(
                        tooltip: 'Kalın',
                        icon: Icons.format_bold_rounded,
                        onTap: () => _wrapSelection('**', '**'),
                      ),
                      _ToolButton(
                        tooltip: 'İtalik',
                        icon: Icons.format_italic_rounded,
                        onTap: () => _wrapSelection('*', '*'),
                      ),
                      _ToolButton(
                        tooltip: 'Vurgu',
                        icon: Icons.format_color_fill_rounded,
                        onTap: () => _wrapSelection('==', '=='),
                      ),
                      _ToolButton(
                        tooltip: 'Kod',
                        icon: Icons.code_rounded,
                        onTap: () => _wrapSelection('`', '`'),
                      ),
                      _ToolButton(
                        tooltip: 'Başlık',
                        icon: Icons.title_rounded,
                        onTap: () => _prefixCurrentLine('# '),
                      ),
                      _ToolButton(
                        tooltip: 'Madde',
                        icon: Icons.format_list_bulleted_rounded,
                        onTap: () => _prefixCurrentLine('- '),
                      ),
                      _ToolButton(
                        tooltip: 'Bağlantı',
                        icon: Icons.link_rounded,
                        onTap: () => _wrapSelection('[', '](https://)'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Önizleme',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                  child: _current.isEmpty
                      ? Text(
                          'Metin yazınca burada görünür.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.7),
                            fontStyle: FontStyle.italic,
                          ),
                        )
                      : PhotoNoteText(
                          note: _current,
                          textColor: theme.colorScheme.onSurface,
                          accentColor: accent,
                          fontSize: 13,
                        ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (!_current.isEmpty)
                      TextButton.icon(
                        onPressed: () => setState(_controller.clear),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Temizle'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                        ),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Vazgeç'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _save, child: const Text('Kaydet')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final PhotoNoteFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final (label, icon) = switch (format) {
      PhotoNoteFormat.plain => ('Düz', Icons.notes_rounded),
      PhotoNoteFormat.markdown => ('Markdown', Icons.code_rounded),
      PhotoNoteFormat.rich => ('Zengin', Icons.auto_awesome_rounded),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : theme.colorScheme.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.65)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? accent : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? accent : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Başlık/gövde rengi seçim düğmesi; renk seçilmemişse "Otomatik" gösterir.
class _ColorField extends StatelessWidget {
  const _ColorField({
    required this.label,
    required this.colorValue,
    required this.fallbackColor,
    required this.onTap,
  });

  final String label;
  final int? colorValue;

  /// Renk seçilmediğinde önizlemede gösterilecek varsayılan renk.
  final Color fallbackColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final automatic = colorValue == null;
    final swatch = colorValue != null ? Color(colorValue!) : fallbackColor;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              child: automatic
                  ? Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color:
                          ThemeData.estimateBrightnessForColor(swatch) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black87,
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    automatic ? 'Otomatik' : 'Özel renk',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.palette_outlined,
              size: 17,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
