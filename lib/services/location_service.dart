import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../features/notes/domain/entities/note.dart';

/// Konum alınamadığında kullanıcıya gösterilecek açıklayıcı hata.
class LocationServiceException implements Exception {
  const LocationServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocationService {
  const LocationService._();

  /// Cihazın mevcut konumunu GPS'ten alır ve notta saklanacak
  /// [LocationItem] nesnesine dönüştürür.
  static Future<LocationItem> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationServiceException(
        'Konum servisi kapalı. Lütfen cihaz ayarlarından konumu açın.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationServiceException(
        'Konum izni kalıcı olarak reddedildi. Uygulama ayarlarından izin verin.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const LocationServiceException(
        'Konum izni verilmedi. Mevcut konum alınamadı.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );

    return LocationItem(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      altitude: position.altitude,
      heading: position.heading,
      speed: position.speed,
      capturedAt: position.timestamp,
    );
  }

  /// Konumu Google Maps uygulamasında/sitesinde açar.
  static Future<bool> openInGoogleMaps(LocationItem location) async {
    final uri = location.googleMapsUri;
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return true;
    } catch (_) {
      // Web'de externalApplication desteklenmeyebilir; aşağıdaki
      // platformDefault denemesi tarayıcıda yeni sekme açar.
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      return false;
    }
  }

  /// Kullanıcıyı cihazın konum ayarlarına götürür.
  static Future<void> openLocationSettings() =>
      Geolocator.openLocationSettings();

  /// Kullanıcıyı uygulamanın izin ayarlarına götürür.
  static Future<void> openAppSettings() => Geolocator.openAppSettings();
}
