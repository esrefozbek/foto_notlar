import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/word_color_picker_dialog.dart';
import 'note_font_picker.dart';

Future<({int? colorValue, double fontSize})?>
showTextSectionsHeaderStyleDialog({
  required BuildContext context,
  required String selectedFont,
  required int? initialColorValue,
  required double initialFontSize,
}) async {
  final theme = Theme.of(context);
  var selectedColor = initialColorValue;
  var fontSize = initialFontSize;
  final applied = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final previewColor = selectedColor == null
            ? theme.colorScheme.onSurface
            : Color(selectedColor!);
        final previewStyle = noteStyleForFont(
          selectedFont,
          base: theme.textTheme.titleMedium?.copyWith(
            color: previewColor,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
          ),
        );
        return MatTransparentAlertDialog(
          title: const Text('Metin bölümleri görünümü'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Başlık rengi'),
                subtitle: Text(
                  selectedColor == null ? 'Otomatik' : 'Özel renk',
                ),
                trailing: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: previewColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                ),
                onTap: () async {
                  final picked = await showDialog<int>(
                    context: dialogContext,
                    builder: (_) => WordColorPickerDialog(
                      selectedColor: previewColor.toARGB32(),
                      allowDefault: true,
                    ),
                  );
                  if (picked == null) return;
                  setDialogState(
                    () => selectedColor = picked == -1 ? null : picked,
                  );
                },
              ),
              Text('Yazı boyutu: ${fontSize.round()} px'),
              Slider(
                min: 12,
                max: 32,
                divisions: 20,
                value: fontSize,
                onChanged: (value) => setDialogState(() => fontSize = value),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('Metin bölümleri', style: previewStyle),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Uygula'),
            ),
          ],
        );
      },
    ),
  );
  if (applied != true) return null;
  return (colorValue: selectedColor, fontSize: fontSize);
}
