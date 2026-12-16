import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Alt çubuk (bottom bar) gölgesinin tüm özelliklerini tutan ayar modeli.
///
/// Tüm ekranlardaki alt çubuklar aynı gölgeyi kullanabilsin diye tek bir
/// yerden yönetilir. [toBoxShadows] ana gölgenin yanında daha yumuşak ikinci
/// bir "ortam" katmanı üretir; böylece gölge sert bir leke gibi görünmez.
@immutable
class BottomBarShadowSettings {
  const BottomBarShadowSettings({
    this.enabled = true,
    this.opacity = 0.34,
    this.blurRadius = 34,
    this.spreadRadius = -6,
    this.offsetX = 0,
    this.offsetY = 12,
    this.colorValue = 0xFF000000,
    this.bottomMargin = 12,
    this.borderRadius = 28,
    this.barHeight = 56,
    this.perCorner = false,
    this.cornerTopLeft = 28,
    this.cornerTopRight = 28,
    this.cornerBottomLeft = 28,
    this.cornerBottomRight = 28,
  });

  /// Gölge tamamen kapatılabilir.
  final bool enabled;

  /// Gölgenin opaklığı (0.0 – 1.0).
  final double opacity;

  /// Bulanıklık yarıçapı (px).
  final double blurRadius;

  /// Yayılma yarıçapı (px); negatif değerler gölgeyi daraltır.
  final double spreadRadius;

  /// Yatay kayma (px).
  final double offsetX;

  /// Dikey kayma (px); negatif değer gölgeyi yukarı taşır.
  final double offsetY;

  /// Gölge rengi (ARGB). `null` ise tema rengi (primary) kullanılır.
  final int? colorValue;

  /// Alt çubuğun ekranın altından yüksekliği (px).
  ///
  /// Gölgenin ekran kenarında kırpılmaması için de kullanılır.
  final double bottomMargin;

  /// Alt çubuğun köşe yarıçapı (px). Toptan (hepsi) değeridir.
  final double borderRadius;

  /// Alt çubuğun yüksekliği (px).
  final double barHeight;

  /// Açıkken dört köşe ayrı ayrı kullanılır; kapalıyken [borderRadius].
  final bool perCorner;

  /// Tek tek köşe yarıçapları (px).
  final double cornerTopLeft;
  final double cornerTopRight;
  final double cornerBottomLeft;
  final double cornerBottomRight;

  /// Çizimde kullanılacak gerçek köşe yarıçapları.
  BorderRadius get effectiveBorderRadius => perCorner
      ? BorderRadius.only(
          topLeft: Radius.circular(cornerTopLeft),
          topRight: Radius.circular(cornerTopRight),
          bottomLeft: Radius.circular(cornerBottomLeft),
          bottomRight: Radius.circular(cornerBottomRight),
        )
      : BorderRadius.circular(borderRadius);

  /// Tek sayı gereken yerler (çubuk içi düğme zeminleri) için en büyük köşe.
  double get maxCornerRadius {
    if (!perCorner) return borderRadius;
    var max = cornerTopLeft;
    if (cornerTopRight > max) max = cornerTopRight;
    if (cornerBottomLeft > max) max = cornerBottomLeft;
    if (cornerBottomRight > max) max = cornerBottomRight;
    return max;
  }

  // ── Hazır stiller ────────────────────────────────────────────────────────
  static const BottomBarShadowSettings none = BottomBarShadowSettings(
    enabled: false,
  );

  static const BottomBarShadowSettings soft = BottomBarShadowSettings(
    opacity: 0.2,
    blurRadius: 22,
    spreadRadius: -4,
    offsetY: 8,
  );

  static const BottomBarShadowSettings premium = BottomBarShadowSettings();

  static const BottomBarShadowSettings sharp = BottomBarShadowSettings(
    opacity: 0.38,
    blurRadius: 8,
    spreadRadius: 0,
    offsetY: 4,
  );

  static const BottomBarShadowSettings tinted = BottomBarShadowSettings(
    opacity: 0.45,
    blurRadius: 28,
    spreadRadius: -4,
    offsetY: 10,
    colorValue: null,
  );

