import 'package:material_ui/material_ui.dart';

import '../services/app_theme_controller.dart';
import 'mat_transparent.dart';
import 'word_color_picker_dialog.dart';

class AppThemeSettingsDialog extends StatefulWidget {
  const AppThemeSettingsDialog({super.key});

  @override
  State<AppThemeSettingsDialog> createState() => _AppThemeSettingsDialogState();
}

class _AppThemeSettingsDialogState extends State<AppThemeSettingsDialog> {
  final _controller = AppThemeController.instance;
  bool _isSaving = false;

  Future<void> _runChange(Future<void> Function() change) async {
    setState(() => _isSaving = true);
    try {
      await change();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Tema kaydedilemedi: $error')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _chooseColor(AppColorRole role) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => WordColorPickerDialog(
        selectedColor: _controller.palette.colorFor(role).toARGB32(),
      ),
    );
    if (selected == null) return;
    await _runChange(() => _controller.setColor(role, Color(selected)));
  }

  @override
  Widget build(BuildContext context) {
    final palette = _controller.palette;
    return MatTransparentAlertDialog(
      title: const Text('Uygulama renkleri'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hazır temalar'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in AppThemePalette.presets)
                    ChoiceChip(
                      label: Text(preset.name),
                      selected:
                          palette.name == preset.name &&
                          preset.toMap().entries.every(
                            (entry) =>
                                palette.toMap()[entry.key] == entry.value,
                          ),
                      avatar: CircleAvatar(
                        backgroundColor: preset.primary,
                        radius: 8,
                      ),
                      onSelected: _isSaving
                          ? null
                          : (_) => _runChange(
                              () => _controller.applyPreset(preset),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('Alan renkleri'),
              const SizedBox(height: 4),
              for (final role in AppColorRole.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(role.label),
                  trailing: InkWell(
                    onTap: _isSaving ? null : () => _chooseColor(role),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: palette.colorFor(role),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                  ),
                ),
              if (_isSaving) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => _runChange(_controller.reset),
          child: const Text('Varsayılana dön'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}
