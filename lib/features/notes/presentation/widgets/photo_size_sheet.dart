import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../services/bottom_bar_shadow_controller.dart';
import '../../../../services/media_spacing_controller.dart';
import '../../../../services/photo_shadow_controller.dart';
import '../../../../widgets/bottom_bar_shadow_studio.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';

const int kPhotoSizeMin = 72;
const int kPhotoSizeMax = 512;

/// Seçim sonucu; `null` dönerse kullanıcı vazgeçmiştir.
typedef PhotoSizeResult = ({
  int width,
  int height,
  PhotoSizeScope scope,
  PhotoSizeTarget target,
});

/// Seçilen ölçünün hangi fotoğraflara uygulanacağı.
enum PhotoSizeScope {
  /// Yalnızca açık nottaki fotoğraflar.
  note,

  /// Tüm notlardaki fotoğraflar (genel varsayılan).
  all,
}

/// Seçilen ölçünün hangi kart türüne uygulanacağı.
enum PhotoSizeTarget {
  /// Yalnızca fotoğraf kartları.
  photos,

  /// Yalnızca video kartları.
  videos,

  /// Hem fotoğraf hem video kartları.
  all,
}

/// Fotoğraf görünüm ölçüsünü seçtiren sayfa.
///
/// Telefonda alt sayfa, geniş ekranda kompakt diyalog olarak açılır; içerik
/// her iki durumda da aynı [PhotoSizeSheet] widget'ıdır.
Future<PhotoSizeResult?> showPhotoSizeSheet(
  BuildContext context, {
  required int initialWidth,
  required int initialHeight,
  int? initialVideoWidth,
  int? initialVideoHeight,
  PhotoSizeScope initialScope = PhotoSizeScope.note,
  PhotoSizeTarget initialTarget = PhotoSizeTarget.photos,
  List<String> sampleImagePaths = const [],
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 600;
  final sheet = PhotoSizeSheet(
    initialWidth: initialWidth,
    initialHeight: initialHeight,
    initialVideoWidth: initialVideoWidth,
    initialVideoHeight: initialVideoHeight,
    initialScope: initialScope,
    initialTarget: initialTarget,
    sampleImagePaths: sampleImagePaths,
    showHandle: !wide,
  );

  if (!wide) {
    return showMatTransparentSheet<PhotoSizeResult>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final available = math.max(
          300.0,
          media.size.height - media.viewInsets.bottom,
        );
        // Klavye açıkken sayfa, klavyenin üstünde kalan alanın tamamına
        // yakın kullanılır; önizleme sabit kalırken kontroller kaydırılır.
        final height = media.viewInsets.bottom > 0
            ? available - 8
            : available * 0.88;
        return SizedBox(height: height, child: sheet);
      },
    );
  }

  return showDialog<PhotoSizeResult>(
    context: context,
    builder: (dialogContext) {
      final screenHeight = MediaQuery.sizeOf(dialogContext).height;
      final height = math.min(680.0, math.max(360.0, screenHeight - 48));
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: SizedBox(
          width: 420,
          height: height,
          child: MatGlassPanel(radius: 28, child: sheet),
        ),
      );
    },
  );
}

/// Fotoğraf ölçüsü seçicisinin içeriği.
class PhotoSizeSheet extends StatefulWidget {
  const PhotoSizeSheet({
    super.key,
    required this.initialWidth,
    required this.initialHeight,
    this.initialVideoWidth,
    this.initialVideoHeight,
    this.initialScope = PhotoSizeScope.note,
    this.initialTarget = PhotoSizeTarget.photos,
    this.sampleImagePaths = const [],
    this.showHandle = true,
  });

  final int initialWidth;
  final int initialHeight;

  /// Video kartının açılıştaki ölçüsü; hedef "Video" seçildiğinde bu değer
  /// gösterilir. Verilmezse fotoğraf ölçüsü kullanılır.
  final int? initialVideoWidth;
  final int? initialVideoHeight;

  /// Seçicinin açılıştaki kapsamı: yalnızca bu not ya da tüm notlar.
  final PhotoSizeScope initialScope;

  /// Ölçünün uygulanacağı kart türü: fotoğraf, video ya da ikisi.
  final PhotoSizeTarget initialTarget;

  /// Önizlemede gerçek fotoğraf olarak gösterilecek not fotoğrafları.
  /// İlki önizlemede kullanılır; gölge stüdyosu tümüne kaydırarak geçer.
  /// Boşsa temsili bir fotoğraf çizilir.
  final List<String> sampleImagePaths;

