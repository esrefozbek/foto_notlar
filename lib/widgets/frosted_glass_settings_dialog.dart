import 'package:material_ui/material_ui.dart';

import '../services/glass_settings_controller.dart';
import 'mat_transparent.dart';

/// Tüm buzlu cam yüzeylerin saydamlığını ayarlayan pencere.
///
/// Menüden tek bir kısayol ile açılır; slider'lar doğrudan menüyü
/// kalabalıklaştırmaz.
class FrostedGlassSettingsDialog extends StatelessWidget {
  const FrostedGlassSettingsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.2),
      builder: (_) => const FrostedGlassSettingsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = GlassSettingsController.instance;
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => MatTransparentAlertDialog(
        title: Row(
          children: [
            Icon(Icons.blur_on_rounded, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            const Expanded(child: Text('Frosted glass')),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buzlu cam yüzeylerin saydamlığını tek yerden ayarlayın. '
                  'Değerler otomatik kaydedilir.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                _GlassOpacitySlider(
                  label: 'Menü (çekmece)',
                  icon: Icons.menu_rounded,
                  value: controller.drawerOpacity,
                  onChanged: controller.setDrawerOpacity,
                ),
                _GlassOpacitySlider(
                  label: 'Alt menüler',
                  icon: Icons.vertical_align_bottom_rounded,
                  value: controller.sheetOpacity,
                  onChanged: controller.setSheetOpacity,
                ),
                _GlassOpacitySlider(
                  label: 'Diyalog ve pencereler',
                  icon: Icons.crop_square_rounded,
                  value: controller.dialogOpacity,
                  onChanged: controller.setDialogOpacity,
                ),
                _GlassOpacitySlider(
                  label: 'Cam paneller ve kartlar',
                  icon: Icons.dashboard_customize_outlined,
                  value: controller.panelOpacity,
                  onChanged: controller.setPanelOpacity,
                ),
                const SizedBox(height: 8),
                Text(
                  'İpucu: %100 tamamen opak, %10 en saydam değerdir.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: controller.reset, child: const Text('Sıfırla')),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }
}

class _GlassOpacitySlider extends StatelessWidget {
  const _GlassOpacitySlider({
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                '${(value * 100).round()}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            value: value,
            min: GlassSettingsController.minOpacity,
            max: GlassSettingsController.maxOpacity,
            divisions: 18,
            activeColor: theme.colorScheme.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
