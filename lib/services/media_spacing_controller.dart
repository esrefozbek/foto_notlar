import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fotoğraf ve video şeritlerinde kartlar arasında bırakılacak boşluk.
const int kMediaSpacingMin = 0;
const int kMediaSpacingMax = 48;
const int kMediaSpacingDefault = 12;

/// Fotoğraf ve video şeritlerinin aralıklarını bağımsız olarak saklar.
/// Eski tekil değer ilk yüklemede iki türe de kopyalanır.
class MediaSpacingController extends ChangeNotifier {
  MediaSpacingController._();

  static final MediaSpacingController instance = MediaSpacingController._();

  static const String _legacyStorageKey = 'note_media_spacing_v1';
  static const String _photoStorageKey = 'note_photo_spacing_v1';
  static const String _videoStorageKey = 'note_video_spacing_v1';

  double _photoSpacing = kMediaSpacingDefault.toDouble();
  double _videoSpacing = kMediaSpacingDefault.toDouble();

  double get photoSpacing => _photoSpacing;
  double get videoSpacing => _videoSpacing;

  /// Backward-compatible alias for older photo-only call sites.
  double get spacing => _photoSpacing;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final legacy = preferences.getDouble(_legacyStorageKey);
    final savedPhoto = preferences.getDouble(_photoStorageKey);
    final savedVideo = preferences.getDouble(_videoStorageKey);
    _photoSpacing = _clamp(
      savedPhoto ?? legacy ?? _photoSpacing,
    );
    _videoSpacing = _clamp(
      savedVideo ?? legacy ?? _videoSpacing,
    );
    if (legacy != null) {
      if (savedPhoto == null) {
        await preferences.setDouble(_photoStorageKey, _photoSpacing);
      }
      if (savedVideo == null) {
        await preferences.setDouble(_videoStorageKey, _videoSpacing);
      }
    }
    notifyListeners();
  }

  /// Legacy API: deliberately update both media types.
  Future<void> save(double value) async {
    final clamped = _clamp(value);
    _photoSpacing = clamped;
    _videoSpacing = clamped;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_photoStorageKey, clamped);
    await preferences.setDouble(_videoStorageKey, clamped);
    await preferences.setDouble(_legacyStorageKey, clamped);
  }

  Future<void> savePhoto(double value) async {
    _photoSpacing = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_photoStorageKey, _photoSpacing);
  }

  Future<void> saveVideo(double value) async {
    _videoSpacing = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_videoStorageKey, _videoSpacing);
  }

  double _clamp(double value) =>
      value.clamp(kMediaSpacingMin.toDouble(), kMediaSpacingMax.toDouble());
}
