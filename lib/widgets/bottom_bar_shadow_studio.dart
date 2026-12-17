import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../services/app_background_service.dart';
import '../services/bottom_bar_shadow_controller.dart';
import '../services/media_list_card_shadow_controller.dart';
import '../services/photo_shadow_controller.dart';
import 'app_background_image_layer.dart';
import 'note_file_image.dart';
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
    this.isVideo = false,
    this.controller,
  });

  /// İçerik, gölgeyle birebir aynı köşeleri kullanabilsin diye
  /// [BorderRadius] alır (köşeler ayrı ayarlanabiliyor).
  final Widget Function(BorderRadius radius) childBuilder;

  /// Verilmezse [controller] (ya da türüne göre fotoğraf/video denetleyicisi)
  /// kullanılır.
  final BottomBarShadowSettings? settings;
  final bool isVideo;

  /// Gölge ayarını dinlenecek özel depo; liste kartı gibi bağımsız
  /// yüzeyler kendi denetleyicilerini verir.
  final ShadowSettingsStore? controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedController =
        controller ??
        (isVideo
            ? VideoShadowController.instance
            : PhotoShadowController.instance);
    return ListenableBuilder(
      listenable: resolvedController,
      builder: (context, _) {
        final resolved = settings ?? resolvedController.settings;
        // Fotoğraf kartları küçük yüzeylerdir; kayıtlı uç değerler bile
        // dev bir lekeye dönüşmesin diye ortak sınırlara çekilir.
        final capped = PhotoShadowLimits.clamp(resolved);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: capped.effectiveBorderRadius,
            boxShadow: capped.toBoxShadows(
              themeColor: theme.colorScheme.primary,
            ),
          ),
          child: childBuilder(capped.effectiveBorderRadius),
        );
      },
    );
  }
}

/// Köşe yuvarlaklığı denetimleri: tek kaydırıcı, "Daire yap" kısayolu ve
/// istenirse dört köşenin ayrı kaydırıcıları.
///
/// Aynı denetimler hem gölge stüdyosunda hem de fotoğraf görünümü sayfasında
/// kullanılır; böylece davranış ve sınırlar tek yerde kalır. [maxRadius]
/// fotoğraf kartlarında 256 (kare fotoğrafta tam daire), alt çubukta 40'tır.
class CornerControls extends StatelessWidget {
  const CornerControls({
    super.key,
    required this.value,
    required this.onChanged,
    required this.maxRadius,
    this.enabled = true,
  });

  final BottomBarShadowSettings value;
  final ValueChanged<BottomBarShadowSettings> onChanged;
  final double maxRadius;
  final bool enabled;

