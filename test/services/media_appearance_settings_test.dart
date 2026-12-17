import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/services/media_spacing_controller.dart';
import 'package:foto_notlar/services/photo_shadow_controller.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('legacy spacing migrates to both types, then saves independently', () async {
    SharedPreferences.setMockInitialValues({'note_media_spacing_v1': 18.0});
    final controller = MediaSpacingController.instance;
    await controller.load();

    expect(controller.photoSpacing, 18);
    expect(controller.videoSpacing, 18);

    await controller.savePhoto(5);
    expect(controller.photoSpacing, 5);
    expect(controller.videoSpacing, 18);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getDouble('note_photo_spacing_v1'), 5);
    expect(preferences.getDouble('note_video_spacing_v1'), 18);
  });

  test('video shadow copies legacy setting once and becomes independent', () async {
    const legacy = '{"borderRadius":36,"opacity":0.3}';
    SharedPreferences.setMockInitialValues({'photo_shadow_settings_v1': legacy});
    final controller = VideoShadowController.instance;
    await controller.load();

    expect(controller.settings.borderRadius, 36);
    await controller.save(controller.settings.copyWith(borderRadius: 12));

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('photo_shadow_settings_v1'), legacy);
    final videoSettings = jsonDecode(
      preferences.getString('video_card_shadow_settings_v1')!,
    ) as Map<String, dynamic>;
    expect(videoSettings['borderRadius'], 12);
  });
}
