import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SecurityService {
  static const String _pinHashKey = 'user_pin_hash';
  static const String _pinSaltKey = 'user_pin_salt';
  static const String _biometricsKey = 'biometrics_enabled';
  static const String _securitySetupCompletedKey = 'security_setup_completed';
  static const String _autoLockEnabledKey = 'auto_lock_enabled';
  static const String _autoLockDelayMinutesKey = 'auto_lock_delay_minutes';
  static const int maxAutoLockDelayMinutes = 1440;
  static const int defaultAutoLockDelayMinutes = 1;

  /// Kayıtlı PIN özetlerinin biçim imzası.
  ///
  /// Değer `<algoritma>$<iterasyon>$<hex özet>` olarak saklanır. Eski
  /// sürümlerde tuzlu tek tur SHA-256 özeti tutuluyordu; o biçim imzasızdır ve
  /// yalnızca doğrulama sonrası otomatik yükseltme için okunur.
  static const String _pinAlgorithm = 'pbkdf2-sha256';
  static const int _pinIterations = 120000;
  static final Pbkdf2 _pinKdf = Pbkdf2.hmacSha256(
    iterations: _pinIterations,
    bits: 256,
  );

  static final LocalAuthentication _auth = LocalAuthentication();

  static String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Eski sürümlerdeki tuzlu tek tur SHA-256 özeti (yalnızca yükseltme için).
  static String _legacyHashPin(String pin, [String? salt]) {
    final input = (salt != null && salt.isNotEmpty) ? '$salt:$pin' : pin;
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  /// PIN'i PBKDF2/HMAC-SHA256 ile türetir; sonucu hex metne çevirir.
  static Future<String> _derivePinHash(
    String pin,
    String salt, {
    int? iterations,
  }) async {
    final kdf = iterations == null || iterations == _pinIterations
        ? _pinKdf
        : Pbkdf2.hmacSha256(iterations: iterations, bits: 256);
    final key = await kdf.deriveKeyFromPassword(
      password: pin,
      nonce: utf8.encode(salt),
    );
    final bytes = await key.extractBytes();
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<String> _encodedPinHash(String pin, String salt) async {
    final derived = await _derivePinHash(pin, salt);
    return '$_pinAlgorithm\$$_pinIterations\$$derived';
  }

  /// Sabit süreli karşılaştırma: özetlerin uzunluğu dışındaki farklar
  /// zamanlama bilgisi sızdırmasın.
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  /// Güvenlik kurulumu yapıldı mı kontrol et
  static Future<bool> isSetupCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_securitySetupCompletedKey) ?? false;
  }

  /// Kayıtlı bir PIN var mı?
  static Future<bool> isPinSet() async {
    final prefs = await SharedPreferences.getInstance();
    final hash = prefs.getString(_pinHashKey);
    return hash != null && hash.isNotEmpty;
  }

  /// Yeni PIN kaydet (rastgele tuz ile hash'lenir)
  static Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final salt = _generateSalt();
    await prefs.setString(_pinSaltKey, salt);
    await prefs.setString(_pinHashKey, await _encodedPinHash(pin, salt));
    await prefs.setBool(_securitySetupCompletedKey, true);
  }

  /// Girilen PIN'i doğrula (eski SHA-256 özeti varsa otomatik yükseltir)
  static Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final storedHash = prefs.getString(_pinHashKey);
    if (storedHash == null || storedHash.isEmpty) return false;

    final salt = prefs.getString(_pinSaltKey) ?? '';

    if (storedHash.startsWith('$_pinAlgorithm\$')) {
      final parts = storedHash.split('\$');
      if (parts.length != 3) return false;
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations < 1) return false;
      final derived = await _derivePinHash(pin, salt, iterations: iterations);
      return _constantTimeEquals(derived, parts[2]);
    }

    // Eski biçim: tuzlu tek tur SHA-256.
    final legacyValid = _constantTimeEquals(
      storedHash,
      _legacyHashPin(pin, salt),
    );
    if (!legacyValid) return false;

    final upgradedSalt = salt.isEmpty ? _generateSalt() : salt;
    await prefs.setString(_pinSaltKey, upgradedSalt);
    await prefs.setString(
      _pinHashKey,
      await _encodedPinHash(pin, upgradedSalt),
    );
    return true;
  }

  /// Kilidi sıfırla / kapat
  static Future<void> removePin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinHashKey);
    await prefs.remove(_pinSaltKey);
    await prefs.remove(_biometricsKey);
    await prefs.remove(_autoLockEnabledKey);
    await prefs.remove(_autoLockDelayMinutesKey);
    await prefs.setBool(_securitySetupCompletedKey, false);
  }

  /// PIN varsa uygulama arka plana gittikten sonra otomatik kilitle.
  static Future<bool> isAutoLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoLockEnabledKey) ?? true;
  }

  static Future<void> setAutoLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoLockEnabledKey, enabled);
  }

  /// Arka planda kalma süresi dakikada; 0 değeri hemen kilitle anlamına gelir.
  static Future<int> getAutoLockDelayMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    final minutes =
        prefs.getInt(_autoLockDelayMinutesKey) ?? defaultAutoLockDelayMinutes;
    if (minutes >= 0 && minutes <= maxAutoLockDelayMinutes) return minutes;

    await prefs.setInt(_autoLockDelayMinutesKey, defaultAutoLockDelayMinutes);
    return defaultAutoLockDelayMinutes;
  }

  static Future<void> setAutoLockDelayMinutes(int minutes) async {
    if (minutes < 0 || minutes > maxAutoLockDelayMinutes) {
      throw ArgumentError.value(
        minutes,
        'minutes',
        '0 ile $maxAutoLockDelayMinutes dakika arasında olmalı',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_autoLockDelayMinutesKey, minutes);
  }

  /// Cihazda parmak izi / biyometrik sensör var mı?
  static Future<bool> isBiometricsAvailable() async {
    if (kIsWeb) return false;
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck && isSupported;
    } catch (_) {
      return false;
    }
  }

  /// Parmak izi kullanımı kullanıcı tarafından açılmış mı?
  static Future<bool> isBiometricsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricsKey) ?? false;
  }

  /// Parmak izi kullanım tercihini kaydet
  static Future<void> setBiometricsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricsKey, enabled);
  }

  /// Parmak iziyle kimlik doğrula
  static Future<bool> authenticateWithBiometrics() async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: 'Fotoğraflı Notlar uygulamasını açmak için parmak izinizi doğrulayın',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
