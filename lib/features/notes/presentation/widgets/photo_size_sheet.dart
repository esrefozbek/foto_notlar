import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../services/photo_shadow_controller.dart';
import '../../../../widgets/bottom_bar_shadow_studio.dart';
import '../../../../widgets/mat_transparent.dart';
import '../../../../widgets/note_file_image.dart';

/// Not içindeki fotoğrafların görünüm ölçüsü için hazır seçenek.
class PhotoSizePreset {
  const PhotoSizePreset({
    required this.label,
    required this.width,
    required this.height,
    required this.hint,
  });

  final String label;
  final int width;
  final int height;

  /// Seçeneğin ne zaman işe yaradığını anlatan kısa açıklama.
  final String hint;

  bool matches(int w, int h) => width == w && height == h;
}

/// Hazır fotoğraf ölçüleri. 210 px varsayılan ve referans kabul edilir.
const List<PhotoSizePreset> kPhotoSizePresets = [
  PhotoSizePreset(
    label: 'Küçük',
    width: 96,
    height: 96,
    hint: 'Çok görselli notlar',
  ),
  PhotoSizePreset(label: 'Orta', width: 140, height: 140, hint: 'Dengeli'),
  PhotoSizePreset(label: 'Büyük', width: 210, height: 210, hint: 'Varsayılan'),
  PhotoSizePreset(label: 'Geniş', width: 300, height: 300, hint: 'Tek görsel'),
];

const int kPhotoSizeMin = 72;
const int kPhotoSizeMax = 512;

/// Seçim sonucu; `null` dönerse kullanıcı vazgeçmiştir.
typedef PhotoSizeResult = ({int width, int height, PhotoSizeScope scope});

/// Seçilen ölçünün hangi fotoğraflara uygulanacağı.
enum PhotoSizeScope {
  /// Yalnızca açık nottaki fotoğraflar.
  note,

  /// Tüm notlardaki fotoğraflar (genel varsayılan).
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
  PhotoSizeScope initialScope = PhotoSizeScope.note,
  String? sampleImagePath,
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 600;
  final sheet = PhotoSizeSheet(
    initialWidth: initialWidth,
    initialHeight: initialHeight,
    initialScope: initialScope,
    sampleImagePath: sampleImagePath,
    showHandle: !wide,
  );

  if (!wide) {
    return showMatTransparentSheet<PhotoSizeResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => sheet,
    );
  }

  return showDialog<PhotoSizeResult>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: MatGlassPanel(radius: 28, child: sheet),
      ),
    ),
  );
}

/// Fotoğraf ölçüsü seçicisinin içeriği.
class PhotoSizeSheet extends StatefulWidget {
  const PhotoSizeSheet({
    super.key,
    required this.initialWidth,
    required this.initialHeight,
    this.initialScope = PhotoSizeScope.note,
    this.sampleImagePath,
    this.showHandle = true,
  });

  final int initialWidth;
  final int initialHeight;

  /// Seçicinin açılıştaki kapsamı: yalnızca bu not ya da tüm notlar.
  final PhotoSizeScope initialScope;

  /// Önizlemede gerçek fotoğraf olarak gösterilecek örnek (notun ilk
  /// fotoğrafı). `null` ise temsili bir fotoğraf çizilir.
  final String? sampleImagePath;

  /// Alt sayfa olarak açıldığında tutamaç çubuğu gösterilir.
  final bool showHandle;

  @override
  State<PhotoSizeSheet> createState() => _PhotoSizeSheetState();
}

class _PhotoSizeSheetState extends State<PhotoSizeSheet> {
  late int _width;
  late int _height;
  late bool _square;
  late bool _custom;
  late PhotoSizeScope _scope;

  /// Tam sayı alanları açık mı? Kaydırıcı kaba ayar, alanlar kesin değer için.
  bool _exact = false;

  late final TextEditingController _widthController;
  late final TextEditingController _heightController;
  final FocusNode _widthFocus = FocusNode();
  final FocusNode _heightFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _width = widget.initialWidth.clamp(kPhotoSizeMin, kPhotoSizeMax);
    _height = widget.initialHeight.clamp(kPhotoSizeMin, kPhotoSizeMax);
    _square = _width == _height;
    _custom = !_matchPreset(_width, _height);
    _scope = widget.initialScope;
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

  /// Kaydırıcı ya da hazır ölçü değiştiğinde alanları güncel değerle eşitler.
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

  bool _matchPreset(int width, int height) =>
      kPhotoSizePresets.any((preset) => preset.matches(width, height));

  void _selectPreset(PhotoSizePreset preset) {
    setState(() {
      _width = preset.width;
      _height = preset.height;
      _square = preset.width == preset.height;
      _custom = false;
      _syncExactFields();
    });
  }

  void _selectCustom() {
    setState(() => _custom = true);
  }

  void _toggleExactEntry() {
    setState(() {
      _exact = !_exact;
      _custom = true;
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
      _custom = true;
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
      _custom = true;
      _width = value.clamp(kPhotoSizeMin, kPhotoSizeMax);
      if (_square) _height = _width;
      _syncExactFields();
    });
  }

