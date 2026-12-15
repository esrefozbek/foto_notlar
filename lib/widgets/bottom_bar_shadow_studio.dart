import 'dart:ui' show FontFeature, ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../services/app_background_service.dart';
import '../services/bottom_bar_shadow_controller.dart';
import 'app_background_image_layer.dart';
import 'word_color_picker_dialog.dart';

/// Alt çubuğun gölgesini uygulayan sarmalayıcı.
///
/// Kenar yarıçapı verilen içeriğin arkasına, [BottomBarShadowController]
/// içindeki güncel gölgeyi çizer. Denetleyici dinlendiği için gölge ayarı
/// değiştiğinde açık olan tüm ekranlarda canlı güncellenir.
class BottomBarShadowBox extends StatelessWidget {
  const BottomBarShadowBox({
    super.key,
    required this.borderRadius,
    required this.child,
    this.settings,
    this.duration = const Duration(milliseconds: 220),
  });

  final double borderRadius;
  final Widget child;

  /// Verilmezse uygulama genelindeki gölge kullanılır.
  final BottomBarShadowSettings? settings;

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: BottomBarShadowController.instance,
      builder: (context, _) {
        final resolved =
            settings ?? BottomBarShadowController.instance.settings;
        return AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            boxShadow: resolved.toBoxShadows(
              themeColor: theme.colorScheme.primary,
            ),
          ),
          child: child,
        );
      },
    );
  }
}

/// Alt çubuğu gölgesi, ekran kenarından yüksekliği ve köşe yarıçapıyla
/// birlikte yerleştiren hazır çerçeve.
///
/// [childBuilder] içerik köşe yarıçapını parametre olarak alır; böylece cam
/// yüzeyin kırpması ile gölgenin şekli her zaman aynı yarıçapı kullanır.
/// Alttan boşluk ve yarıçap [BottomBarShadowController] üzerinden canlı
/// değiştiği için tüm ekranlarda anında güncellenir.
class BottomBarShadowFrame extends StatelessWidget {
  const BottomBarShadowFrame({
    super.key,
    required this.childBuilder,
    this.horizontalMargin = 16,
    this.height = 56,
    this.settings,
  });

  final Widget Function(double borderRadius) childBuilder;
  final double horizontalMargin;
  final double height;

  /// Verilmezse uygulama genelindeki ayarlar kullanılır.
  final BottomBarShadowSettings? settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BottomBarShadowController.instance,
      builder: (context, _) {
        final resolved =
            settings ?? BottomBarShadowController.instance.settings;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalMargin,
            0,
            horizontalMargin,
            resolved.bottomMargin,
          ),
          child: SizedBox(
            height: height,
            child: BottomBarShadowBox(
              borderRadius: resolved.borderRadius,
              settings: resolved,
              child: childBuilder(resolved.borderRadius),
            ),
          ),
        );
      },
    );
  }
}

/// Gölge stüdyosu sayfasını açar.
Future<BottomBarShadowSettings?> showBottomBarShadowStudio(
  BuildContext context, {
  BottomBarShadowSettings? initialSettings,
}) {
  return Navigator.of(context).push<BottomBarShadowSettings>(
    MaterialPageRoute(
      builder: (_) => BottomBarShadowStudio(initialSettings: initialSettings),
    ),
  );
}

/// Alt çubuk gölgesinin tüm özelliklerini canlı önizlemeyle düzenleyen sayfa.
class BottomBarShadowStudio extends StatefulWidget {
  const BottomBarShadowStudio({super.key, this.initialSettings});

  final BottomBarShadowSettings? initialSettings;

  @override
  State<BottomBarShadowStudio> createState() => _BottomBarShadowStudioState();
}

class _BottomBarShadowStudioState extends State<BottomBarShadowStudio> {
  late BottomBarShadowSettings _draft;
  String? _backgroundPath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft =
        widget.initialSettings ?? BottomBarShadowController.instance.settings;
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

