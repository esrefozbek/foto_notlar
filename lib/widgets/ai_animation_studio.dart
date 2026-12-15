import 'package:material_ui/material_ui.dart';

import '../services/ai_animation_controller.dart';
import '../services/app_background_service.dart';
import 'ai_glow_border.dart';
import 'app_background_image_layer.dart';
import 'word_color_picker_dialog.dart';

/// AI animasyon stüdyosunu açar.
Future<AiAnimationSettings?> showAiAnimationStudio(BuildContext context) {
  return Navigator.of(context).push<AiAnimationSettings>(
    MaterialPageRoute(builder: (_) => const AiAnimationStudio()),
  );
}

/// AI bir öğe üzerinde çalışırken görünen animasyonun stilini, hızını ve
/// rengini canlı önizlemeyle düzenleyen sayfa.
class AiAnimationStudio extends StatefulWidget {
  const AiAnimationStudio({super.key, this.initialSettings});

  final AiAnimationSettings? initialSettings;

  @override
  State<AiAnimationStudio> createState() => _AiAnimationStudioState();
}

class _AiAnimationStudioState extends State<AiAnimationStudio> {
  late AiAnimationSettings _draft;
  String? _backgroundPath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialSettings ?? AiAnimationController.instance.settings;
    _loadBackground();
  }

  Future<void> _loadBackground() async {
    final path = await AppBackgroundService.loadHomePath();
    final settings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );
    if (!mounted) return;
    setState(() {
      _backgroundPath = path;
      _backgroundSettings = settings;
    });
  }

  Future<void> _pickColor() async {
    final scheme = Theme.of(context).colorScheme;
    final selected = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(
        selectedColor: _draft.colorValue ?? scheme.primary.toARGB32(),
        allowDefault: true,
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _draft = selected < 0
          ? _draft.copyWith(clearColor: true)
          : _draft.copyWith(colorValue: selected);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await AiAnimationController.instance.save(_draft);
    if (!mounted) return;
    Navigator.of(context).pop(_draft);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backgroundColor = theme.scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: backgroundColor),
        if (_backgroundPath != null)
          AppBackgroundImageLayer(
            path: _backgroundPath!,
            settings: _backgroundSettings,
          ),
        Scaffold(
          backgroundColor: _backgroundPath == null
              ? backgroundColor
              : Colors.transparent,
          appBar: AppBar(
            backgroundColor: _backgroundPath == null
                ? null
                : Colors.transparent,
            title: const Text('AI animasyonu'),
            actions: [
              TextButton.icon(
                onPressed: () =>
                    setState(() => _draft = AiAnimationSettings.balanced),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Sıfırla'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final preview = _buildPreview(context);
                final controls = _buildControls(context);

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: preview,
                        ),
                      ),
                      SizedBox(
                        width: 420,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 16),
                          child: controls,
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  children: [
                    SizedBox(
                      height: (constraints.maxHeight * 0.40)
                          .clamp(210.0, 300.0)
                          .toDouble(),
                      child: preview,
                    ),
                    const SizedBox(height: 4),
                    Expanded(child: controls),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Vazgeç'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: const Text('Kaydet ve uygula'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Canlı önizleme ───────────────────────────────────────────────────────
  Widget _buildPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                ),
                if (_backgroundPath != null)
                  AppBackgroundImageLayer(
                    path: _backgroundPath!,
                    settings: _backgroundSettings,
                  ),
              ],
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 250),
                child: AiGlowBorder(
                  busy: true,
                  borderRadius: 18,
                  settings: _draft,
                  child: const _SampleCard(),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Canlı önizleme',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Ayarlar ──────────────────────────────────────────────────────────────
  Widget _buildControls(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveColor = _draft.colorValue == null
        ? scheme.primary
        : Color(_draft.colorValue!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          'Hazır stiller',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in AiAnimationSettings.presets)
              ChoiceChip(
                label: Text(preset.label),
                selected: _draft.hasSameLook(preset.settings),
                onSelected: (_) => setState(() => _draft = preset.settings),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Animasyon stili',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in _styleOptions)
              ChoiceChip(
                avatar: Icon(entry.icon, size: 18),
                label: Text(entry.label),
                selected: _draft.style == entry.style,
                onSelected: (_) => setState(
                  () => _draft = _draft.copyWith(style: entry.style),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _AnimSlider(
          label: 'Hız',
          valueLabel: '${_draft.speed.toStringAsFixed(1)}×',
          value: _draft.speed,
          min: 0.4,
          max: 2.0,
          divisions: 16,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(speed: value)),
        ),
        _AnimSlider(
          label: 'Parlaklık',
          valueLabel: '${(_draft.intensity * 100).round()}%',
          value: _draft.intensity,
          min: 0.2,
          max: 1.0,
          divisions: 16,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(intensity: value)),
        ),
        _AnimSlider(
          label: 'Kenar kalınlığı',
          valueLabel: '${_draft.strokeWidth.toStringAsFixed(1)} px',
          value: _draft.strokeWidth,
          min: 1.0,
          max: 4.0,
          divisions: 15,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(strokeWidth: value)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: effectiveColor,
              border: Border.all(color: scheme.outlineVariant),
            ),
          ),
          title: const Text('Işık rengi'),
          subtitle: Text(
            _draft.colorValue == null
                ? 'Otomatik (tema rengi)'
                : '#${_draft.colorValue!.toRadixString(16).toUpperCase().padLeft(8, '0')}',
          ),
          trailing: const Icon(Icons.palette_outlined),
          onTap: _pickColor,
        ),
        const Divider(height: 24),
        Text(
          _styleDescription(_draft.style),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  static const List<({AiAnimationStyle style, String label, IconData icon})>
  _styleOptions = [
    (
      style: AiAnimationStyle.edgeLight,
      label: 'Kenar ışığı',
      icon: Icons.auto_awesome_outlined,
    ),
    (
      style: AiAnimationStyle.shimmer,
      label: 'Parıltı',
      icon: Icons.gradient_outlined,
    ),
    (style: AiAnimationStyle.pulse, label: 'Nabız', icon: Icons.waves_rounded),
  ];

  String _styleDescription(AiAnimationStyle style) => switch (style) {
    AiAnimationStyle.edgeLight =>
      'Kartın kenarı boyunca kuyruklu bir ışık döner. Analiz sürerken en '
          'belirgin görünen stildir.',
    AiAnimationStyle.shimmer =>
      'Kartın üzerinden soldan sağa bir parıltı geçer. Fotoğraflarda daha '
          'yumuşak durur; küçük görsellerde de okunur.',
    AiAnimationStyle.pulse =>
      'Kenar nefes alır gibi parlayıp söner. Sakin bir "çalışıyor" hissi '
          'verir, dikkat dağıtmaz.',
  };
}

/// Önizlemede kullanılan örnek not kartı.
class _SampleCard extends StatelessWidget {
  const _SampleCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 132,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.photo_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  height: 9,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.30),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SampleLine(widthFactor: 1, scheme: scheme),
          const SizedBox(height: 7),
          _SampleLine(widthFactor: 0.82, scheme: scheme),
          const SizedBox(height: 7),
          _SampleLine(widthFactor: 0.55, scheme: scheme),
        ],
      ),
    );
  }
}

class _SampleLine extends StatelessWidget {
  const _SampleLine({required this.widthFactor, required this.scheme});

  final double widthFactor;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: 7,
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _AnimSlider extends StatelessWidget {
  const _AnimSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: theme.textTheme.bodyMedium),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(valueLabel, style: theme.textTheme.labelMedium),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: valueLabel,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
