import 'bottom_bar_shadow_controller.dart';

/// Not içindeki fotoğraf kartlarının gölgesini ve köşe yarıçapını saklar.
///
/// Alt çubukla aynı ayar modelini ve aynı stüdyo sayfasını kullanır; yalnızca
/// depo anahtarı ve varsayılan değerleri farklıdır. Böylece çubukta beğenilen
/// bir gölge fotoğraflara tek dokunuşla taşınabilir.
class PhotoShadowController extends ShadowSettingsStore {
  PhotoShadowController._()
    : super(
        storageKey: 'photo_shadow_settings_v1',
        fallback: BottomBarShadowSettings.photoDefault,
      );

  static final PhotoShadowController instance = PhotoShadowController._();
}