  Future<void> _pickShadowColor() async {
    final theme = Theme.of(context);
    final selected = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(
        selectedColor:
            _draft.colorValue ?? theme.colorScheme.primary.toARGB32(),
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
    await BottomBarShadowController.instance.save(_draft);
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
            title: const Text('Alt çubuk gölgesi'),
            actions: [
              TextButton.icon(
                onPressed: () =>
                    setState(() => _draft = BottomBarShadowSettings.premium),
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

                final previewHeight = (constraints.maxHeight * 0.38).clamp(
                  170.0,
                  300.0,
                );
                return Column(
                  children: [
                    SizedBox(height: previewHeight, child: preview),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Arka plan yalnızca kendi köşelerinden kırpılır; alt çubuğun
          // gölgesi bu katmanın üstüne taşarak gerçekçi görünür.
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 56),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showCards = constraints.maxHeight > 148;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: showCards
                          ? Column(
                              children: const [
                                Expanded(child: _SampleNoteCard()),
                                SizedBox(height: 8),
                                Expanded(child: _SampleNoteCard(compact: true)),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 12),
                    _SampleBottomBar(settings: _draft),
                  ],
                );
              },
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
            for (final preset in BottomBarShadowSettings.presets)
              ChoiceChip(
                label: Text(preset.label),
                selected: _draft == preset.settings,
                onSelected: (_) => setState(() => _draft = preset.settings),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gölgeyi göster'),
          subtitle: const Text('Kapalıyken alt çubuk zemine yapışık görünür'),
          value: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(enabled: value)),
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
          title: const Text('Gölge rengi'),
          subtitle: Text(
            _draft.colorValue == null
                ? 'Otomatik (tema rengi)'
                : '#${_draft.colorValue!.toRadixString(16).toUpperCase().padLeft(8, '0')}',
          ),
          trailing: const Icon(Icons.palette_outlined),
          onTap: _pickShadowColor,
        ),
        const Divider(height: 24),
        _ShadowSlider(
          label: 'Opaklık',
          valueLabel: '${(_draft.opacity * 100).round()}%',
          value: _draft.opacity,
          min: 0,
          max: 0.8,
          divisions: 32,
          enabled: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(opacity: value)),
        ),
        _ShadowSlider(
          label: 'Bulanıklık',
          valueLabel: '${_draft.blurRadius.round()} px',
          value: _draft.blurRadius,
          min: 0,
          max: 64,
          divisions: 64,
          enabled: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(blurRadius: value)),
        ),
        _ShadowSlider(
          label: 'Yayılma',
          valueLabel: '${_draft.spreadRadius.round()} px',
          value: _draft.spreadRadius,
          min: -20,
          max: 20,
          divisions: 40,
          enabled: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(spreadRadius: value)),
        ),
        _ShadowSlider(
          label: 'Alt çubuk yüksekliği',
          valueLabel: '${_draft.barHeight.round()} px',
          value: _draft.barHeight,
          min: 52,
          max: 88,
          divisions: 36,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(barHeight: value)),
        ),
        _ShadowSlider(
          label: 'Köşe yuvarlaklığı',
          valueLabel: '${_draft.borderRadius.round()} px',
          value: _draft.borderRadius,
          min: 0,
          max: 40,
          divisions: 40,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(borderRadius: value)),
        ),
        _ShadowSlider(
          label: 'Ekran altından boşluk',
          valueLabel: '${_draft.bottomMargin.round()} px',
          value: _draft.bottomMargin,
          min: 0,
          max: 40,
          divisions: 40,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(bottomMargin: value)),
        ),
        _ShadowSlider(
          label: 'Dikey kayma',
          valueLabel: '${_draft.offsetY.round()} px',
          value: _draft.offsetY,
          min: -64,
          max: 64,
          divisions: 128,
          enabled: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(offsetY: value)),
        ),
        _ShadowSlider(
          label: 'Yatay kayma',
          valueLabel: '${_draft.offsetX.round()} px',
          value: _draft.offsetX,
          min: -24,
          max: 24,
          divisions: 48,
          enabled: _draft.enabled,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(offsetX: value)),
        ),
        const SizedBox(height: 8),
        Text(
          'Gölge iki katmanlı üretilir: çubuğu zeminden ayıran ana katman ve '
          'kenarları yumuşatan geniş ortam katmanı.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ShadowSlider extends StatelessWidget {
  const _ShadowSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final bool enabled;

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
                child: Text(
                  valueLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: valueLabel,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

/// Önizlemede kullanılan örnek not kartı.
class _SampleNoteCard extends StatelessWidget {
  const _SampleNoteCard({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Önizleme alanı darsa içerik küçülür; taşma olmaz.
        final tiny = constraints.maxHeight < 52;
        final iconSize = tiny ? 20.0 : (compact ? 30.0 : 38.0);
        final padding = tiny ? 8.0 : (compact ? 10.0 : 14.0);
        final lineHeight = tiny ? 5.0 : (compact ? 7.0 : 9.0);
        final subLineHeight = tiny ? 4.0 : (compact ? 6.0 : 7.0);
        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              Container(
                width: iconSize,
                height: iconSize,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.photo_outlined,
                  size: iconSize * 0.52,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: lineHeight,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    SizedBox(height: tiny ? 3 : 6),
                    FractionallySizedBox(
                      widthFactor: 0.6,
                      child: Container(
                        height: subLineHeight,
                        decoration: BoxDecoration(
                          color: scheme.onSurface.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Önizlemedeki örnek alt çubuk: gerçek alt çubukla aynı gölgeyi kullanır.
class _SampleBottomBar extends StatelessWidget {
  const _SampleBottomBar({required this.settings});

  final BottomBarShadowSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BottomBarShadowBox(
      borderRadius: settings.borderRadius,
      settings: settings,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(settings.borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            height: settings.barHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: scheme.surface.withValues(alpha: 0.62),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.search_rounded,
                    color: scheme.primary,
                    size: 22,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.swap_vert_rounded,
                  color: scheme.onSurface.withValues(alpha: 0.8),
                  size: 22,
                ),
                const SizedBox(width: 18),
                Icon(
                  Icons.grid_view_rounded,
                  color: scheme.onSurface.withValues(alpha: 0.8),
                  size: 22,
                ),
                const SizedBox(width: 18),
                Icon(Icons.menu_rounded, color: scheme.onSurface, size: 26),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
