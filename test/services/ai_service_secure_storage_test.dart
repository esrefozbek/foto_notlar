import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/services/ai_service.dart';

void main() {
  late Map<String, String> secureValues;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    secureValues = <String, String>{};
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(
      secureValues,
    );
  });

  test(
    'eski Gemini anahtarını güvenli depoya taşır ve eski kopyayı siler',
    () async {
      SharedPreferences.setMockInitialValues({
        'user_gemini_api_key': 'legacy-secret',
      });

      expect(await AiService.getApiKey(), 'legacy-secret');
      expect(secureValues['user_gemini_api_key'], 'legacy-secret');
      expect(
        (await SharedPreferences.getInstance()).containsKey(
          'user_gemini_api_key',
        ),
        isFalse,
      );
    },
  );

  test('anahtarı sağlayıcıya özel güvenli depoda saklar', () async {
    await AiService.setApiKey('  provider-secret  ', providerId: 'openrouter');

    expect(secureValues['ai_api_key_openrouter'], 'provider-secret');
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        'ai_api_key_openrouter',
      ),
      isFalse,
    );
  });

  test('anahtarı güvenli depodan ve eski tercihlerden kaldırır', () async {
    secureValues['ai_api_key_openrouter'] = 'secure-secret';
    SharedPreferences.setMockInitialValues({
      'ai_api_key_openrouter': 'legacy-secret',
    });

    await AiService.removeApiKey(providerId: 'openrouter');

    expect(secureValues.containsKey('ai_api_key_openrouter'), isFalse);
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        'ai_api_key_openrouter',
      ),
      isFalse,
    );
  });
}
