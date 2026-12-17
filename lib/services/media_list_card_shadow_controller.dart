import 'bottom_bar_shadow_controller.dart';

/// Liste düzenindeki fotoğraf satırlarının köşe ve gölgesi.
///
/// Şerit/kart düzenindeki fotoğraf kartlarından bağımsızdır; böylece aynı
/// fotoğraf için kart gölgesi ile liste dikdörtgeninin gölgesi ayrı
/// ayarlanabilir.
class PhotoListCardShadowController extends ShadowSettingsStore {
  PhotoListCardShadowController._()
    : super(
        storageKey: 'photo_list_card_shadow_v1',
        fallback: BottomBarShadowSettings.photoDefault,
      );

  static final PhotoListCardShadowController instance =
      PhotoListCardShadowController._();
}

/// Liste düzenindeki video satırlarının köşe ve gölgesi.
class VideoListCardShadowController extends ShadowSettingsStore {
  VideoListCardShadowController._()
    : super(
        storageKey: 'video_list_card_shadow_v1',
        fallback: BottomBarShadowSettings.photoDefault,
      );

  static final VideoListCardShadowController instance =
      VideoListCardShadowController._();
}