  /// 40 px üstündeki sınırlar fotoğraf kartlarına aittir; tam daire olabilir.
  bool get _canBeCircle => maxRadius > 40;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = value.borderRadius.clamp(0.0, maxRadius).toDouble();
    final atMax = radius >= maxRadius;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ShadowSlider(
          label: value.perCorner
              ? 'Köşe yuvarlaklığı (tümü)'
              : 'Köşe yuvarlaklığı',
          valueLabel: _canBeCircle && atMax ? 'Daire' : '${radius.round()} px',
          value: radius,
          min: 0,
          max: maxRadius,
          divisions: maxRadius.round(),
          enabled: enabled,
          onChanged: (next) => onChanged(value.copyWith(borderRadius: next)),
        ),
        if (_canBeCircle)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: !enabled || atMax
                  ? null
                  : () => onChanged(value.copyWith(borderRadius: maxRadius)),
              icon: const Icon(Icons.circle_outlined, size: 16),
              label: const Text('Daire yap'),
            ),
          ),
        // Cam panelin süslemeli kapsayıcısı ListTile'ın mürekkep efektini
        // gizlemesin diye kendi saydam Material'ı verilir.
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Her köşe ayrı'),
            subtitle: Text(
              value.perCorner
                  ? 'Dört köşe bağımsız; üstteki kaydırıcı hepsini birden değiştirir.'
                  : 'Kapalıyken tek kaydırıcı dört köşeyi birlikte ayarlar.',
            ),
            value: value.perCorner,
            onChanged: enabled
                ? (next) => onChanged(value.copyWith(perCorner: next))
                : null,
          ),
        ),
        if (value.perCorner)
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
                  value: value.cornerTopLeft.clamp(0.0, maxRadius),
                  max: maxRadius,
                  onChanged: (next) =>
                      onChanged(value.copyWith(cornerTopLeft: next)),
                ),
                _CornerSlider(
                  label: 'Sağ üst',
                  icon: Icons.north_east_rounded,
                  value: value.cornerTopRight.clamp(0.0, maxRadius),
                  max: maxRadius,
                  onChanged: (next) =>
                      onChanged(value.copyWith(cornerTopRight: next)),
                ),
                _CornerSlider(
                  label: 'Sol alt',
                  icon: Icons.south_west_rounded,
                  value: value.cornerBottomLeft.clamp(0.0, maxRadius),
                  max: maxRadius,
                  onChanged: (next) =>
                      onChanged(value.copyWith(cornerBottomLeft: next)),
                ),
                _CornerSlider(
                  label: 'Sağ alt',
                  icon: Icons.south_east_rounded,
                  value: value.cornerBottomRight.clamp(0.0, maxRadius),
                  max: maxRadius,
                  onChanged: (next) =>
                      onChanged(value.copyWith(cornerBottomRight: next)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Stüdyo ve görünüm sayfalarındaki bölüm başlığı (Köşe, Gölge, Boyut…).
class StudioSectionHeader extends StatelessWidget {
  const StudioSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Gölge stüdyosunun hangi yüzeyi düzenlediğini belirtir.
enum ShadowStudioTarget {
  /// Ekranın altındaki çubuk (yükseklik, alttan boşluk, köşe).
  bottomBar,

  /// Not içindeki fotoğraf kartları (yalnızca gölge ve köşe).
  photoCard,

  /// Not içindeki video kartları (yalnızca gölge ve köşe).
  videoCard,

  /// Liste düzenindeki fotoğraf satırları (kart düzeninden bağımsız).
  photoListCard,

  /// Liste düzenindeki video satırları (kart düzeninden bağımsız).
  videoListCard,
}

/// Gölge stüdyosu sayfasını açar.
Future<BottomBarShadowSettings?> showShadowStudio(
  BuildContext context, {
  required ShadowStudioTarget target,
  BottomBarShadowSettings? initialSettings,
  List<String> sampleImagePaths = const [],
  bool persistOnSave = true,
  String? titleOverride,
}) {
  return Navigator.of(context).push<BottomBarShadowSettings>(
    MaterialPageRoute(
      builder: (_) => ShadowStudioPage(
        target: target,
        initialSettings: initialSettings,
        sampleImagePaths: sampleImagePaths,
        persistOnSave: persistOnSave,
        titleOverride: titleOverride,
      ),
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
    this.sampleImagePaths = const [],
    this.persistOnSave = true,
    this.titleOverride,
  });

  final ShadowStudioTarget target;
  final BottomBarShadowSettings? initialSettings;

  /// false ise "Kaydet ve uygula" denetleyiciye yazmaz; sonucu yalnızca
  /// çağıran sayfaya döndürür. Fotoğraf görünümü sayfası gibi taslağı
  /// kendi "Uygula" düğmesiyle kaydeden yerler için kullanılır.
  final bool persistOnSave;

  /// Başlık, hedefin varsayılan adını geçersiz kılmak için (ör. "Tümü").
  final String? titleOverride;

  /// Fotoğraf hedefindeki canlı önizlemede gösterilecek not fotoğrafları.
  /// İlk fotoğraf açılışta görünür; birden fazlaysa yatay kaydırmayla
  /// diğerlerine geçilir.
  final List<String> sampleImagePaths;

  @override
  State<ShadowStudioPage> createState() => _ShadowStudioPageState();
}

class _ShadowStudioPageState extends State<ShadowStudioPage> {
  late BottomBarShadowSettings _draft;
  late final List<String> _sampleImages;
  final PageController _previewController = PageController();
  int _previewPage = 0;
  String? _backgroundPath = AppBackgroundService.cachedHomePath;
  BackgroundDisplaySettings _backgroundSettings =
      AppBackgroundService.cachedHomeDisplaySettings ??
      const BackgroundDisplaySettings();
  bool _saving = false;

  bool get _isBar => widget.target == ShadowStudioTarget.bottomBar;
  bool get _isVideoCard => widget.target == ShadowStudioTarget.videoCard;
  bool get _isVideoListCard =>
      widget.target == ShadowStudioTarget.videoListCard;
  bool get _isListCard =>
      widget.target == ShadowStudioTarget.photoListCard || _isVideoListCard;

  ShadowSettingsStore get _store => switch (widget.target) {
    ShadowStudioTarget.bottomBar => BottomBarShadowController.instance,
    ShadowStudioTarget.photoCard => PhotoShadowController.instance,
    ShadowStudioTarget.videoCard => VideoShadowController.instance,
    ShadowStudioTarget.photoListCard => PhotoListCardShadowController.instance,
    ShadowStudioTarget.videoListCard => VideoListCardShadowController.instance,
  };

  @override
  void initState() {
    super.initState();
    _draft = _clampForTarget(widget.initialSettings ?? _store.settings);
    _sampleImages = widget.sampleImagePaths
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
    _loadBackground();
  }

  @override
  void dispose() {
    _previewController.dispose();
    super.dispose();
  }

  /// Fotoğraf hedefinde gölge değerleri çubuktaki kadar büyütülemez;
  /// küçük kartlarda devasa bir leke oluşturur. Kayıtlı uç değerler de
  /// açılışta bu sınırlara çekilir.
  BottomBarShadowSettings _clampForTarget(BottomBarShadowSettings value) {
    if (_isBar) return value;
    return PhotoShadowLimits.clamp(value);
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
    if (widget.persistOnSave) {
      await _store.save(_draft);
      if (!mounted) return;
    }
    Navigator.of(context).pop(_draft);
  }

  /// Hazır stili uygularken çubuk geometrisini (yükseklik, yarıçap, alttan
  /// boşluk, ayrı köşeler) korur; stil yalnızca gölge özelliklerini değiştirir.
  void _applyPreset(BottomBarShadowSettings preset) {
    setState(() {
      final next = _draft.withShadowOf(preset);
      _draft = _isBar ? next : PhotoShadowLimits.clamp(next);
    });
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
            title: Text(
              widget.titleOverride ??
                  (_isBar
                      ? 'Alt çubuk gölgesi ve köşeleri'
                      : widget.target == ShadowStudioTarget.videoCard
                      ? 'Video köşesi ve gölgesi'
                      : widget.target == ShadowStudioTarget.photoListCard
                      ? 'Fotoğraf liste kartı köşesi ve gölgesi'
                      : widget.target == ShadowStudioTarget.videoListCard
                      ? 'Video liste kartı köşesi ve gölgesi'
                      : 'Fotoğraf köşesi ve gölgesi'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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
                    label: Text(
                      widget.persistOnSave ? 'Kaydet ve uygula' : 'Tamam',
                    ),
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
          else if (_isListCard)
            _buildListCardPreview(context)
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
  ///
  /// Örnek görsel sabit bir "sahne" içinde çizilir; gölge payı sahnenin
  /// içinde kalır. Sahne, dar ekranda taşmasın diye bütünüyle ölçeklenir;
  /// böylece gölge oranı korunur ve kenarlar düz kesilmez.
  Widget _buildPhotoPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        const photoSize = 180.0;
        const margin = 8.0;
        final top = PhotoShadowLimits.topExtent(_draft) + margin;
        final bottom = PhotoShadowLimits.bottomExtent(_draft) + margin;
        final horizontal =
            PhotoShadowLimits.horizontalAllowance(_draft) + margin;

        Widget card(String? imagePath) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: photoSize,
            height: photoSize,
            decoration: BoxDecoration(
              borderRadius: _draft.effectiveBorderRadius,
              boxShadow: _draft.toBoxShadows(themeColor: scheme.primary),
              gradient: imagePath == null
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        scheme.primary.withValues(alpha: 0.62),
                        scheme.tertiary.withValues(alpha: 0.48),
                      ],
                    )
                  : null,
            ),
            child: ClipRRect(
              borderRadius: _draft.effectiveBorderRadius,
              child: imagePath == null
                  ? Icon(
                      Icons.photo_outlined,
                      size: photoSize * 0.32,
                      color: Colors.white.withValues(alpha: 0.92),
                    )
                  : NoteFileImage(path: imagePath, fit: BoxFit.cover),
            ),
          );
        }

        Widget page(String? imagePath) {
          return Padding(
            padding: EdgeInsets.only(
              left: horizontal,
              right: horizontal,
              top: top,
              bottom: bottom,
            ),
            child: card(imagePath),
          );
        }

        final hasImages = _sampleImages.isNotEmpty;
        final multiple = _sampleImages.length > 1;
        final Widget stage;
        if (!multiple) {
          stage = page(hasImages ? _sampleImages.first : null);
        } else {
          stage = PageView.builder(
            controller: _previewController,
            itemCount: _sampleImages.length,
            onPageChanged: (index) => setState(() => _previewPage = index),
            itemBuilder: (context, index) => page(_sampleImages[index]),
          );
        }

        final label = multiple
            ? 'Canlı önizleme • ${_previewPage + 1}/${_sampleImages.length} '
                  '• kaydırarak diğer fotoğraf'
            : 'Canlı önizleme • gölge oranı birebir';

        return Column(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: SizedBox(
                  width: photoSize + horizontal * 2,
                  height: photoSize + top + bottom,
                  child: stage,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Liste düzenindeki dikdörtgen satır kartını gösterir; köşe ve gölge
  /// doğrudan bu dikdörtgene uygulanır (kart düzeninden bağımsız).
  Widget _buildListCardPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shadow = PhotoShadowLimits.clamp(_draft);
    const cardWidth = 300.0;
    const cardHeight = 88.0;
    const margin = 12.0;
    final top = PhotoShadowLimits.topAllowance(shadow) + margin;
    final bottom = PhotoShadowLimits.bottomAllowance(shadow) + margin;
    final horizontal = PhotoShadowLimits.horizontalAllowance(shadow) + margin;
    final imagePath = _sampleImages.isEmpty ? null : _sampleImages.first;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: cardWidth,
      height: cardHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.86),
        borderRadius: shadow.effectiveBorderRadius,
        boxShadow: shadow.toBoxShadows(themeColor: scheme.primary),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              height: 64,
              child: imagePath == null
                  ? ColoredBox(
                      color: scheme.primary.withValues(alpha: 0.28),
                      child: Icon(
                        Icons.photo_outlined,
                        size: 26,
                        color: scheme.primary,
                      ),
                    )
                  : NoteFileImage(path: imagePath, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isVideoListCard ? 'Video adı' : 'Fotoğraf adı',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _isVideoListCard ? 'MP4 / VİDEO' : 'Fotoğraf metni',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.more_vert, size: 18, color: scheme.onSurface),
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: SizedBox(
                width: cardWidth + horizontal * 2,
                height: cardHeight + top + bottom,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: horizontal,
                    right: horizontal,
                    top: top,
                    bottom: bottom,
                  ),
                  child: card,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _isVideoListCard
              ? 'Canlı önizleme • video liste dikdörtgeni gölgesi birebir'
              : 'Canlı önizleme • fotoğraf liste dikdörtgeni gölgesi birebir',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ── Ayarlar ──────────────────────────────────────────────────────────────
  Widget _buildControls(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveColor = _draft.colorValue == null
        ? scheme.primary
        : Color(_draft.colorValue!);

    final maxCorner = _isBar ? 40.0 : PhotoShadowLimits.maxRadius;

    // ── Köşe bölümü ────────────────────────────────────────────────────────
    final cornerSection = <Widget>[
      StudioSectionHeader(
        icon: Icons.rounded_corner_rounded,
        title: 'Köşe',
        subtitle: _isBar
            ? 'Alt çubuğun köşe yuvarlaklığı'
            : _isListCard
            ? 'Liste satırı dikdörtgeninin köşeleri; kart köşesinden bağımsız'
            : _isVideoCard
            ? 'Videonun köşeleri; kare kartta 256 px tam dairedir'
            : 'Fotoğrafın köşeleri; kare fotoğrafta 256 px tam dairedir',
      ),
      CornerControls(
        value: _draft,
        maxRadius: maxCorner,
        onChanged: (next) => setState(() => _draft = next),
      ),
    ];

    // ── Gölge bölümü ───────────────────────────────────────────────────────
    final shadowSection = <Widget>[
      StudioSectionHeader(
        icon: Icons.blur_on_rounded,
        title: 'Gölge',
        subtitle: _isBar
            ? 'Alt çubuğun arkasındaki gölge'
            : _isListCard
            ? 'Liste satırı dikdörtgeninin gölgesi; kart gölgesinden bağımsız'
            : _isVideoCard
            ? 'Videoların arkasındaki gölge; tüm notlarda geçerli'
            : 'Fotoğrafların arkasındaki gölge; tüm notlarda geçerli',
      ),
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
              : _isListCard
              ? 'Kapalıyken liste dikdörtgenleri düz durur'
              : _isVideoCard
              ? 'Kapalıyken videolar düz durur'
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
        max: _isBar ? 0.8 : PhotoShadowLimits.maxOpacity,
        divisions: _isBar ? 32 : 20,
        enabled: _draft.enabled,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(opacity: value)),
      ),
      _ShadowSlider(
        label: 'Bulanıklık',
        valueLabel: '${_draft.blurRadius.round()} px',
        value: _draft.blurRadius,
        min: 0,
        max: _isBar ? 64 : PhotoShadowLimits.maxBlur,
        divisions: _isBar ? 64 : 40,
        enabled: _draft.enabled,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(blurRadius: value)),
      ),
      _ShadowSlider(
        label: 'Yayılma',
        valueLabel: '${_draft.spreadRadius.round()} px',
        value: _draft.spreadRadius,
        min: PhotoShadowLimits.minSpread,
        max: _isBar ? 20 : PhotoShadowLimits.maxSpread,
        divisions: _isBar ? 40 : 32,
        enabled: _draft.enabled,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(spreadRadius: value)),
      ),
      _ShadowSlider(
        label: 'Dikey kayma',
        valueLabel: '${_draft.offsetY.round()} px',
        value: _draft.offsetY,
        min: _isBar ? -64 : -PhotoShadowLimits.maxOffsetY,
        max: _isBar ? 64 : PhotoShadowLimits.maxOffsetY,
        divisions: _isBar ? 128 : 64,
        enabled: _draft.enabled,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(offsetY: value)),
      ),
      _ShadowSlider(
        label: 'Yatay kayma',
        valueLabel: '${_draft.offsetX.round()} px',
        value: _draft.offsetX,
        min: _isBar ? -24 : -PhotoShadowLimits.maxOffsetX,
        max: _isBar ? 24 : PhotoShadowLimits.maxOffsetX,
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
                  'baskın görünür. Üst sınırlar gölgenin kart alanına sığması '
                  'için düşürülür. Bu ayar tüm notlardaki '
                  '${_isListCard ? (_isVideoListCard ? 'video liste kartlarına' : 'fotoğraf liste kartlarına') : (_isVideoCard ? 'videolara' : 'fotoğraflara')} uygulanır.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    ];

    // ── Çubuk bölümü (yalnızca alt çubuk) ──────────────────────────────────
    final barSection = <Widget>[
      const StudioSectionHeader(
        icon: Icons.horizontal_rule_rounded,
        title: 'Çubuk',
        subtitle: 'Yükseklik ve ekran kenarına uzaklık',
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
        label: 'Ekran altından boşluk',
        valueLabel: '${_draft.bottomMargin.round()} px',
        value: _draft.bottomMargin,
        min: 0,
        max: 64,
        divisions: 64,
        onChanged: (value) =>
            setState(() => _draft = _draft.copyWith(bottomMargin: value)),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (_isBar) ...[
          ...shadowSection,
          const Divider(height: 30),
          ...barSection,
          const Divider(height: 30),
          ...cornerSection,
        ] else ...[
          // Fotoğraf: Boyut → Köşe → Gölge sırasıyla tek yerde toplanır.
          ...cornerSection,
          const Divider(height: 30),
          ...shadowSection,
        ],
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
