import 'package:flutter_markdown_plus/flutter_markdown_plus.dart' as markdown;
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import '../../domain/entities/note.dart';
import 'note_font_picker.dart';

class TextBlockStyleDialog extends StatefulWidget {
  const TextBlockStyleDialog({super.key, required this.block});

  final NoteTextBlock block;

  @override
  State<TextBlockStyleDialog> createState() => _TextBlockStyleDialogState();
}

class _TextBlockStyleDialogState extends State<TextBlockStyleDialog> {
  late NoteTextBlock _block;

  @override
  void initState() {
    super.initState();
    _block = widget.block.copyWith();
  }

  String _fontLabel(String family) => noteFontOptions.firstWhere(
    (option) => option['key'] == family,
    orElse: () => {'label': family},
  )['label']!;

  Future<int?> _chooseColor(int color) => showDialog<int>(
    context: context,
    builder: (context) => WordColorPickerDialog(selectedColor: color),
  );

  @override
  Widget build(BuildContext context) => MatTransparentAlertDialog(
    title: const Text('Metin görünümü'),
    content: SizedBox(
      width: 380,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Başlık yazı tipi'),
              subtitle: Text(
                _fontLabel(_block.titleFontFamily),
                style: noteStyleForFont(
                  _block.titleFontFamily,
                  base: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final font = await showNoteFontPicker(
                  context,
                  _block.titleFontFamily,
                );
                if (font != null) setState(() => _block.titleFontFamily = font);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Metin yazı tipi'),
              subtitle: Text(
                _fontLabel(_block.textFontFamily),
                style: noteStyleForFont(
                  _block.textFontFamily,
                  base: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final font = await showNoteFontPicker(
                  context,
                  _block.textFontFamily,
                );
                if (font != null) setState(() => _block.textFontFamily = font);
              },
            ),
            const SizedBox(height: 16),
            _ColorSettingRow(
              label: 'Başlık rengi',
              color: _block.titleColorValue,
              onTap: () async {
                final color = await _chooseColor(_block.titleColorValue);
                if (color != null) {
                  setState(() => _block.titleColorValue = color);
                }
              },
            ),
            _ColorSettingRow(
              label: 'Metin rengi',
              color: _block.textColorValue,
              onTap: () async {
                final color = await _chooseColor(_block.textColorValue);
                if (color != null) {
                  setState(() => _block.textColorValue = color);
                }
              },
            ),
            const SizedBox(height: 8),
            Text('Başlık boyutu: ${_block.titleFontSize.round()} px'),
            Slider(
              min: 14,
              max: 32,
              divisions: 18,
              value: _block.titleFontSize,
              onChanged: (value) =>
                  setState(() => _block.titleFontSize = value),
            ),
            Text('Metin boyutu: ${_block.fontSize.round()} px'),
            Slider(
              min: 12,
              max: 28,
              divisions: 16,
              value: _block.fontSize,
              onChanged: (value) => setState(() => _block.fontSize = value),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: markdown.MarkdownBody(
                data: _block.title.trim().isEmpty
                    ? 'Bölüm başlığı önizlemesi'
                    : _block.title,
                styleSheet: markdown.MarkdownStyleSheet(
                  p: noteStyleForFont(
                    _block.titleFontFamily,
                    base: TextStyle(
                      color: Color(_block.titleColorValue),
                      fontSize: _block.titleFontSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  strong: TextStyle(
                    color: Color(_block.titleColorValue),
                    fontSize: _block.titleFontSize,
                    fontWeight: FontWeight.w900,
                  ),
                  em: TextStyle(
                    color: Color(_block.titleColorValue),
                    fontSize: _block.titleFontSize,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('İptal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _block),
        child: const Text('Uygula'),
      ),
    ],
  );
}

class _ColorSettingRow extends StatelessWidget {
  const _ColorSettingRow({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Color(color),
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
      ),
    ),
  );
}