  /// Not içindeki fotoğraf kartları için varsayılan.
  ///
  /// Fotoğraflar çubuktan çok daha küçük olduğu için gölge daha dar ve daha
  /// saydam tutulur; aksi hâlde leke gibi görünür.
  static const BottomBarShadowSettings photoDefault = BottomBarShadowSettings(
    opacity: 0.22,
    blurRadius: 18,
    spreadRadius: -2,
    offsetY: 6,
    borderRadius: 16,
    barHeight: 56,
    cornerTopLeft: 16,
    cornerTopRight: 16,
    cornerBottomLeft: 16,
    cornerBottomRight: 16,
  );

  static const List<({String label, BottomBarShadowSettings settings})>
  presets = [
    (label: 'Yok', settings: none),
    (label: 'Yumuşak', settings: soft),
    (label: 'Premium', settings: premium),
    (label: 'Keskin', settings: sharp),
    (label: 'Renkli', settings: tinted),
  ];

  bool get isAutoColor => colorValue == null;

  /// Gölge özelliklerini başka bir ayardan alır; geometri korunur.
  ///
  /// "Alt çubuğun gölgesini fotoğrafa taşı" gibi işlemlerde kullanılır.
  BottomBarShadowSettings withShadowOf(BottomBarShadowSettings other) {
    return BottomBarShadowSettings(
      enabled: other.enabled,
      opacity: other.opacity,
      blurRadius: other.blurRadius,
      spreadRadius: other.spreadRadius,
      offsetX: other.offsetX,
      offsetY: other.offsetY,
      colorValue: other.colorValue,
      bottomMargin: bottomMargin,
      borderRadius: borderRadius,
      barHeight: barHeight,
      perCorner: perCorner,
      cornerTopLeft: cornerTopLeft,
      cornerTopRight: cornerTopRight,
      cornerBottomLeft: cornerBottomLeft,
      cornerBottomRight: cornerBottomRight,
    );
  }

  /// Gölgeyi oluşturan [BoxShadow] katmanları.
  ///
  /// [themeColor] yalnızca [colorValue] `null` iken (otomatik renk) kullanılır.
  List<BoxShadow> toBoxShadows({Color? themeColor}) {
    if (!enabled || opacity <= 0) return const [];
    if (blurRadius <= 0 && spreadRadius <= 0 && offsetX == 0 && offsetY == 0) {
      return const [];
    }
    final base = colorValue == null
        ? (themeColor ?? const Color(0xFF000000))
        : Color(colorValue!);
    final alpha = opacity.clamp(0.0, 1.0);
    return [
      // Ana gölge: çubuğu zeminden belirgin şekilde ayırır.
      BoxShadow(
        color: base.withValues(alpha: alpha),
        blurRadius: blurRadius,
        spreadRadius: spreadRadius,
        offset: Offset(offsetX, offsetY),
      ),
      // Ortam gölgesi: daha geniş, daha saydam; kenarları yumuşatır.
      BoxShadow(
        color: base.withValues(alpha: (alpha * 0.42).clamp(0.0, 1.0)),
        blurRadius: blurRadius * 0.55,
        spreadRadius: spreadRadius * 0.5,
        offset: Offset(offsetX * 0.5, offsetY * 0.45),
      ),
    ];
  }

