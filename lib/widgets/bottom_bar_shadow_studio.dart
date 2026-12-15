import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../services/app_background_service.dart';
import '../services/bottom_bar_shadow_controller.dart';
import '../services/photo_shadow_controller.dart';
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
            // Köşeler ayrı ayarlandığında bunlar; aksi hâlde toptan değer.
            borderRadius: resolved.perCorner
                ? resolved.effectiveBorderRadius
                : BorderRadius.circular(borderRadius),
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
    this.height,
    this.settings,
  });

  /// İçerik, çubukla birebir aynı köşeleri kullanabilsin diye
  /// [BorderRadius] alır (köşeler ayrı ayarlanabiliyor).
  final Widget Function(BorderRadius borderRadius) childBuilder;
  final double horizontalMargin;

  /// Verilmezse [BottomBarShadowSettings.barHeight] kullanılır.
  final double? height;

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
            height: height ?? resolved.barHeight,
            child: BottomBarShadowBox(
              borderRadius: resolved.borderRadius,
              settings: resolved,
              child: childBuilder(resolved.effectiveBorderRadius),
            ),
          ),
        );
      },
    );
  }
}

/// Fotoğraf kartlarının gölgesini ve köşe yarıçapını uygulayan çerçeve.
///
/// [childBuilder] köşe yarıçapını parametre olarak alır; böylece görselin
/// kırpması, kenar ışığı ve gölge her zaman aynı yarıçapı kullanır. Ayar
/// değiştiğinde açık olan tüm notlar canlı güncellenir.
class PhotoShadowFrame extends StatelessWidget {
  const PhotoShadowFrame({
    super.key,
    required this.childBuilder,
    this.settings,
  });

  /// İçerik, gölgeyle birebir aynı köşeleri kullanabilsin diye
  /// [BorderRadius] alır (köşeler ayrı ayarlanabiliyor).
  final Widget Function(BorderRadius radius) childBuilder;

  /// Verilmezse fotoğraflar için kaydedilmiş ayar kullanılır.
  final BottomBarShadowSettings? settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: PhotoShadowController.instance,
      builder: (context, _) {
        final resolved = settings ?? PhotoShadowController.instance.settings;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: resolved.effectiveBorderRadius,
            boxShadow: resolved.toBoxShadows(
              themeColor: theme.colorScheme.primary,
            ),
          ),
          child: childBuilder(resolved.effectiveBorderRadius),
        );
      },
    );
  }
}

/// Gölge stüdyosunun hangi yüzeyi düzenlediğini belirtir.
enum ShadowStudioTarget {
  /// Ekranın altındaki çubuk (yükseklik, alttan boşluk, köşe).
  bottomBar,

  /// Not içindeki fotoğraf kartları (yalnızca gölge ve köşe).
  photoCard,
}

/// Gölge stüdyosu sayfasını açar.
Future<BottomBarShadowSettings?> showShadowStudio(
  BuildContext context, {
  required ShadowStudioTarget target,
  BottomBarShadowSettings? initialSettings,
}) {
  return Navigator.of(context).push<BottomBarShadowSettings>(
    MaterialPageRoute(
      builder: (_) =>
          ShadowStudioPage(target: target, initialSettings: initialSettings),
    ),
  );
}

/// Alt çubuk gölgesi stüdyosunu açar (kısa yol).
Future<BottomBarShadowSettings?> showBottomBarShadowStudio(
  BuildContext context, {
  BottomBarShadowSettings? initialSettings,
}) {
  return showShadowStudio(
    context,
    target: ShadowStudioTarget.bottomBar,
    initialSettings: initialSettings,
  );
}

/// Seçilen yüzeyin gölgesini canlı önizlemeyle düzenleyen sayfa.
class ShadowStudioPage extends StatefulWidget {
  const ShadowStudioPage({
    super.key,
    this.target = ShadowStudioTarget.bottomBar,
    this.initialSettings,
  });

  final ShadowStudioTarget target;
  final BottomBarShadowSettings? initialSettings;

  @override
  State<ShadowStudioPage> createState() => _ShadowStudioPageState();
}

class _ShadowStudioPageState extends State<ShadowStudioPage> {
  late BottomBarShadowSettings _draft;
  String? _backgroundPath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();
  bool _saving = false;

  bool get _isBar => widget.target == ShadowStudioTarget.bottomBar;

