import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Liste satırındaki fotoğraf/video küçük görselinin köşe biçimi.
enum MediaThumbnailCorner { sharp, soft, circle }

/// Liste düzenindeki medya kartlarının (fotoğraf / video) yüzey görünümü.
@immutable
class MediaListCardAppearance {
  const MediaListCardAppearance({
    this.frosted = true,
    this.opacity = 0.6,
    this.thumbnailSize = defaultThumbnailSize,
    this.thumbnailCorner = MediaThumbnailCorner.soft,
  });

  static const double minThumbnailSize = 40;
  static const double maxThumbnailSize = 160;
  static const double defaultThumbnailSize = 72;

  /// `true`: buzlu cam (arka planı bulanıklaştıran yarı saydam yüzey).
  /// `false`: mat (bulanıklık olmadan düz yüzey).
  final bool frosted;

  /// Kart dolgusunun opaklığı (0.0 tamamen saydam – 1.0 tamamen opak).
  final double opacity;

  /// Liste satırındaki küçük görselin kenar uzunluğu (px).
  final double thumbnailSize;

  /// Küçük görselin köşe biçimi: keskin, yumuşak veya daire.
  final MediaThumbnailCorner thumbnailCorner;

  /// [thumbnailSize] değerine göre küçük görselin köşe yarıçapı.
  double get thumbnailRadius => switch (thumbnailCorner) {
    MediaThumbnailCorner.sharp => 0,
    MediaThumbnailCorner.soft => (thumbnailSize * 0.16).clamp(8.0, 24.0),
    MediaThumbnailCorner.circle => thumbnailSize / 2,
  };

  static const MediaListCardAppearance defaults = MediaListCardAppearance();

  MediaListCardAppearance copyWith({
    bool? frosted,
    double? opacity,
    double? thumbnailSize,
    MediaThumbnailCorner? thumbnailCorner,
  }) {
    return MediaListCardAppearance(
      frosted: frosted ?? this.frosted,
      opacity: (opacity ?? this.opacity).clamp(0.0, 1.0).toDouble(),
      thumbnailSize: (thumbnailSize ?? this.thumbnailSize)
          .clamp(minThumbnailSize, maxThumbnailSize)
          .toDouble(),
      thumbnailCorner: thumbnailCorner ?? this.thumbnailCorner,
    );
  }

  Map<String, dynamic> toJson() => {
    'frosted': frosted,
    'opacity': opacity,
    'thumbnailSize': thumbnailSize,
    'thumbnailCorner': thumbnailCorner.name,
  };

  factory MediaListCardAppearance.fromJson(Map<String, dynamic> json) {
    final rawOpacity = json['opacity'];
    final rawThumbnailSize = json['thumbnailSize'];
    final rawCorner = json['thumbnailCorner'];
    return MediaListCardAppearance(
      frosted: json['frosted'] is bool ? json['frosted'] as bool : true,
      opacity: rawOpacity is num
          ? rawOpacity.toDouble().clamp(0.0, 1.0).toDouble()
          : defaults.opacity,
      thumbnailSize: rawThumbnailSize is num
          ? rawThumbnailSize
                .toDouble()
                .clamp(minThumbnailSize, maxThumbnailSize)
                .toDouble()
          : defaults.thumbnailSize,
      thumbnailCorner: MediaThumbnailCorner.values.firstWhere(
        (value) => value.name == rawCorner,
        orElse: () => defaults.thumbnailCorner,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaListCardAppearance &&
          other.frosted == frosted &&
          other.opacity == opacity &&
          other.thumbnailSize == thumbnailSize &&
          other.thumbnailCorner == thumbnailCorner;

  @override
  int get hashCode =>
      Object.hash(frosted, opacity, thumbnailSize, thumbnailCorner);
}

/// Fotoğraf ve video liste kartlarının görünümünü bağımsız olarak saklar.
class MediaListAppearanceController extends ChangeNotifier {
  MediaListAppearanceController._();

  static final MediaListAppearanceController instance =
      MediaListAppearanceController._();

  static const String _photoStorageKey = 'photo_list_card_appearance_v1';
  static const String _videoStorageKey = 'video_list_card_appearance_v1';

  MediaListCardAppearance _photo = MediaListCardAppearance.defaults;
  MediaListCardAppearance _video = MediaListCardAppearance.defaults;

  MediaListCardAppearance get photoSettings => _photo;
  MediaListCardAppearance get videoSettings => _video;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _photo = _decode(preferences.getString(_photoStorageKey));
    _video = _decode(preferences.getString(_videoStorageKey));
    notifyListeners();
  }

  MediaListCardAppearance _decode(String? raw) {
    if (raw == null) return MediaListCardAppearance.defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return MediaListCardAppearance.fromJson(decoded);
      }
    } catch (_) {
      // Bozuk kayıt varsayılana düşer.
    }
    return MediaListCardAppearance.defaults;
  }

  Future<void> savePhoto(MediaListCardAppearance value) async {
    _photo = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_photoStorageKey, jsonEncode(value.toJson()));
  }

  Future<void> saveVideo(MediaListCardAppearance value) async {
    _video = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_videoStorageKey, jsonEncode(value.toJson()));
  }
}
