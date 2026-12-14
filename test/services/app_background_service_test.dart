import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/services/app_background_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('eski dikey hizalama yeni eksen ayarına aktarılır', () async {
    SharedPreferences.setMockInitialValues({
      'home_background_alignment': 'top',
      'home_background_fit': 'contain',
      'home_background_opacity': 0.42,
    });

    final settings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );

    expect(settings.alignmentX, 0);
    expect(settings.alignmentY, -1);
    expect(settings.fit, 'contain');
    expect(settings.opacity, 0.42);
    expect(settings.zoom, 1);
    expect(settings.overlayMode, 'none');
    expect(settings.overlayOpacity, 0);
    expect(settings.blur, 0);
    expect(settings.blurredContainFill, isFalse);
  });

  test('yeni görüntü ayarlarının tamamı kaydedilip geri yüklenir', () async {
    const expected = BackgroundDisplaySettings(
      opacity: 0.72,
      fit: 'contain',
      alignmentX: 0.8,
      alignmentY: -0.5,
      zoom: 2.2,
      overlayMode: 'dark',
      overlayOpacity: 0.35,
      blur: 6,
      blurredContainFill: true,
    );

    await AppBackgroundService.saveDisplaySettings(
      lockScreen: false,
      settings: expected,
    );
    final actual = await AppBackgroundService.loadDisplaySettings(
      lockScreen: false,
    );

    expect(actual.opacity, expected.opacity);
    expect(actual.fit, expected.fit);
    expect(actual.alignmentX, expected.alignmentX);
    expect(actual.alignmentY, expected.alignmentY);
    expect(actual.zoom, expected.zoom);
    expect(actual.overlayMode, expected.overlayMode);
    expect(actual.overlayOpacity, expected.overlayOpacity);
    expect(actual.blur, expected.blur);
    expect(actual.blurredContainFill, expected.blurredContainFill);
  });

  test(
    'kaydetme sırasında geçersiz sınır değerleri güvenli aralığa alınır',
    () async {
      await AppBackgroundService.saveDisplaySettings(
        lockScreen: true,
        settings: const BackgroundDisplaySettings(
          opacity: 2,
          alignmentX: -4,
          alignmentY: 4,
          zoom: 8,
          overlayMode: 'unsupported',
          overlayOpacity: 1,
          blur: 24,
        ),
      );
      final actual = await AppBackgroundService.loadDisplaySettings(
        lockScreen: true,
      );

      expect(actual.opacity, 1);
      expect(actual.alignmentX, -1);
      expect(actual.alignmentY, 1);
      expect(actual.zoom, 3);
      expect(actual.overlayMode, 'none');
      expect(actual.overlayOpacity, 0.55);
      expect(actual.blur, 12);
    },
  );
}