  ShadowSettingsStore get _store => _isBar
      ? BottomBarShadowController.instance
      : PhotoShadowController.instance;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialSettings ?? _store.settings;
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
    await _store.save(_draft);
    if (!mounted) return;
    Navigator.of(context).pop(_draft);
  }

  /// Hazır stili uygularken çubuk geometrisini (yükseklik, yarıçap, alttan
  /// boşluk, ayrı köşeler) korur; stil yalnızca gölge özelliklerini değiştirir.
  void _applyPreset(BottomBarShadowSettings preset) {
    setState(() => _draft = _draft.withShadowOf(preset));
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
            title: Text(_isBar ? 'Alt çubuk gölgesi' : 'Fotoğraf gölgesi'),
            actions: [
              TextButton.icon(
                onPressed: () => setState(
                  () => _draft = _isBar
                      ? BottomBarShadowSettings.premium
                      : BottomBarShadowSettings.photoDefault,
                ),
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

                final previewHeight = _isBar
                    ? math.max<double>(
                        (constraints.maxHeight * 0.38)
                            .clamp(170.0, 300.0)
                            .toDouble(),
                        44 + _draft.barHeight + _draft.bottomMargin,
                      )
                    : (constraints.maxHeight * 0.42)
                          .clamp(200.0, 340.0)
                          .toDouble();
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
          if (_isBar)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 28, 16, 8 + _draft.bottomMargin),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Çubuk + boşluk için yer kalmıyorsa kartlar gizlenir.
                  final showCards =
                      constraints.maxHeight > _draft.barHeight + 8 + 60;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: showCards
                            ? Column(
                                children: const [
                                  Expanded(child: _SampleNoteCard()),
                                  SizedBox(height: 8),
                                  Expanded(
                                    child: _SampleNoteCard(compact: true),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 8),
                      _SampleBottomBar(settings: _draft),
                    ],
                  );
                },
              ),
            )
          else
            _buildPhotoPreview(context),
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

  /// Fotoğraf hedefinde gölgenin kartın arkasında nasıl durduğunu gösterir.
  Widget _buildPhotoPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = math
              .min(
                math.min(
                  constraints.maxWidth * 0.5,
                  constraints.maxHeight * 0.68,
                ),
                190.0,
              )
              .clamp(90.0, 190.0)
              .toDouble();
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    borderRadius: _draft.effectiveBorderRadius,
                    boxShadow: _draft.toBoxShadows(themeColor: scheme.primary),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        scheme.primary.withValues(alpha: 0.62),
                        scheme.tertiary.withValues(alpha: 0.48),
                      ],
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: _draft.effectiveBorderRadius,
                    child: Icon(
                      Icons.photo_outlined,
                      size: size * 0.32,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Örnek görsel • gölge px olarak birebir',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        },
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
                selected: _draft.hasSameShadow(preset.settings),
                onSelected: (_) => _applyPreset(preset.settings),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (!_isBar)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  // Yalnızca gölge özellikleri kopyalanır; fotoğrafın köşe
                  // yarıçapı ve çubuk geometrisi olduğu gibi kalır.
                  _draft = _draft.withShadowOf(
                    BottomBarShadowController.instance.settings,
                  );
                }),
                icon: const Icon(Icons.content_copy_rounded, size: 18),
                label: const Text('Alt çubuğun gölgesini kopyala'),
              ),
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gölgeyi göster'),
          subtitle: Text(
            _isBar
                ? 'Kapalıyken alt çubuk zemine yapışık görünür'
                : 'Kapalıyken fotoğraflar düz durur',
          ),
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
        if (_isBar)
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
          label: _draft.perCorner
              ? 'Köşe yuvarlaklığı (tümü)'
              : 'Köşe yuvarlaklığı',
          valueLabel: '${_draft.borderRadius.round()} px',
          value: _draft.borderRadius,
          min: 0,
          max: _isBar ? 40 : 32,
          divisions: _isBar ? 40 : 32,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(borderRadius: value)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Her köşe ayrı'),
          subtitle: Text(
            _draft.perCorner
                ? 'Dört köşe bağımsız; üstteki kaydırıcı hepsini birden değiştirir.'
                : 'Kapalıyken tek kaydırıcı dört köşeyi birlikte ayarlar.',
          ),
          value: _draft.perCorner,
          onChanged: (value) =>
              setState(() => _draft = _draft.copyWith(perCorner: value)),
        ),
        if (_draft.perCorner)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              children: [
                _CornerSlider(
                  label: 'Sol üst',
                  icon: Icons.north_west_rounded,
                  value: _draft.cornerTopLeft,
                  max: _isBar ? 40 : 32,
                  onChanged: (value) => setState(
                    () => _draft = _draft.copyWith(cornerTopLeft: value),
                  ),
                ),
                _CornerSlider(
                  label: 'Sağ üst',
                  icon: Icons.north_east_rounded,
                  value: _draft.cornerTopRight,
                  max: _isBar ? 40 : 32,
                  onChanged: (value) => setState(
                    () => _draft = _draft.copyWith(cornerTopRight: value),
                  ),
                ),
                _CornerSlider(
                  label: 'Sol alt',
                  icon: Icons.south_west_rounded,
                  value: _draft.cornerBottomLeft,
                  max: _isBar ? 40 : 32,
                  onChanged: (value) => setState(
                    () => _draft = _draft.copyWith(cornerBottomLeft: value),
                  ),
                ),
                _CornerSlider(
                  label: 'Sağ alt',
                  icon: Icons.south_east_rounded,
                  value: _draft.cornerBottomRight,
                  max: _isBar ? 40 : 32,
                  onChanged: (value) => setState(
                    () => _draft = _draft.copyWith(cornerBottomRight: value),
                  ),
                ),
              ],
            ),
          ),
        if (_isBar)
          _ShadowSlider(
            label: 'Ekran altından boşluk',
            valueLabel: '${_draft.bottomMargin.round()} px',
            value: _draft.bottomMargin,
            min: 0,
            max: 64,
            divisions: 64,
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
          _isBar
              ? 'Gölge iki katmanlı üretilir: çubuğu zeminden ayıran ana katman '
                    've kenarları yumuşatan geniş ortam katmanı.'
              : 'Gölge değerleri piksel cinsindendir; küçük görsellerde daha '
                    'baskın görünür. Bu ayar tüm notlardaki fotoğraflara uygulanır.',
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

class _CornerSlider extends StatelessWidget {
  const _CornerSlider({
    required this.label,
    required this.icon,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
              Text(label, style: theme.textTheme.bodySmall),
              const Spacer(),
              Text(
                '${value.round()} px',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              value: value.clamp(0.0, max),
              min: 0,
              max: max,
              divisions: max.round(),
              label: '${value.round()} px',
              onChanged: onChanged,
            ),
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
        borderRadius: settings.effectiveBorderRadius,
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