  /// Alt sayfa olarak açıldığında tutamaç çubuğu gösterilir.
  final bool showHandle;

  @override
  State<PhotoSizeSheet> createState() => _PhotoSizeSheetState();
}

class _PhotoSizeSheetState extends State<PhotoSizeSheet> {
  /// Etkin hedefin düzenlenen ölçüsü. Hedef değişince her hedefin kendi
  /// taslağı geri yüklenir; böylece video seçildiğinde fotoğrafın değeri
  /// değil, videonun mevcut ölçüsü görünür.
  late int _width;
  late int _height;
  late int _photoWidth;
  late int _photoHeight;
  late int _videoWidth;
  late int _videoHeight;
  late int _allWidth;
  late int _allHeight;

  late bool _square;
  late PhotoSizeScope _scope;
  late PhotoSizeTarget _target;

  /// Köşe ve gölge taslağı. "Uygula" denince kaydedilir; gölge stüdyosu
  /// kendi kaydetmesini kendisi yapar ve dönüşte bu taslak tazelenir.
  late BottomBarShadowSettings _appearance;

  /// Fotoğraf ve video şeritlerindeki kart aralığı taslağı (px).
  late int _spacing;

  /// Tam sayı alanları açık mı? Kaydırıcı kaba ayar, alanlar kesin değer için.
  bool _exact = false;

