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

  static Future<BackgroundDisplaySettings> loadDisplaySettings({
    required bool lockScreen,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = _settingsPrefix(lockScreen);
    final settings = BackgroundDisplaySettings(
      opacity: preferences.getDouble('${prefix}opacity') ?? 0.18,
      fit: preferences.getString('${prefix}fit') ?? 'cover',
      alignment: preferences.getString('${prefix}alignment') ?? 'center',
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
      settings.opacity.clamp(0.0, 1.0),
    );
    await preferences.setString('${prefix}fit', settings.fit);
    await preferences.setString('${prefix}alignment', settings.alignment);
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
    this.alignment = 'center',
  });

  final double opacity;
  final String fit;
  final String alignment;
}
