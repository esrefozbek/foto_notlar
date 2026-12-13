import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';
import '../../../../widgets/word_color_picker_dialog.dart';

Future<(double, double, int?)?> showNoteBottomBarSettingsDialog({
  required BuildContext context,
  required double initialOpacity,
  required double initialShadow,
  required int? initialColorValue,
}) {
  var opacity = initialOpacity;
  var shadow = initialShadow;
  var colorValue = initialColorValue;
  return showDialog<(double, double, int?)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => MatTransparentAlertDialog(
        title: const Text('Bu notun alt çubuğu'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final selected = await showDialog<int>(
                    context: context,
                    builder: (_) => WordColorPickerDialog(
                      selectedColor:
                          colorValue ?? Theme.of(context).cardColor.toARGB32(),
                      allowDefault: true,
                    ),
                  );
                  if (selected != null) {
                    setDialogState(
                      () => colorValue = selected < 0 ? null : selected,
                    );
                  }
                },
                icon: Icon(
                  Icons.circle,
                  color: colorValue == null
                      ? Theme.of(context).cardColor
                      : Color(colorValue!),
                ),
                label: const Text('Renk seç'),
              ),
              Text('Opaklık: ${(opacity * 100).round()}%'),
              Slider(
                value: opacity,
                min: 0.15,
                max: 1,
                divisions: 17,
                onChanged: (value) => setDialogState(() => opacity = value),
              ),
              Text('Gölge: ${(shadow * 100).round()}%'),
              Slider(
                value: shadow,
                min: 0,
                max: 0.5,
                divisions: 10,
                onChanged: (value) => setDialogState(() => shadow = value),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, (opacity, shadow, colorValue)),
            child: const Text('Uygula'),
          ),
        ],
      ),
    ),
  );
}

Future<(double, String, String)?> showNoteBackgroundAppearanceDialog({
  required BuildContext context,
  required String? previewPath,
  required double initialOpacity,
  required String initialFit,
  required String initialAlignment,
}) {
  var opacity = initialOpacity;
  var fit = initialFit;
  var alignment = initialAlignment;
  return showDialog<(double, String, String)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => MatTransparentAlertDialog(
        title: const Text('Bu notun arka plan görünümü'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 130,
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: previewPath == null
                        ? const Center(
                            child: Icon(Icons.wallpaper_outlined, size: 36),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Opacity(
                              opacity: opacity,
                              child: NoteFileImage(
                                path: previewPath,
                                fit: switch (fit) {
                                  'contain' => BoxFit.contain,
                                  'fill' => BoxFit.fill,
                                  _ => BoxFit.cover,
                                },
                                alignment: switch (alignment) {
                                  'top' => Alignment.topCenter,
                                  'bottom' => Alignment.bottomCenter,
                                  _ => Alignment.center,
                                },
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Görsel opaklığı: ${(opacity * 100).round()}%'),
                Slider(
                  value: opacity,
                  min: 0,
                  max: 1,
                  divisions: 20,
                  label: '${(opacity * 100).round()}%',
                  onChanged: (value) => setDialogState(() => opacity = value),
                ),
                const Text('Yerleşim'),
                DropdownButton<String>(
                  value: fit,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'cover',
                      child: Text('Ekranı kapla, gerekirse kırp'),
                    ),
                    DropdownMenuItem(
                      value: 'contain',
                      child: Text('Tamamını göster, ortala'),
                    ),
                    DropdownMenuItem(
                      value: 'fill',
                      child: Text('Ekrana yay, esnet'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => fit = value);
                  },
                ),
                const Text('Dikey konum'),
                DropdownButton<String>(
                  value: alignment,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'top', child: Text('Üst')),
                    DropdownMenuItem(value: 'center', child: Text('Orta')),
                    DropdownMenuItem(value: 'bottom', child: Text('Alt')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => alignment = value);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, (opacity, fit, alignment)),
            child: const Text('Uygula'),
          ),
        ],
      ),
    ),
  );
}
