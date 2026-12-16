import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mat_transparent.dart';

class WordColorPickerDialog extends StatefulWidget {
  final int selectedColor;
  final bool allowDefault;
  final String title;

  const WordColorPickerDialog({
    super.key,
    required this.selectedColor,
    this.allowDefault = false,
    this.title = 'Not rengi seç',
  });

  @override
  State<WordColorPickerDialog> createState() => _WordColorPickerDialogState();
}

class _WordColorPickerDialogState extends State<WordColorPickerDialog> {
  static const _recentColorsKey = 'note_color_picker_recent_colors_v1';

  late Color _selected;
  List<Color> _recentColors = const [];

  @override
  void initState() {
    super.initState();
    _selected = Color(widget.selectedColor);
    _loadRecentColors();
  }

  Future<void> _loadRecentColors() async {
    final preferences = await SharedPreferences.getInstance();
    final values = preferences.getStringList(_recentColorsKey) ?? const [];
    final colors = values
        .map((value) => int.tryParse(value, radix: 16))
        .whereType<int>()
        .map(Color.new)
        .toList();
    if (mounted) setState(() => _recentColors = colors);
  }

  Future<void> _saveRecentColors(List<Color> colors) async {
    setState(() => _recentColors = colors);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _recentColorsKey,
      colors.map((color) => color.toARGB32().toRadixString(16)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MatTransparentAlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: ColorPicker(
            color: _selected,
            onColorChanged: (color) => setState(() => _selected = color),
            width: 38,
            height: 38,
            spacing: 7,
            runSpacing: 7,
            wheelDiameter: 190,
            enableOpacity: true,
            showColorCode: true,
            showColorName: true,
            showRecentColors: true,
            maxRecentColors: 8,
            recentColors: _recentColors,
            onRecentColorsChanged: _saveRecentColors,
            heading: const Text('Renk seçimi'),
            subheading: const Text('Hazır renkler'),
            wheelSubheading: const Text('İnce ayar'),
            opacitySubheading: const Text('Saydamlık'),
            recentColorsSubheading: const Text('Son kullanılanlar'),
            pickerTypeLabels: const {
              ColorPickerType.primary: 'Ana renkler',
              ColorPickerType.accent: 'Vurgu renkleri',
              ColorPickerType.bw: 'Siyah-beyaz',
              ColorPickerType.wheel: 'Renk çarkı',
            },
            pickersEnabled: const {
              ColorPickerType.both: false,
              ColorPickerType.primary: true,
              ColorPickerType.accent: true,
              ColorPickerType.bw: true,
              ColorPickerType.wheel: true,
            },
            copyPasteBehavior: const ColorPickerCopyPasteBehavior(
              copyButton: true,
              pasteButton: true,
              longPressMenu: true,
            ),
            colorCodeHasColor: true,
            actionButtons: const ColorPickerActionButtons(
              okButton: false,
              closeButton: false,
              dialogActionButtons: false,
            ),
          ),
        ),
      ),
      actions: [
        if (widget.allowDefault)
          TextButton(
            onPressed: () => Navigator.pop(context, -1),
            child: const Text('Otomatik'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            HapticFeedback.selectionClick();
            Navigator.pop(context, _selected.toARGB32());
          },
          child: const Text('Uygula'),
        ),
      ],
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      iconColor: colors.primary,
    );
  }
}
