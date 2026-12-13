import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foto_notlar/services/security_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('PIN ham metin olarak değil, türetilmiş özet olarak saklanır', () async {
    await SecurityService.setPin('1234');

    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString('user_pin_hash');

    expect(stored, isNotNull);
    expect(stored, isNot('1234'));
    expect(stored!.startsWith('pbkdf2-sha256\$'), isTrue);
    expect(preferences.getString('user_pin_salt'), isNotEmpty);
    expect(preferences.getBool('security_setup_completed'), isTrue);
  });

  test('doğru PIN kabul edilir, yanlış PIN reddedilir', () async {
    await SecurityService.setPin('1234');

    expect(await SecurityService.verifyPin('1234'), isTrue);
    expect(await SecurityService.verifyPin('4321'), isFalse);
  });

  test(
    'eski SHA-256 özeti doğrulama sonrası PBKDF2 biçimine yükseltilir',
    () async {
      const salt = 'abc123';
      final legacyHash = sha256.convert(utf8.encode('$salt:1234')).toString();
      SharedPreferences.setMockInitialValues({
        'user_pin_hash': legacyHash,
        'user_pin_salt': salt,
      });

      // Yanlış PIN eski özeti değiştirmemeli.
      expect(await SecurityService.verifyPin('4321'), isFalse);
      expect(
        (await SharedPreferences.getInstance()).getString('user_pin_hash'),
        legacyHash,
      );

      // Doğru PIN eski özeti yükseltmeli ve sonraki girişlerde çalışmalı.
      expect(await SecurityService.verifyPin('1234'), isTrue);
      final upgraded = (await SharedPreferences.getInstance()).getString(
        'user_pin_hash',
      );
      expect(upgraded, isNotNull);
      expect(upgraded!.startsWith('pbkdf2-sha256\$'), isTrue);
      expect(await SecurityService.verifyPin('1234'), isTrue);
    },
  );

  test(
    'PIN kaldırıldığında kayıt silinir ve doğrulama başarısız olur',
    () async {
      await SecurityService.setPin('1234');
      expect(await SecurityService.isPinSet(), isTrue);

      await SecurityService.removePin();

      expect(await SecurityService.isPinSet(), isFalse);
      expect(await SecurityService.verifyPin('1234'), isFalse);
    },
  );

  test(
    'otomatik kilit PIN ile varsayılan olarak açık ve 1 dakikadır',
    () async {
      expect(await SecurityService.isAutoLockEnabled(), isTrue);
      expect(await SecurityService.getAutoLockDelayMinutes(), 1);

      await SecurityService.setAutoLockEnabled(false);
      await SecurityService.setAutoLockDelayMinutes(5);

      expect(await SecurityService.isAutoLockEnabled(), isFalse);
      expect(await SecurityService.getAutoLockDelayMinutes(), 5);
    },
  );

  test('otomatik kilit yalnızca desteklenen gecikmeleri kabul eder', () async {
    await expectLater(
      SecurityService.setAutoLockDelayMinutes(2),
      throwsArgumentError,
    );
  });
}