  void _setHeight(int value) {
    setState(() {
      _custom = true;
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

  void _apply() {
    if (!_exactValuesValid) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context)
        .pop<PhotoSizeResult>((width: _width, height: _height, scope: _scope));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showHandle) ...[
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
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
                      'Fotoğraf boyutu',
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
              const SizedBox(height: 8),
              SegmentedButton<PhotoSizeScope>(
                segments: const [
                  ButtonSegment(
                    value: PhotoSizeScope.note,
                    icon: Icon(Icons.sticky_note_2_outlined, size: 16),
                    label: Text('Bu not'),
                  ),
                  ButtonSegment(
                    value: PhotoSizeScope.all,
                    icon: Icon(Icons.collections_bookmark_outlined, size: 16),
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
                    ? 'Yalnızca bu nottaki fotoğraflar için geçerli'
                    : 'Tüm notlardaki fotoğraflar için geçerli',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              _SizePreview(
                width: _width,
                height: _height,
                imagePath: widget.sampleImagePath,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Hazır ölçüler',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in kPhotoSizePresets)
                    _PresetCard(
                      preset: preset,
                      selected: !_custom && preset.matches(_width, _height),
                      onTap: () => _selectPreset(preset),
                    ),
                  _CustomPresetCard(selected: _custom, onTap: _selectCustom),
                ],
              ),
              if (_custom) ...[
                const SizedBox(height: 12),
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
              ],
              const SizedBox(height: 14),
              const _PhotoShadowTile(),
              const SizedBox(height: 14),
              Row(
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
            ],
          ),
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
    this.imagePath,
  });

  final int width;
  final int height;

  /// Notun ilk fotoğrafı; varsa önizlemede gerçek görsel kullanılır.
  final String? imagePath;

  static const double _maxSampleHeight = 220;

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
        return ListenableBuilder(
          listenable: PhotoShadowController.instance,
          builder: (context, _) {
            final shadow = PhotoShadowController.instance.settings;
            final widthScale = boxWidth / pageWidth;
            final scale = math.min(widthScale, _maxSampleHeight / height);
            final sampleWidth = width * scale;
            final sampleHeight = height * scale;
            final corners = _scaledCorners(shadow.effectiveBorderRadius, scale);
            final innerWidth = math.max(0.0, boxWidth - 24);
            final fits = sampleWidth <= innerWidth;
            final photo = _PreviewPhoto(
              width: sampleWidth,
              height: sampleHeight,
              imagePath: imagePath,
              corners: corners,
            );
            final ratio = width / pageWidth;
            final percent = (ratio * 100).round();
            final sampleLabel = imagePath != null
                ? 'Örnek: notundaki ilk fotoğraf'
                : 'Temsili fotoğraf';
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
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: sampleHeight,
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
                        '$sampleLabel • $sizeLabel',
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
      },
    );
  }

  BorderRadius _scaledCorners(BorderRadius source, double scale) {
    Radius scaled(Radius radius) =>
        Radius.circular((radius.x * scale).clamp(4.0, 16.0).toDouble());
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
  });

  final double width;
  final double height;
  final String? imagePath;
  final BorderRadius corners;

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
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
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

/// Fotoğraf gölgesi stüdyosuna giden satır; mevcut gölgeyi özetler.
class _PhotoShadowTile extends StatelessWidget {
  const _PhotoShadowTile();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: PhotoShadowController.instance,
      builder: (context, _) {
        final settings = PhotoShadowController.instance.settings;
        final summary = settings.enabled
            ? 'Bulanıklık ${settings.blurRadius.round()} px • '
                  'Kayma ${settings.offsetY.round()} px • '
                  'Köşe ${settings.borderRadius.round()} px'
            : 'Gölge kapalı • Köşe ${settings.borderRadius.round()} px';
        return InkWell(
          onTap: () {
            FocusScope.of(context).unfocus();
            showShadowStudio(context, target: ShadowStudioTarget.photoCard);
          },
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
                Icon(Icons.blur_on_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gölge ve köşe',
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
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Hazır ölçü kartı; seçili olduğunda dolgu ve onay işareti belirginleşir.
class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final PhotoSizePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // Kartlar arasındaki oran, gerçek fotoğraf boyutunu hatırlatır.
    final ratio = (preset.width / kPhotoSizeMax).clamp(0.18, 1.0);
    return Tooltip(
      message: '${preset.label} • ${preset.hint}',
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: 86,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.16)
                  : scheme.surface.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 14 + 10 * ratio,
                      height: 14,
                      decoration: BoxDecoration(
                        color: selected
                            ? scheme.primary
                            : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 15,
                        color: scheme.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${preset.width} px',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomPresetCard extends StatelessWidget {
  const _CustomPresetCard({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: 86,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.16)
              : scheme.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, size: 15, color: scheme.primary),
                const Spacer(),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 15,
                    color: scheme.primary,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Özel',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$kPhotoSizeMin–$kPhotoSizeMax',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Kare (1:1)'),
            value: square,
            onChanged: onSquareChanged,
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
