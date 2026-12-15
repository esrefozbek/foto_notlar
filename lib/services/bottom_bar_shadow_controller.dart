import 'dart:convert';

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

  /// Alt çubuğun köşe yarıçapı (px).
  final double borderRadius;

  /// Alt çubuğun yüksekliği (px).
  final double barHeight;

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

  static const List<({String label, BottomBarShadowSettings settings})>
  presets = [
    (label: 'Yok', settings: none),
    (label: 'Yumuşak', settings: soft),
    (label: 'Premium', settings: premium),
    (label: 'Keskin', settings: sharp),
    (label: 'Renkli', settings: tinted),
  ];

  bool get isAutoColor => colorValue == null;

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
  }) {
    return BottomBarShadowSettings(
      enabled: enabled ?? this.enabled,
      opacity: opacity ?? this.opacity,
      blurRadius: blurRadius ?? this.blurRadius,
      spreadRadius: spreadRadius ?? this.spreadRadius,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      bottomMargin: bottomMargin ?? this.bottomMargin,
      borderRadius: borderRadius ?? this.borderRadius,
      barHeight: barHeight ?? this.barHeight,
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
  };

  factory BottomBarShadowSettings.fromJson(Map<String, dynamic> map) {
    double readDouble(String key, double fallback) {
      final value = map[key];
      return value is num ? value.toDouble() : fallback;
    }

    const fallback = BottomBarShadowSettings();
    final rawColor = map['colorValue'];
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
      borderRadius: readDouble(
        'borderRadius',
        fallback.borderRadius,
      ).clamp(0.0, 40.0),
      barHeight: readDouble('barHeight', fallback.barHeight).clamp(52.0, 88.0),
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
        other.barHeight == barHeight;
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
  );

  @override
  String toString() =>
      'BottomBarShadowSettings(enabled: $enabled, opacity: $opacity, '
      'blur: $blurRadius, spread: $spreadRadius, offset: ($offsetX, $offsetY), '
      'color: $colorValue, margin: $bottomMargin, radius: $borderRadius, '
      'height: $barHeight)';
}

/// Alt çubuk gölgesi ayarlarını tüm uygulama için saklar ve yayınlar.
///
/// `BottomBarShadowBox` bu denetleyiciyi dinlediği için gölge ayarı
/// kaydedildiği anda açık olan tüm ekranlarda canlı güncellenir.
class BottomBarShadowController extends ChangeNotifier {
  BottomBarShadowController._();

  static final BottomBarShadowController instance =
      BottomBarShadowController._();

  static const String _storageKey = 'bottom_bar_shadow_settings_v1';
  static const String _legacyBlurKey = 'home_bottom_bar_shadow';

  BottomBarShadowSettings _settings = BottomBarShadowSettings.premium;
  bool _loaded = false;

  BottomBarShadowSettings get settings => _settings;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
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
    // Eski sürümden geçiş: yalnızca "gölge yüzdesi" vardı; bulanıklığa çevir.
    final legacy = preferences.getDouble(_legacyBlurKey);
    if (legacy != null) {
      _settings = BottomBarShadowSettings.premium.copyWith(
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
    await preferences.setString(_storageKey, jsonEncode(value.toJson()));
  }

  Future<void> reset() => save(BottomBarShadowSettings.premium);
}
