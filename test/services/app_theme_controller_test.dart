import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:foto_notlar/services/app_theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final controller = AppThemeController.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await controller.reset();
  });

  test('preset and custom colors persist across app starts', () async {
    await controller.applyPreset(AppThemePalette.presets[1]);
    await controller.setColor(AppColorRole.accent, const Color(0xFF123456));

    final preferences = await SharedPreferences.getInstance();
    final saved = jsonDecode(
      preferences.getString('app_theme_palette_v1')!,
    ) as Map<String, dynamic>;
    expect(saved['name'], 'Okyanus');
    expect(saved['accent'], 0xFF123456);

    await controller.reset();
    await preferences.setString('app_theme_palette_v1', jsonEncode(saved));
    await controller.load();

    expect(controller.palette.name, 'Okyanus');
    expect(controller.palette.accent, const Color(0xFF123456));
  });
}
