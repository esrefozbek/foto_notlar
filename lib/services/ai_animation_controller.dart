import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AI bir öğe üzerinde çalışırken kullanılan animasyon stili.
enum AiAnimationStyle {
  /// Kenar boyunca dönen kuyruklu ışık (varsayılan).
  edgeLight,

  /// Kartın üzerinden soldan sağa geçen parıltı bandı.
  shimmer,

  /// Kenarın nefes alır gibi parlayıp sönmesi.
  pulse,
}

/// AI çalışma animasyonunun görünüm ayarları.
@immutable
class AiAnimationSettings {
  const AiAnimationSettings({
    this.style = AiAnimationStyle.edgeLight,
    this.speed = 1.0,
    this.intensity = 0.8,
    this.strokeWidth = 2.2,
    this.colorValue,
  });

  final AiAnimationStyle style;

  /// Döngü hızı çarpanı (0.4 – 2.0).
  final double speed;

  /// Işığın parlaklığı (0.2 – 1.0).
  final double intensity;

  /// Kenar çizgisinin kalınlığı (px).
  final double strokeWidth;

  /// Işık rengi (ARGB). `null` ise tema rengi kullanılır.
  final int? colorValue;

  // ── Hazır stiller ────────────────────────────────────────────────────────
  static const AiAnimationSettings calm = AiAnimationSettings(
    speed: 0.6,
    intensity: 0.6,
    strokeWidth: 1.8,
  );

  static const AiAnimationSettings balanced = AiAnimationSettings();

  static const AiAnimationSettings vivid = AiAnimationSettings(
    style: AiAnimationStyle.shimmer,
    speed: 1.4,
    intensity: 0.95,
    strokeWidth: 2.6,
  );

  static const AiAnimationSettings bold = AiAnimationSettings(
    style: AiAnimationStyle.pulse,
    speed: 1.2,
    intensity: 1.0,
    strokeWidth: 3.2,
  );

  static const List<({String label, AiAnimationSettings settings})> presets = [
    (label: 'Sakin', settings: calm),
    (label: 'Dengeli', settings: balanced),
    (label: 'Canlı', settings: vivid),
    (label: 'Keskin', settings: bold),
  ];

  /// Bir tam döngünün süresi; hız çarpanıyla kısalır.
  Duration get duration =>
      Duration(milliseconds: (2200 / speed.clamp(0.4, 2.0)).round());

  AiAnimationSettings copyWith({
    AiAnimationStyle? style,
    double? speed,
    double? intensity,
    double? strokeWidth,
    int? colorValue,
    bool clearColor = false,
  }) {
    return AiAnimationSettings(
      style: style ?? this.style,
      speed: speed ?? this.speed,
      intensity: intensity ?? this.intensity,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
    );
  }

  Map<String, Object?> toJson() => {
    'style': style.name,
    'speed': speed,
    'intensity': intensity,
    'strokeWidth': strokeWidth,
    'colorValue': colorValue,
  };

  factory AiAnimationSettings.fromJson(Map<String, dynamic> map) {
    double readDouble(String key, double fallback) {
      final value = map[key];
      return value is num ? value.toDouble() : fallback;
    }

    const fallback = AiAnimationSettings();
    final rawStyle = map['style'];
    final style = AiAnimationStyle.values.firstWhere(
      (value) => value.name == rawStyle,
      orElse: () => fallback.style,
    );
    final rawColor = map['colorValue'];
    return AiAnimationSettings(
      style: style,
      speed: readDouble('speed', fallback.speed).clamp(0.4, 2.0),
      intensity: readDouble('intensity', fallback.intensity).clamp(0.2, 1.0),
      strokeWidth: readDouble(
        'strokeWidth',
        fallback.strokeWidth,
      ).clamp(1.0, 4.0),
      colorValue: rawColor is num ? rawColor.toInt() : null,
    );
  }

  /// Yalnızca görünüm özelliklerini karşılaştırır (hazır stil çipleri için).
  bool hasSameLook(AiAnimationSettings other) =>
      other.style == style &&
      other.speed == speed &&
      other.intensity == intensity &&
      other.strokeWidth == strokeWidth &&
      other.colorValue == colorValue;

  @override
  bool operator ==(Object other) =>
      other is AiAnimationSettings && hasSameLook(other);

  @override
  int get hashCode =>
      Object.hash(style, speed, intensity, strokeWidth, colorValue);

  @override
  String toString() =>
      'AiAnimationSettings(style: $style, speed: $speed, '
      'intensity: $intensity, stroke: $strokeWidth, color: $colorValue)';
}

/// AI animasyon ayarlarını tüm uygulama için saklar.
///
/// `AiGlowBorder` bu denetleyiciyi dinlediği için ayar kaydedildiği anda
/// açık olan notlarda ve stüdyo önizlemesinde canlı güncellenir.
class AiAnimationController extends ChangeNotifier {
  AiAnimationController._();

  static final AiAnimationController instance = AiAnimationController._();

  static const String _storageKey = 'ai_animation_settings_v1';

  AiAnimationSettings _settings = AiAnimationSettings.balanced;
  bool _loaded = false;

  AiAnimationSettings get settings => _settings;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _settings = AiAnimationSettings.fromJson(decoded);
        }
      } catch (_) {
        // Bozuk kayıt: varsayılanlara düş.
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> save(AiAnimationSettings value) async {
    _settings = value;
    _loaded = true;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_storageKey, jsonEncode(value.toJson()));
  }

  Future<void> reset() => save(AiAnimationSettings.balanced);
}
