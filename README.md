# Foto Notlar

Foto Notlar, medya eklenebilen kişisel notları yöneten bir Flutter uygulamasıdır.

## Mimari

Notlar özelliği Feature-First ve Clean Architecture katmanlarıyla yapılandırılır:

- `lib/features/notes/domain`: not entity'si, repository sözleşmesi ve use case'ler.
- `lib/features/notes/data`: Drift veritabanı, DAO, repository uygulamaları ve dosya deposu.

Not akışının ekranları `lib/features/notes/presentation/screens` altındadır.

## Yerel veri

Android ve iOS'ta not metaverileri Drift/SQLite veritabanında saklanır. Eski
JSON, SharedPreferences veya Base64 notları içe aktarılmaz; uygulama yeni
depolama düzeniyle temiz başlar.

Not metinleri uygulamanın belgeler dizinindeki `text/` altında; görseller,
sesler ve videolar `media/images/`, `media/audio/` ve `media/video/` altında;
PDF'ler `pdf/`, diğer ekler `documents/` altında tutulur. SQLite yalnızca
not alanlarını ve bu dosyalara referansları saklar. Kopyalama aynı dosya
referansını kullanır; dosya, son not referansı kaldırıldığında temizlenir.

Web'de not metaverileri SharedPreferences'ta, metin ve ekler IndexedDB'de
saklanır. AI isteği hazırlanırken gereken görsel, ses veya video içeriği
yalnızca istek için geçici olarak Base64'e çevrilir; uygulama veritabanında
ve dosya deposunda Base64 tutulmaz.

## Güvenlik

AI sağlayıcı API anahtarları platformun güvenli deposunda saklanır. Eski
sürümlerde SharedPreferences'ta bulunan anahtarlar, güvenli depoya başarıyla
yazıldıktan sonra otomatik olarak buraya taşınır. PIN ayarlıysa otomatik kilit
varsayılan olarak açıktır; Güvenlik & Kilit Ayarları'ndan hemen, 1, 5 veya 15
dakika gecikmesi seçilebilir.

## Geliştirme

```shell
flutter pub get
dart run build_runner build
flutter analyze
flutter test
```