  late final TextEditingController _widthController;
  late final TextEditingController _heightController;
  final FocusNode _widthFocus = FocusNode();
  final FocusNode _heightFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _photoWidth = widget.initialWidth.clamp(kPhotoSizeMin, kPhotoSizeMax);
    _photoHeight = widget.initialHeight.clamp(kPhotoSizeMin, kPhotoSizeMax);
    _videoWidth = (widget.initialVideoWidth ?? widget.initialWidth).clamp(
      kPhotoSizeMin,
      kPhotoSizeMax,
    );
    _videoHeight = (widget.initialVideoHeight ?? widget.initialHeight).clamp(
      kPhotoSizeMin,
      kPhotoSizeMax,
    );
    // "Tümü" hedefinin taslağı fotoğraf ölçüsüyle başlar.
    _allWidth = _photoWidth;
    _allHeight = _photoHeight;
    _scope = widget.initialScope;
    _target = widget.initialTarget;
    final activeDraft = _draftFor(_target);
    _width = activeDraft.$1;
    _height = activeDraft.$2;
    _square = _width == _height;
    _appearance = PhotoShadowLimits.clamp(
      PhotoShadowController.instance.settings,
    );
    _spacing = MediaSpacingController.instance.spacing.round().clamp(
      kMediaSpacingMin,
      kMediaSpacingMax,
    );
    _widthController = TextEditingController(text: '$_width');
    _heightController = TextEditingController(text: '$_height');
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    super.dispose();
  }

  (int, int) _draftFor(PhotoSizeTarget target) => switch (target) {
    PhotoSizeTarget.photos => (_photoWidth, _photoHeight),
    PhotoSizeTarget.videos => (_videoWidth, _videoHeight),
    PhotoSizeTarget.all => (_allWidth, _allHeight),
  };

  /// Etkin ölçüyü hedefin taslağına yazar; hedef değişiminde kaybolmasın.
  void _rememberDraft() {
    switch (_target) {
      case PhotoSizeTarget.photos:
        _photoWidth = _width;
        _photoHeight = _height;
      case PhotoSizeTarget.videos:
        _videoWidth = _width;
        _videoHeight = _height;
      case PhotoSizeTarget.all:
        _allWidth = _width;
        _allHeight = _height;
    }
  }

  void _selectTarget(PhotoSizeTarget next) {
    if (next == _target) return;
    _rememberDraft();
    setState(() {
      _target = next;
      final draft = _draftFor(next);
      _width = draft.$1;
      _height = draft.$2;
      _square = _width == _height;
      _syncExactFields();
    });
  }

  /// Kaydırıcı değiştiğinde alanları güncel değerle eşitler.
  /// Kullanıcı yazarken bu yol çağrılmaz; imleç yerinden oynamaz.
  void _syncExactFields() {
    _widthController.text = '$_width';
    _heightController.text = '$_height';
  }

  bool _isValidText(TextEditingController controller) {
    final value = int.tryParse(controller.text);
    return value != null && value >= kPhotoSizeMin && value <= kPhotoSizeMax;
  }

  /// Tam sayı alanları geçerli mi? Değilse "Uygula" pasifleşir.
  bool get _exactValuesValid =>
      !_exact ||
      (_isValidText(_widthController) &&
          (_square || _isValidText(_heightController)));

  bool get _showExactError {
    if (!_exact) return false;
    return !_isValidText(_widthController) ||
        (!_square && !_isValidText(_heightController));
  }

  /// Kapsam açıklamasında kullanılan hedef adı.
  String get _targetLabel => switch (_target) {
    PhotoSizeTarget.photos => 'fotoğraf kartları',
    PhotoSizeTarget.videos => 'video kartları',
    PhotoSizeTarget.all => 'fotoğraf ve video kartları',
  };

  void _toggleExactEntry() {
    setState(() {
      _exact = !_exact;
      _syncExactFields();
    });
    if (_exact) {
      // Alan bu karede oluştuğu için odak çizimden sonra verilir; mevcut
      // değer seçili gelir, yazmaya başlayınca doğrudan değişir.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _widthFocus.requestFocus();
        _widthController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _widthController.text.length,
        );
      });
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  void _onExactChanged(String raw, {required bool isWidth}) {
    final parsed = int.tryParse(raw);
    final valid =
        parsed != null && parsed >= kPhotoSizeMin && parsed <= kPhotoSizeMax;
    setState(() {
      // Aralık dışı yazımda değer korunur; kullanıcı yazmayı bitirsin.
      if (!valid) return;
      if (isWidth) {
        _width = parsed;
        if (_square) {
          _height = parsed;
          _heightController.text = raw;
        }
      } else {
        _height = parsed;
        if (_square) {
          _width = parsed;
          _widthController.text = raw;
        }
      }
    });
  }

  void _setWidth(int value) {
    setState(() {
      _width = value.clamp(kPhotoSizeMin, kPhotoSizeMax);
      if (_square) _height = _width;
      _syncExactFields();
    });
  }

  void _setHeight(int value) {
    setState(() {
      _height = value.clamp(kPhotoSizeMin, kPhotoSizeMax);
      if (_square) _width = _height;
      _syncExactFields();
    });
  }

  void _toggleSquare(bool value) {
    setState(() {
      _square = value;
      if (value) {
        final side = math.min(_width, _height);
        _width = side;
        _height = side;
      }
      _syncExactFields();
    });
  }

  Future<void> _apply() async {
    if (!_exactValuesValid) return;
    FocusScope.of(context).unfocus();
    final controller = PhotoShadowController.instance;
    final saved = PhotoShadowLimits.clamp(controller.settings);
    if (_appearance != saved) {
      await controller.save(PhotoShadowLimits.clamp(_appearance));
    }
    final spacingController = MediaSpacingController.instance;
    if (_spacing != spacingController.spacing) {
      await spacingController.save(_spacing.toDouble());
    }
    if (!mounted) return;
    _rememberDraft();
    Navigator.of(context).pop<PhotoSizeResult>((
      width: _width,
      height: _height,
      scope: _scope,
      target: _target,
    ));
  }

  /// Gölge stüdyosunu bu sayfadaki köşe taslağıyla açar; kaydedilen ayarlar
  /// dönüşte hem bu sayfaya hem de tüm fotoğraflara yansır.
  Future<void> _openShadowStudio() async {
    FocusScope.of(context).unfocus();
    final result = await showShadowStudio(
      context,
      target: ShadowStudioTarget.photoCard,
      initialSettings: _appearance,
      sampleImagePaths: widget.sampleImagePaths,
    );
    if (!mounted || result == null) return;
    setState(() {
      _appearance = PhotoShadowLimits.clamp(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final samplePath = widget.sampleImagePaths.isNotEmpty
        ? widget.sampleImagePaths.first
        : null;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // ── Sabit başlık ve temsili görüntü ──────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 12, 4),
              child: Column(
                children: [
                  if (widget.showHandle) ...[
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.onSurfaceVariant.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Icon(
                        Icons.photo_size_select_actual_outlined,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Fotoğraf görünümü',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Kapat',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: _SizePreview(
                width: _width,
                height: _height,
                imagePath: samplePath,
                appearance: _appearance,
                target: _target,
              ),
            ),
            const Divider(height: 1),
            // ── Kaydırılabilir ayarlar; önizleme sabit kalır ──────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 1. Boyut (fotoğraf / video kartı) ─────────────────
                    const StudioSectionHeader(
                      icon: Icons.aspect_ratio_rounded,
                      title: 'Boyut',
                      subtitle: 'Kart genişliği ve yüksekliği',
                    ),
                    SegmentedButton<PhotoSizeScope>(
                      segments: const [
                        ButtonSegment(
                          value: PhotoSizeScope.note,
                          icon: Icon(Icons.sticky_note_2_outlined, size: 16),
                          label: Text('Bu not'),
                        ),
                        ButtonSegment(
                          value: PhotoSizeScope.all,
                          icon: Icon(
                            Icons.collections_bookmark_outlined,
                            size: 16,
                          ),
                          label: Text('Tüm notlar'),
                        ),
                      ],
                      selected: {_scope},
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: theme.textTheme.labelMedium,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onSelectionChanged: (selection) =>
                          setState(() => _scope = selection.first),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _scope == PhotoSizeScope.note
                          ? 'Yalnızca bu nottaki $_targetLabel için geçerli'
                          : 'Tüm notlardaki $_targetLabel için geçerli',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Neye uygulanacak?',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<PhotoSizeTarget>(
                      segments: const [
                        ButtonSegment(
                          value: PhotoSizeTarget.photos,
                          icon: Icon(Icons.photo_outlined, size: 16),
                          label: Text('Fotoğraf'),
                        ),
                        ButtonSegment(
                          value: PhotoSizeTarget.videos,
                          icon: Icon(Icons.videocam_outlined, size: 16),
                          label: Text('Video'),
                        ),
                        ButtonSegment(
                          value: PhotoSizeTarget.all,
                          icon: Icon(Icons.grid_view_rounded, size: 16),
                          label: Text('Tümü'),
                        ),
                      ],
                      selected: {_target},
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: theme.textTheme.labelMedium,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onSelectionChanged: (selection) =>
                          _selectTarget(selection.first),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // Dar telefonlarda başlık ve değer yan yana
                        // sığmayabiliyor; başlık kalan genişliği kullanır.
                        Expanded(
                          child: Text(
                            'Ölçüyü elle ayarla',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$_width × $_height px',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _CustomSizeControls(
                      width: _width,
                      height: _height,
                      square: _square,
                      showExact: _exact,
                      showExactError: _showExactError,
                      widthController: _widthController,
                      heightController: _heightController,
                      widthFocus: _widthFocus,
                      heightFocus: _heightFocus,
                      onToggleExact: _toggleExactEntry,
                      onWidthTextChanged: (value) =>
                          _onExactChanged(value, isWidth: true),
                      onHeightTextChanged: (value) =>
                          _onExactChanged(value, isWidth: false),
                      onWidthChanged: _setWidth,
                      onHeightChanged: _setHeight,
                      onSquareChanged: _toggleSquare,
                    ),
                    const Divider(height: 30),

                    // ── 2. Aralık (tüm notlar) ────────────────────────────
                    const StudioSectionHeader(
                      icon: Icons.horizontal_distribute_rounded,
                      title: 'Aralık',
                      subtitle:
                          'Fotoğraflar ve videolar arası mesafe • tüm notlar',
                    ),
                    _SpacingControls(
                      value: _spacing,
                      onChanged: (value) => setState(() => _spacing = value),
                    ),
                    const Divider(height: 30),

                    // ── 3. Köşe (tüm notlar) ──────────────────────────────
                    const StudioSectionHeader(
                      icon: Icons.rounded_corner_rounded,
                      title: 'Köşe',
                      subtitle: 'Tüm notlardaki fotoğraflara uygulanır',
                    ),
                    CornerControls(
                      value: _appearance,
                      maxRadius: PhotoShadowLimits.maxRadius,
                      onChanged: (next) => setState(() => _appearance = next),
                    ),
                    const Divider(height: 30),

                    // ── 4. Gölge (tüm notlar) ─────────────────────────────
                    const StudioSectionHeader(
                      icon: Icons.blur_on_rounded,
                      title: 'Gölge',
                      subtitle: 'Tüm notlardaki fotoğraflara uygulanır',
                    ),
                    _PhotoShadowTile(
                      settings: _appearance,
                      onOpen: _openShadowStudio,
                    ),
                  ],
                ),
              ),
            ),
            // ── Sabit eylem çubuğu ───────────────────────────────────────
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Vazgeç'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _exactValuesValid ? _apply : null,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Uygula'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seçilen ölçünün not içinde nasıl göründüğünü gösteren canlı önizleme.
///
/// Örnek fotoğraf, o anki ekran genişliğindeki not sayfasına oranla çizilir;
/// böylece seçilen ölçünün notta ne kadar yer kapladığı doğrudan görülür.
/// Notta fotoğrafın yanında metin yoktur; bu yüzden önizleme yalnızca
/// fotoğrafı gösterir.
class _SizePreview extends StatelessWidget {
  const _SizePreview({
    required this.width,
    required this.height,
    required this.appearance,
    required this.target,
    this.imagePath,
  });

  final int width;
  final int height;

  /// Önizlemede çizilecek köşe/gölge taslağı; kaydırıcı oynadıkça canlıdır.
  final BottomBarShadowSettings appearance;

  /// Ölçünün uygulanacağı kart türü; etikette gösterilir.
  final PhotoSizeTarget target;

  /// Notun ilk fotoğrafı; varsa önizlemede gerçek görsel kullanılır.
  final String? imagePath;

  static const double _maxSampleHeight = 180;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Not düzenleyicide fotoğraf şeridi içeriği, ekran genişliğinden 20'şer
    // boşluk çıkarılarak yerleşir; oran bu sayfa genişliğine göre hesaplanır.
    final pageWidth = math.max(220.0, MediaQuery.sizeOf(context).width - 40);
    return LayoutBuilder(
      builder: (context, outer) {
        final boxWidth = outer.maxWidth;
        final shadow = PhotoShadowLimits.clamp(appearance);
        final widthScale = boxWidth / pageWidth;
        final scale = math.min(widthScale, _maxSampleHeight / height);
        final sampleWidth = width * scale;
        final sampleHeight = height * scale;
        final corners = _scaledCorners(
          shadow.effectiveBorderRadius,
          scale,
          math.min(sampleWidth, sampleHeight) / 2,
        );
        final innerWidth = math.max(0.0, boxWidth - 24);
        final fits = sampleWidth <= innerWidth;
        // Gölge değerleri de örnek ölçeğiyle küçültülür; canlı önizleme
        // gerçek kartın görünümünü orantılı yansıtır.
        final previewShadow = shadow.copyWith(
          blurRadius: shadow.blurRadius * scale,
          spreadRadius: shadow.spreadRadius * scale,
          offsetX: shadow.offsetX * scale,
          offsetY: shadow.offsetY * scale,
        );
        final photo = _PreviewPhoto(
          width: sampleWidth,
          height: sampleHeight,
          imagePath: imagePath,
          corners: corners,
          shadows: previewShadow.toBoxShadows(themeColor: scheme.primary),
        );
        final ratio = width / pageWidth;
        final percent = (ratio * 100).round();
        final sampleLabel = imagePath != null
            ? 'notundaki ilk fotoğraf'
            : 'temsili görsel';
        final targetLabel = switch (target) {
          PhotoSizeTarget.photos => 'Fotoğraf kartı',
          PhotoSizeTarget.videos => 'Video kartı',
          PhotoSizeTarget.all => 'Fotoğraf + video',
        };
        final sizeLabel = ratio > 1.0
            ? 'not genişliğinden geniş • yatay kaydırılır'
            : 'not genişliğine oranı ≈ %$percent';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                // Gölgenin önizleme kutusunda kırpılmaması için nefes payı.
                height: sampleHeight + 20,
                child: fits
                    ? Center(child: photo)
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        child: Row(
                          children: [photo, const SizedBox(width: 10)],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.photo_outlined,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$targetLabel • $sampleLabel • $sizeLabel',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  BorderRadius _scaledCorners(
    BorderRadius source,
    double scale,
    double maxRadius,
  ) {
    final cap = math.max(0.0, maxRadius);
    Radius scaled(Radius radius) {
      // Daire seçildiğinde önizleme de tam yuvarlak kalsın; üst sınır
      // örnek görselin kısa kenarının yarısıdır.
      final value = (radius.x * scale).clamp(math.min(4.0, cap), cap);
      return Radius.circular(value.toDouble());
    }

    return BorderRadius.only(
      topLeft: scaled(source.topLeft),
      topRight: scaled(source.topRight),
      bottomLeft: scaled(source.bottomLeft),
      bottomRight: scaled(source.bottomRight),
    );
  }
}

/// Önizlemedeki tek fotoğraf kartı: gerçek görsel ya da temsili çizim.
class _PreviewPhoto extends StatelessWidget {
  const _PreviewPhoto({
    required this.width,
    required this.height,
    required this.imagePath,
    required this.corners,
    required this.shadows,
  });

  final double width;
  final double height;
  final String? imagePath;
  final BorderRadius corners;
  final List<BoxShadow> shadows;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.8)),
      ),
      decoration: BoxDecoration(borderRadius: corners, boxShadow: shadows),
      child: ClipRRect(
        borderRadius: corners,
        child: imagePath != null
            ? NoteFileImage(path: imagePath!, fit: BoxFit.cover)
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primary.withValues(alpha: 0.34),
                      scheme.tertiary.withValues(alpha: 0.28),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.photo_camera_back_outlined,
                    size: (height * 0.34).clamp(12.0, 40.0).toDouble(),
                    color: scheme.primary.withValues(alpha: 0.85),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Fotoğraf ve video şeritlerindeki kart aralığını ayarlayan kaydırıcı.
class _SpacingControls extends StatelessWidget {
  const _SpacingControls({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.space_bar_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Kartlar arası boşluk',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$value px',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _StepButton(
                icon: Icons.remove_rounded,
                onPressed: value > kMediaSpacingMin
                    ? () => onChanged(value - 1)
                    : null,
              ),
              _StepButton(
                icon: Icons.add_rounded,
                onPressed: value < kMediaSpacingMax
                    ? () => onChanged(value + 1)
                    : null,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.toDouble().clamp(
                kMediaSpacingMin.toDouble(),
                kMediaSpacingMax.toDouble(),
              ),
              min: kMediaSpacingMin.toDouble(),
              max: kMediaSpacingMax.toDouble(),
              divisions: kMediaSpacingMax - kMediaSpacingMin,
              label: '$value px',
              onChanged: (raw) => onChanged(raw.round()),
            ),
          ),
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Hem fotoğraf hem video şeritlerine uygulanır. '
                  'Değişiklik "Uygula" ile kaydedilir.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Gölge stüdyosuna giden satır; o anki gölge taslağını özetler.
class _PhotoShadowTile extends StatelessWidget {
  const _PhotoShadowTile({required this.settings, required this.onOpen});

  final BottomBarShadowSettings settings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = PhotoShadowLimits.clamp(settings);
    final summary = value.enabled
        ? 'Açık • Opaklık %${(value.opacity * 100).round()} • '
              'Bulanıklık ${value.blurRadius.round()} px • '
              'Kayma ${value.offsetX.round()}, ${value.offsetY.round()} px'
        : 'Kapalı • Fotoğraflar düz durur';
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.tune_rounded, size: 20, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gölge stüdyosunu aç',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Özel ölçü için kaydırıcılar ve istenirse tam sayı alanları.
///
/// Kaydırıcı kaba ayar içindir; klavye simgesiyle açılan alanlar kesin değer
/// girmeyi sağlar. Kare kilidi açıkken tek kaydırıcı/tek alan iki ölçüyü
/// birlikte değiştirir.
class _CustomSizeControls extends StatelessWidget {
  const _CustomSizeControls({
    required this.width,
    required this.height,
    required this.square,
    required this.showExact,
    required this.showExactError,
    required this.widthController,
    required this.heightController,
    required this.widthFocus,
    required this.heightFocus,
    required this.onToggleExact,
    required this.onWidthTextChanged,
    required this.onHeightTextChanged,
    required this.onWidthChanged,
    required this.onHeightChanged,
    required this.onSquareChanged,
  });

  final int width;
  final int height;
  final bool square;
  final bool showExact;
  final bool showExactError;
  final TextEditingController widthController;
  final TextEditingController heightController;
  final FocusNode widthFocus;
  final FocusNode heightFocus;
  final VoidCallback onToggleExact;
  final ValueChanged<String> onWidthTextChanged;
  final ValueChanged<String> onHeightTextChanged;
  final ValueChanged<int> onWidthChanged;
  final ValueChanged<int> onHeightChanged;
  final ValueChanged<bool> onSquareChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'Özel ölçü',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '$kPhotoSizeMin–$kPhotoSizeMax px',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              // Kaydırıcının yanında kesin değer girme kısayolu.
              IconButton(
                tooltip: showExact ? 'Tam sayı alanını kapat' : 'Tam değer gir',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                icon: Icon(
                  showExact
                      ? Icons.keyboard_hide_rounded
                      : Icons.keyboard_alt_outlined,
                  size: 19,
                  color: showExact ? scheme.primary : scheme.onSurfaceVariant,
                ),
                onPressed: onToggleExact,
              ),
            ],
          ),
          if (showExact) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _ExactSizeField(
                    label: square ? 'Boyut' : 'Genişlik',
                    controller: widthController,
                    focusNode: widthFocus,
                    invalid: !_isValid(widthController),
                    onChanged: onWidthTextChanged,
                  ),
                ),
                if (!square) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ExactSizeField(
                      label: 'Yükseklik',
                      controller: heightController,
                      focusNode: heightFocus,
                      invalid: !_isValid(heightController),
                      onChanged: onHeightTextChanged,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  showExactError ? Icons.error_outline : Icons.info_outline,
                  size: 15,
                  color: showExactError
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    showExactError
                        ? '$kPhotoSizeMin–$kPhotoSizeMax px arasında bir '
                              'değer gir.'
                        : square
                        ? 'Kare açık: tek değer yeterli.'
                        : 'Genişlik ve yükseklik ayrı girilebilir.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: showExactError
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 2),
          if (square)
            _SizeSlider(label: 'Boyut', value: width, onChanged: onWidthChanged)
          else ...[
            _SizeSlider(
              label: 'Genişlik',
              value: width,
              onChanged: onWidthChanged,
            ),
            _SizeSlider(
              label: 'Yükseklik',
              value: height,
              onChanged: onHeightChanged,
            ),
          ],
          if (!showExact)
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    square
                        ? 'Tek kaydırıcı iki ölçüyü birlikte değiştirir.'
                        : 'Kare kilidi kapalı: iki ölçü ayrı ayarlanır.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          // ListTile, süslemeli kapsayıcının (DecoratedBox) üzerine boyanacak
          // bir Material ister; aksi halde dokunma efektleri görünmez ve
          // hata ayıklamada uyarı oluşur.
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Kare (1:1)'),
              value: square,
              onChanged: onSquareChanged,
            ),
          ),
        ],
      ),
    );
  }

  bool _isValid(TextEditingController controller) {
    final value = int.tryParse(controller.text);
    return value != null && value >= kPhotoSizeMin && value <= kPhotoSizeMax;
  }
}

