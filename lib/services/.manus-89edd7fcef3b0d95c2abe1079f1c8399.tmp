import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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

/// Video kartlarının köşe ve gölge tercihleri. İlk yüklemede eski ortak
/// fotoğraf ayarını kopyalar; sonraki değişiklikler bağımsız saklanır.
class VideoShadowController extends ShadowSettingsStore {
  VideoShadowController._()
    : super(
        storageKey: 'video_card_shadow_settings_v1',
        fallback: BottomBarShadowSettings.photoDefault,
      );

  static final VideoShadowController instance = VideoShadowController._();

  @override
  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getString(storageKey) != null) {
      await super.load();
      return;
    }
    final legacy = preferences.getString('photo_shadow_settings_v1');
    if (legacy == null) {
      await super.load();
      return;
    }
    try {
      final decoded = jsonDecode(legacy);
      if (decoded is Map<String, dynamic>) {
        await save(
          PhotoShadowLimits.clamp(BottomBarShadowSettings.fromJson(decoded)),
        );
        return;
      }
    } catch (_) {
      // Bozuk eski kayıt için varsayılana düş.
    }
    await super.load();
  }
}
