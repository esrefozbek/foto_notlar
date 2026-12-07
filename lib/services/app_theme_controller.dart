import 'dart:convert';

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppColorRole {
  background,
  surface,
  primary,
  accent,
  text,
  secondaryText,
  border,
}

extension AppColorRoleLabel on AppColorRole {
  String get label => switch (this) {
    AppColorRole.background => 'Ekran arka planı',
    AppColorRole.surface => 'Kartlar ve paneller',
    AppColorRole.primary => 'Ana renk ve düğmeler',
    AppColorRole.accent => 'Vurgu rengi',
    AppColorRole.text => 'Başlık ve metin',
    AppColorRole.secondaryText => 'İkincil metin',
    AppColorRole.border => 'Kenarlık ve ayırıcılar',
  };
}

class AppThemePalette {
  const AppThemePalette({
    required this.name,
    required this.background,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.text,
    required this.secondaryText,
    required this.border,
  });

  final String name;
  final Color background;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color text;
  final Color secondaryText;
  final Color border;

  static const presets = [
    AppThemePalette(
      name: 'Lavanta',
      background: Color(0xFFF8F7FB),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF57429A),
      accent: Color(0xFFB45270),
      text: Color(0xFF272434),
      secondaryText: Color(0xFF716D7C),
      border: Color(0xFFE4E0EA),
    ),
    AppThemePalette(
      name: 'Okyanus',
      background: Color(0xFFF2F7FA),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF155C78),
      accent: Color(0xFFC25D38),
      text: Color(0xFF1C2B31),
      secondaryText: Color(0xFF5D7078),
      border: Color(0xFFD8E4E9),
    ),
    AppThemePalette(
      name: 'Orman',
      background: Color(0xFFF4F7F1),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF406B49),
      accent: Color(0xFF9A5E23),
      text: Color(0xFF263329),
      secondaryText: Color(0xFF637166),
      border: Color(0xFFDDE5DC),
    ),
    AppThemePalette(
      name: 'Gün ışığı',
      background: Color(0xFFFFF8F2),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF8E4D2F),
      accent: Color(0xFFC87342),
      text: Color(0xFF362920),
      secondaryText: Color(0xFF806F65),
      border: Color(0xFFEDDFD5),
    ),
    AppThemePalette(
      name: 'Gece',
      background: Color(0xFF15171C),
      surface: Color(0xFF22252D),
      primary: Color(0xFFC7B5FF),
      accent: Color(0xFFF3A88A),
      text: Color(0xFFF3F0F7),
      secondaryText: Color(0xFFB2ACBC),
      border: Color(0xFF41404B),
    ),
  ];

  Brightness get brightness =>
      background.computeLuminance() < 0.18 ? Brightness.dark : Brightness.light;

  Color colorFor(AppColorRole role) => switch (role) {
    AppColorRole.background => background,
    AppColorRole.surface => surface,
    AppColorRole.primary => primary,
    AppColorRole.accent => accent,
    AppColorRole.text => text,
    AppColorRole.secondaryText => secondaryText,
    AppColorRole.border => border,
  };

  AppThemePalette withColor(AppColorRole role, Color color) => AppThemePalette(
    name: name,
    background: role == AppColorRole.background ? color : background,
    surface: role == AppColorRole.surface ? color : surface,
    primary: role == AppColorRole.primary ? color : primary,
    accent: role == AppColorRole.accent ? color : accent,
    text: role == AppColorRole.text ? color : text,
    secondaryText: role == AppColorRole.secondaryText ? color : secondaryText,
    border: role == AppColorRole.border ? color : border,
  );

  Map<String, Object> toMap() => {
    'name': name,
    for (final role in AppColorRole.values)
      role.name: colorFor(role).toARGB32(),
  };

  factory AppThemePalette.fromMap(Map<String, dynamic> map) {
    Color colorFor(String key, Color fallback) {
      final value = map[key];
      return value is int ? Color(value) : fallback;
    }

    final preset = presets.firstWhere(
      (palette) => palette.name == map['name'],
      orElse: () => presets.first,
    );
    return AppThemePalette(
      name: map['name'] is String ? map['name'] as String : preset.name,
      background: colorFor('background', preset.background),
      surface: colorFor('surface', preset.surface),
      primary: colorFor('primary', preset.primary),
      accent: colorFor('accent', preset.accent),
      text: colorFor('text', preset.text),
      secondaryText: colorFor('secondaryText', preset.secondaryText),
      border: colorFor('border', preset.border),
    );
  }
}

class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final instance = AppThemeController._();
  static const _preferenceKey = 'app_theme_palette_v1';

  AppThemePalette _palette = AppThemePalette.presets.first;
  AppThemePalette get palette => _palette;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_preferenceKey);
    if (saved == null) return;
    try {
      final decoded = jsonDecode(saved);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Tema ayarları geçerli bir nesne değil.');
      }
      _palette = AppThemePalette.fromMap(decoded);
    } on FormatException catch (error) {
      debugPrint('Kaydedilmiş tema ayarları okunamadı: $error');
      await preferences.remove(_preferenceKey);
    }
  }

  Future<void> applyPreset(AppThemePalette palette) async {
    _palette = palette;
    notifyListeners();
    await _persist();
  }

  Future<void> setColor(AppColorRole role, Color color) async {
    _palette = _palette.withColor(role, color);
    notifyListeners();
    await _persist();
  }

  Future<void> reset() => applyPreset(AppThemePalette.presets.first);

  Future<void> _persist() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _preferenceKey,
      jsonEncode(_palette.toMap()),
    );
    if (!saved) {
      throw StateError('Tema ayarları cihaza kaydedilemedi.');
    }
  }
}
