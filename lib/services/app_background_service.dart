import 'package:shared_preferences/shared_preferences.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';

class AppBackgroundService {
  AppBackgroundService._();

  static const _legacyPathKey = 'app_background_image_path';
  static const _homePathKey = 'home_background_image_path';
  static const _lockPathKey = 'lock_background_image_path';
  static String? cachedHomePath;
  static BackgroundDisplaySettings? cachedHomeDisplaySettings;

  static String _settingsPrefix(bool lockScreen) =>
      lockScreen ? 'lock_background_' : 'home_background_';

  static double _clampAxis(double value) => value.clamp(-1.0, 1.0).toDouble();

  static Future<BackgroundDisplaySettings> loadDisplaySettings({
    required bool lockScreen,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = _settingsPrefix(lockScreen);
    final legacyAlignment =
        preferences.getString('${prefix}alignment') ?? 'center';
    final storedOverlayMode =
        preferences.getString('${prefix}overlay_mode') ?? 'none';
    final settings = BackgroundDisplaySettings(
      opacity: (preferences.getDouble('${prefix}opacity') ?? 0.18)
          .clamp(0.0, 1.0)
          .toDouble(),
      fit: switch (preferences.getString('${prefix}fit')) {
        'contain' => 'contain',
        'fill' => 'fill',
        _ => 'cover',
      },
      alignmentX: _clampAxis(
        preferences.getDouble('${prefix}alignment_x') ?? 0,
      ),
      alignmentY: _clampAxis(
        preferences.getDouble('${prefix}alignment_y') ??
            switch (legacyAlignment) {
              'top' => -1.0,
              'bottom' => 1.0,
              _ => 0.0,
            },
      ),
      zoom: (preferences.getDouble('${prefix}zoom') ?? 1.0)
          .clamp(1.0, 3.0)
          .toDouble(),
      overlayMode: switch (storedOverlayMode) {
        'dark' => 'dark',
        'light' => 'light',
        _ => 'none',
      },
      overlayOpacity: (preferences.getDouble('${prefix}overlay_opacity') ?? 0)
          .clamp(0.0, 0.55)
          .toDouble(),
      blur: (preferences.getDouble('${prefix}blur') ?? 0)
          .clamp(0.0, 12.0)
          .toDouble(),
      blurredContainFill:
          preferences.getBool('${prefix}blurred_contain_fill') ?? false,
    );
    if (!lockScreen) cachedHomeDisplaySettings = settings;
    return settings;
  }

  static Future<void> saveDisplaySettings({
    required bool lockScreen,
    required BackgroundDisplaySettings settings,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = _settingsPrefix(lockScreen);
    await preferences.setDouble(
      '${prefix}opacity',
      settings.opacity.clamp(0.0, 1.0).toDouble(),
    );
    await preferences.setString('${prefix}fit', settings.fit);
    await preferences.setDouble(
      '${prefix}alignment_x',
      _clampAxis(settings.alignmentX),
    );
    await preferences.setDouble(
      '${prefix}alignment_y',
      _clampAxis(settings.alignmentY),
    );
    await preferences.setString(
      '${prefix}alignment',
      settings.alignmentY < -0.33
          ? 'top'
          : settings.alignmentY > 0.33
          ? 'bottom'
          : 'center',
    );
    await preferences.setDouble(
      '${prefix}zoom',
      settings.zoom.clamp(1.0, 3.0).toDouble(),
    );
    await preferences.setString(
      '${prefix}overlay_mode',
      const {'none', 'dark', 'light'}.contains(settings.overlayMode)
          ? settings.overlayMode
          : 'none',
    );
    await preferences.setDouble(
      '${prefix}overlay_opacity',
      settings.overlayOpacity.clamp(0.0, 0.55).toDouble(),
    );
    await preferences.setDouble(
      '${prefix}blur',
      settings.blur.clamp(0.0, 12.0).toDouble(),
    );
    await preferences.setBool(
      '${prefix}blurred_contain_fill',
      settings.blurredContainFill,
    );
    if (!lockScreen) cachedHomeDisplaySettings = settings;
  }

  static Future<String?> loadHomePath() async {
    cachedHomePath = await _loadPath(_homePathKey);
    return cachedHomePath;
  }

  static Future<String?> loadLockPath() => _loadPath(_lockPathKey);

  static Future<String?> _loadPath(String key) async {
    final preferences = await SharedPreferences.getInstance();
    var path = preferences.getString(key);
    if (path != null) return path;

    // Eski sürümlerde iki ekran tek tercihi paylaşıyordu. İlk okumada bu
    // tercihi her iki ekrana kopyalayarak kullanıcının mevcut görünümünü koru.
    final legacyPath = preferences.getString(_legacyPathKey);
    if (legacyPath == null || legacyPath.isEmpty) return null;
    await preferences.setString(_homePathKey, legacyPath);
    await preferences.setString(_lockPathKey, legacyPath);
    await preferences.remove(_legacyPathKey);
    return preferences.getString(key) ?? legacyPath;
  }

  static Future<void> saveHomePath(String path) async {
    await _savePath(_homePathKey, path);
    cachedHomePath = path;
  }

  static Future<void> saveLockPath(String path) =>
      _savePath(_lockPathKey, path);

  static Future<void> _savePath(String key, String path) async {
    final preferences = await SharedPreferences.getInstance();
    final oldPath = preferences.getString(key);
    final saved = await preferences.setString(key, path);
    if (!saved) throw StateError('Arka plan resmi kaydedilemedi.');
    await preferences.remove(_legacyPathKey);
    if (oldPath != null && oldPath != path) {
      final otherKey = key == _homePathKey ? _lockPathKey : _homePathKey;
      final otherPath = preferences.getString(otherKey);
      await NoteFileStorage.deleteUnreferenced({oldPath}, {?otherPath, path});
    }
  }

  static Future<void> clearHomePath() async {
    await _clearPath(_homePathKey);
    cachedHomePath = null;
  }

  static Future<void> clearLockPath() => _clearPath(_lockPathKey);

  static Future<void> _clearPath(String key) async {
    final preferences = await SharedPreferences.getInstance();
    final oldPath = preferences.getString(key);
    await preferences.remove(key);
    if (oldPath == null || oldPath.isEmpty) return;
    final otherKey = key == _homePathKey ? _lockPathKey : _homePathKey;
    final otherPath = preferences.getString(otherKey);
    await NoteFileStorage.deleteUnreferenced({oldPath}, {?otherPath});
  }
}

class BackgroundDisplaySettings {
  const BackgroundDisplaySettings({
    this.opacity = 0.18,
    this.fit = 'cover',
    this.alignmentX = 0,
    this.alignmentY = 0,
    this.zoom = 1,
    this.overlayMode = 'none',
    this.overlayOpacity = 0,
    this.blur = 0,
    this.blurredContainFill = false,
  });

  final double opacity;
  final String fit;
  final double alignmentX;
  final double alignmentY;
  final double zoom;
  final String overlayMode;
  final double overlayOpacity;
  final double blur;
  final bool blurredContainFill;

  BackgroundDisplaySettings copyWith({
    double? opacity,
    String? fit,
    double? alignmentX,
    double? alignmentY,
    double? zoom,
    String? overlayMode,
    double? overlayOpacity,
    double? blur,
    bool? blurredContainFill,
  }) => BackgroundDisplaySettings(
    opacity: opacity ?? this.opacity,
    fit: fit ?? this.fit,
    alignmentX: alignmentX ?? this.alignmentX,
    alignmentY: alignmentY ?? this.alignmentY,
    zoom: zoom ?? this.zoom,
    overlayMode: overlayMode ?? this.overlayMode,
    overlayOpacity: overlayOpacity ?? this.overlayOpacity,
    blur: blur ?? this.blur,
    blurredContainFill: blurredContainFill ?? this.blurredContainFill,
  );
}