/// Tam sayı girişi için cam yüzeye uygun kompakt alan.
class _ExactSizeField extends StatelessWidget {
  const _ExactSizeField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.invalid,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool invalid;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 3),
        TextField(
          controller: controller,
          focusNode: focusNode,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          onChanged: onChanged,
          onSubmitted: (_) => focusNode.unfocus(),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            suffixText: 'px',
            suffixStyle: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: invalid ? scheme.error : scheme.outlineVariant,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: invalid ? scheme.error : scheme.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 72–512 px aralığında çalışan kaydırıcı.
///
/// Sürekli (bölmesiz) çalışır; değer tam sayıya yuvarlanır ve yanındaki
/// −/+ düğmeleriyle 1 px'lik ince ayar yapılabilir.
class _SizeSlider extends StatelessWidget {
  const _SizeSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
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
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$value px',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // 1 px'lik ince ayar: kaydırıcıyla tutturulamayan değerler için.
              _StepButton(
                icon: Icons.remove_rounded,
                onPressed: value > kPhotoSizeMin
                    ? () => onChanged(value - 1)
                    : null,
              ),
              _StepButton(
                icon: Icons.add_rounded,
                onPressed: value < kPhotoSizeMax
                    ? () => onChanged(value + 1)
                    : null,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.toDouble().clamp(
                kPhotoSizeMin.toDouble(),
                kPhotoSizeMax.toDouble(),
              ),
              min: kPhotoSizeMin.toDouble(),
              max: kPhotoSizeMax.toDouble(),
              label: '$value px',
              onChanged: (raw) => onChanged(raw.round()),
            ),
          ),
        ],
      ),
    );
  }
}

/// Değeri 1 px değiştiren kompakt düğme.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return SizedBox(
      width: 28,
      height: 28,
      child: IconButton(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        splashRadius: 16,
        icon: Icon(
          icon,
          size: 17,
          color: enabled
              ? scheme.onSurfaceVariant
              : scheme.onSurfaceVariant.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}