  BottomBarShadowSettings copyWith({
    bool? enabled,
    double? opacity,
    double? blurRadius,
    double? spreadRadius,
    double? offsetX,
    double? offsetY,
    int? colorValue,
    bool clearColor = false,
    double? bottomMargin,
    double? borderRadius,
    double? barHeight,
    bool? perCorner,
    double? cornerTopLeft,
    double? cornerTopRight,
    double? cornerBottomLeft,
    double? cornerBottomRight,
  }) {
    // Toptan kaydırıcı (borderRadius) dört köşeyi birlikte yazar; tek tek moda
    // geçilirken de köşeler bu değerden başlar.
    final nextRadius = borderRadius ?? this.borderRadius;
    final nextPerCorner = perCorner ?? this.perCorner;
    final useMasterForCorners =
        borderRadius != null || (perCorner == true && !this.perCorner);

    return BottomBarShadowSettings(
      enabled: enabled ?? this.enabled,
      opacity: opacity ?? this.opacity,
      blurRadius: blurRadius ?? this.blurRadius,
      spreadRadius: spreadRadius ?? this.spreadRadius,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      bottomMargin: bottomMargin ?? this.bottomMargin,
      borderRadius: nextRadius,
      barHeight: barHeight ?? this.barHeight,
      perCorner: nextPerCorner,
      cornerTopLeft: useMasterForCorners
          ? nextRadius
          : (cornerTopLeft ?? this.cornerTopLeft),
      cornerTopRight: useMasterForCorners
          ? nextRadius
          : (cornerTopRight ?? this.cornerTopRight),
      cornerBottomLeft: useMasterForCorners
          ? nextRadius
          : (cornerBottomLeft ?? this.cornerBottomLeft),
      cornerBottomRight: useMasterForCorners
          ? nextRadius
          : (cornerBottomRight ?? this.cornerBottomRight),
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'opacity': opacity,
    'blurRadius': blurRadius,
    'spreadRadius': spreadRadius,
    'offsetX': offsetX,
    'offsetY': offsetY,
    'colorValue': colorValue,
    'bottomMargin': bottomMargin,
    'borderRadius': borderRadius,
    'barHeight': barHeight,
    'perCorner': perCorner,
    'cornerTopLeft': cornerTopLeft,
    'cornerTopRight': cornerTopRight,
    'cornerBottomLeft': cornerBottomLeft,
    'cornerBottomRight': cornerBottomRight,
  };

  factory BottomBarShadowSettings.fromJson(Map<String, dynamic> map) {
    double readDouble(String key, double fallback) {
      final value = map[key];
      return value is num ? value.toDouble() : fallback;
    }

    const fallback = BottomBarShadowSettings();
    final rawColor = map['colorValue'];
    // Fotoğraf köşeleri daire olacak kadar büyüyebilir (en fazla 256 px).
    final radius = readDouble(
      'borderRadius',
      fallback.borderRadius,
    ).clamp(0.0, 256.0);
    return BottomBarShadowSettings(
      enabled: map['enabled'] is bool
          ? map['enabled'] as bool
          : fallback.enabled,
      opacity: readDouble('opacity', fallback.opacity).clamp(0.0, 1.0),
      blurRadius: readDouble('blurRadius', fallback.blurRadius).clamp(0.0, 96),
      spreadRadius: readDouble(
        'spreadRadius',
        fallback.spreadRadius,
      ).clamp(-24.0, 24.0),
      offsetX: readDouble('offsetX', fallback.offsetX).clamp(-40.0, 40.0),
      offsetY: readDouble('offsetY', fallback.offsetY).clamp(-64.0, 64.0),
      colorValue: rawColor == null
          ? null
          : (rawColor is num ? rawColor.toInt() : fallback.colorValue),
      bottomMargin: readDouble(
        'bottomMargin',
        fallback.bottomMargin,
      ).clamp(0.0, 96.0),
      borderRadius: radius,
      barHeight: readDouble('barHeight', fallback.barHeight).clamp(52.0, 88.0),
      // Eski kayıtlarda köşe alanları yok: toptan değerden türetilir.
      perCorner: map['perCorner'] is bool
          ? map['perCorner'] as bool
          : fallback.perCorner,
      cornerTopLeft: readDouble('cornerTopLeft', radius).clamp(0.0, 256.0),
      cornerTopRight: readDouble('cornerTopRight', radius).clamp(0.0, 256.0),
      cornerBottomLeft: readDouble(
        'cornerBottomLeft',
        radius,
      ).clamp(0.0, 256.0),
      cornerBottomRight: readDouble(
        'cornerBottomRight',
        radius,
      ).clamp(0.0, 256.0),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BottomBarShadowSettings &&
        other.enabled == enabled &&
        other.opacity == opacity &&
        other.blurRadius == blurRadius &&
        other.spreadRadius == spreadRadius &&
        other.offsetX == offsetX &&
        other.offsetY == offsetY &&
        other.colorValue == colorValue &&
        other.bottomMargin == bottomMargin &&
        other.borderRadius == borderRadius &&
        other.barHeight == barHeight &&
        other.perCorner == perCorner &&
        other.cornerTopLeft == cornerTopLeft &&
        other.cornerTopRight == cornerTopRight &&
        other.cornerBottomLeft == cornerBottomLeft &&
        other.cornerBottomRight == cornerBottomRight;
  }

  /// Yalnızca gölge özelliklerini karşılaştırır (hazır stil çipleri için).
  ///
  /// Çubuk geometrisi (alttan boşluk, köşe yarıçapı) hazır stil seçildiğinde
  /// korunur; bu yüzden çip seçimi geometriyi hesaba katmaz.
  bool hasSameShadow(BottomBarShadowSettings other) {
    return other.enabled == enabled &&
        other.opacity == opacity &&
        other.blurRadius == blurRadius &&
        other.spreadRadius == spreadRadius &&
        other.offsetX == offsetX &&
        other.offsetY == offsetY &&
        other.colorValue == colorValue;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    opacity,
    blurRadius,
    spreadRadius,
    offsetX,
    offsetY,
    colorValue,
    bottomMargin,
    borderRadius,
    barHeight,
    perCorner,
    cornerTopLeft,
    cornerTopRight,
    cornerBottomLeft,
    cornerBottomRight,
  );

  @override
  String toString() =>
      'BottomBarShadowSettings(enabled: $enabled, opacity: $opacity, '
      'blur: $blurRadius, spread: $spreadRadius, offset: ($offsetX, $offsetY), '
      'color: $colorValue, margin: $bottomMargin, radius: $borderRadius, '
      'height: $barHeight, perCorner: $perCorner, corners: '
      '[$cornerTopLeft, $cornerTopRight, $cornerBottomLeft, $cornerBottomRight])';
}

/// Fotoğraf kartlarının gölge sınırları.
///
/// Alt çubuk ayarları büyük bir yüzey için tasarlandığından aynı uç değerler
/// fotoğraf kartlarında dev bir lekeye dönüşüyor ve şerit kenarında düz kesik
/// görünüyordu. Bu sınırlar hem stüdyodaki kaydırıcılarda hem de çizimde
/// geçerlidir; böylece "fulle" denilen yerde bile gölge kutusuna sığar.
abstract final class PhotoShadowLimits {
  static const double maxOpacity = 0.7;
  static const double maxBlur = 40;
  static const double minSpread = -20;
  static const double maxSpread = 12;
  static const double maxOffsetY = 32;
  static const double maxOffsetX = 24;

  /// Fotoğraf köşesi bu yarıçapa kadar yuvarlanabilir; kare bir fotoğrafta
  /// 256 px tam daire anlamına gelir.
  static const double maxRadius = 256;

  /// Skia'nın bulanıklık yayılımı: sigma ≈ blur × 0.577 + 0.5.
  static const double _sigmaFactor = 0.57735;

  static BottomBarShadowSettings clamp(BottomBarShadowSettings value) {
    final base = value.copyWith(
      opacity: value.opacity.clamp(0.0, maxOpacity),
      blurRadius: value.blurRadius.clamp(0.0, maxBlur),
      spreadRadius: value.spreadRadius.clamp(minSpread, maxSpread),
      offsetX: value.offsetX.clamp(-maxOffsetX, maxOffsetX),
      offsetY: value.offsetY.clamp(-maxOffsetY, maxOffsetY),
    );
    // Eski kayıtlarda kalan büyük köşe değerleri de sınırın üstüne çıkmasın;
    // "Daire yap" en fazla 256 px'dir. Toptan değer, tek tek köşeleri ezmesin
    // diye yalnızca perCorner kapalıyken toptan yarıçap güncellenir.
    if (base.perCorner) {
      return base.copyWith(
        cornerTopLeft: base.cornerTopLeft.clamp(0.0, maxRadius),
        cornerTopRight: base.cornerTopRight.clamp(0.0, maxRadius),
        cornerBottomLeft: base.cornerBottomLeft.clamp(0.0, maxRadius),
        cornerBottomRight: base.cornerBottomRight.clamp(0.0, maxRadius),
      );
    }
    return base.copyWith(borderRadius: base.borderRadius.clamp(0.0, maxRadius));
  }

  /// Gölgenin (kayma hariç) kart dışına taştığı mesafe.
  ///
  /// Değerler önce kart sınırlarına çekilir; böylece eski kayıtlardaki uç
  /// ayarlar da çizimle aynı sonucu verir.
  static double blurExtent(BottomBarShadowSettings value) {
    final v = clamp(value);
    if (!v.enabled || v.opacity <= 0) return 0;
    final sigma = v.blurRadius * _sigmaFactor + 0.5;
    return math.max(0.0, 3 * sigma + v.spreadRadius);
  }

  static double topExtent(BottomBarShadowSettings value) {
    final v = clamp(value);
    return math.max(0.0, blurExtent(v) - v.offsetY);
  }

  static double bottomExtent(BottomBarShadowSettings value) {
    final v = clamp(value);
    return math.max(0.0, blurExtent(v) + v.offsetY);
  }

  /// Gölgenin üstte taştığı kadar boşluk (kayma yönüne duyarlı).
  static double topAllowance(BottomBarShadowSettings value) {
    final v = clamp(value);
    final extent = blurExtent(v);
    if (extent <= 0) return 4;
    return (extent - v.offsetY + 4).clamp(4.0, 140.0);
  }

  /// Gölgenin altta taştığı kadar boşluk; [captionSpace] varsa fotoğrafın
  /// altındaki metin balonu bu payın bir kısmını zaten doldurur.
  static double bottomAllowance(
    BottomBarShadowSettings value, {
    double captionSpace = 0,
  }) {
    final v = clamp(value);
    final extent = blurExtent(v);
    if (extent <= 0) return 4;
    return (extent + v.offsetY + 4 - captionSpace).clamp(4.0, 140.0);
  }

  /// Şeridin ilk/son öğesinin yanlarında bırakılacak pay.
  ///
  /// Yatay kaydırılan listede ilk fotoğrafın sol gölgesi liste sınırında
  /// kırpılıyordu; bu pay o kenarı da kurtarır. Stüdyo önizlemesi gibi
  /// her iki yönde de eşit nefes payı gereken yerlerde kullanılır.
  static double horizontalAllowance(BottomBarShadowSettings value) {
    final v = clamp(value);
    final extent = blurExtent(v);
    if (extent <= 0) return 0;
    return (extent + v.offsetX.abs() + 4).clamp(0.0, 120.0);
  }
}

/// Alt çubuk gölgesi ayarlarını tüm uygulama için saklar ve yayınlar.
///
/// `BottomBarShadowBox` bu denetleyiciyi dinlediği için gölge ayarı
/// kaydedildiği anda açık olan tüm ekranlarda canlı güncellenir.
///
/// Fotoğraf gölgesi gibi başka yüzeyler de aynı depo tabanını kullanır;
/// bkz. `PhotoShadowController`.
class BottomBarShadowController extends ShadowSettingsStore {
  BottomBarShadowController._()
    : super(
        storageKey: 'bottom_bar_shadow_settings_v1',
        fallback: BottomBarShadowSettings.premium,
        legacyBlurKey: 'home_bottom_bar_shadow',
      );

  static final BottomBarShadowController instance =
      BottomBarShadowController._();
}

/// Gölge ayarlarını `SharedPreferences` üzerinde saklayan ortak depo.
///
/// Tek bir [BottomBarShadowSettings] modeli kullanılır; hangi yüzeye ait
/// olduğu yalnızca depo anahtarı ve varsayılanıyla ayrılır.
class ShadowSettingsStore extends ChangeNotifier {
  ShadowSettingsStore({
    required this.storageKey,
    required BottomBarShadowSettings fallback,
    this.legacyBlurKey,
  }) : _fallback = fallback,
       _settings = fallback;

  final String storageKey;

  /// Eski sürümde yalnızca gölge yüzdesi tutuluyordu; varsa buradan okunur.
  final String? legacyBlurKey;

  final BottomBarShadowSettings _fallback;
  BottomBarShadowSettings _settings;
  bool _loaded = false;

  BottomBarShadowSettings get settings => _settings;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _settings = BottomBarShadowSettings.fromJson(decoded);
          _loaded = true;
          notifyListeners();
          return;
        }
      } catch (_) {
        // Bozuk kayıt: varsayılanlara düş.
      }
    }
    // Eski sürümden geçiş: yüzde değeri bulanıklığa çevrilir.
    final legacy = legacyBlurKey == null
        ? null
        : preferences.getDouble(legacyBlurKey!);
    if (legacy != null) {
      _settings = _fallback.copyWith(
        opacity: 0.34,
        blurRadius: (6 + legacy * 28).clamp(0.0, 64.0),
        spreadRadius: 0,
        offsetY: 5,
      );
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> save(BottomBarShadowSettings value) async {
    _settings = value;
    _loaded = true;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(storageKey, jsonEncode(value.toJson()));
  }

  Future<void> reset() => save(_fallback);
}
