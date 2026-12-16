import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fotoğraf ve video şeritlerinde kartlar arasında bırakılacak boşluk.
const int kMediaSpacingMin = 0;
const int kMediaSpacingMax = 48;
const int kMediaSpacingDefault = 12;

/// Not içindeki medya şeritlerinin (fotoğraf ve video) kart aralığını
/// tek yerden yönetir.
///
/// Değer `SharedPreferences` içinde saklanır; "Fotoğraf görünümü"
/// sayfasından değiştirildiğinde açık notlar da dinleyici sayesinde
/// anında güncellenir.
class MediaSpacingController extends ChangeNotifier {
  MediaSpacingController._();

  static final MediaSpacingController instance = MediaSpacingController._();

  static const String _storageKey = 'note_media_spacing_v1';

  double _spacing = kMediaSpacingDefault.toDouble();

  /// Kartlar arası boşluk (px).
  double get spacing => _spacing;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getDouble(_storageKey);
    if (stored != null) {
      _spacing = _clamp(stored);
    }
    notifyListeners();
  }

  Future<void> save(double value) async {
    _spacing = _clamp(value);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_storageKey, _spacing);
  }

  double _clamp(double value) =>
      value.clamp(kMediaSpacingMin.toDouble(), kMediaSpacingMax.toDouble());
}
