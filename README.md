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
varsayılan olarak açıktır; Güvenlik & Kilit Ayarları'nda dakika elle girilebilir
veya slider ile yaklaşık ayarlanabilir. Aralık 0–1440 dakikadır; 0 hemen kilitler.

## Arka plan görselleri

Ana sayfa ve kilit/PIN ekranı arka planları ayrı ayrı ayarlanabilir. Görünüm
ayarlarında opaklık ve sığdırma türüne ek olarak 3×3 odak noktası, önizlemede
sürükleme ve yakınlaştırma, koyu/açık okunabilirlik katmanı, blur ve `contain`
modunda bulanık dolgu seçenekleri bulunur. Ayarlar SharedPreferences'ta saklanır;
eski sürümlerdeki üst/orta/alt dikey konum tercihleri yükleme sırasında korunur.
Ana sayfa görselinin efektleri arşiv ve AI indeks ekranlarında da aynı uygulanır.

## AI prompt kütüphanesi

AI ayarlarında Prompt kütüphanesi üzerinden prompt eklenebilir, düzenlenebilir,
silinebilir ve etkinleştirilebilir. İlk açılışta düzenlenebilir "Genel not
analizi" varsayılan promptu kütüphaneye eklenir. Her prompt tüm içeriklere veya
fotoğraf, video, PDF, ses ve metin belgesi kategorilerinden birine atanır. Etkin
promptlar analiz sırasında nota ekli içerik türleriyle eşleştirilip Gemini ve
OpenAI uyumlu sağlayıcıların talimatlarına eklenir. Birden fazla kategori
eşleşirse uygun promptların tamamı uygulanır. AI servisi analiz promptlarını
doğrudan içermez; talimatları yalnızca bu kütüphaneden alır. Kütüphane
SharedPreferences'ta yerel olarak saklanır. Eski sürümdeki tek özel prompt,
ilk yüklemede kütüphaneye taşınır ve varsayılan prompt, eski davranışı korumak
için devre dışı başlatılır.

AI motoru ayarlarında belirlenen etiket sayısı bütün etkin promptlara zorunlu
talimat olarak eklenir; `ETİKETLER:` satırında tam bu sayıda etiket istenir.
Prompt metninde `{keywordCount}` yer tutucusu kullanılırsa analiz sırasında
gerçek ayar değeriyle değiştirilir. Prompt düzenleyicideki token düğmesi bunu
imleç konumuna ekler; tokenı yazmak zorunlu değildir.
## Fotoğraf ve video görünümü

Not içindeki fotoğraf ve video bölümleri ayrı ayrı liste veya yatay kart şeridi
olarak gösterilebilir; seçim not verisinde saklanır. Boyut, köşe/gölge ve aralık
tercihleri fotoğraflar ile videolar için bağımsız tutulur. Görünüm sayfasındaki
hedef seçimi yalnızca seçilen medya türünü, “Tümü” ise ikisini birden günceller.
Eski ortak köşe/gölge ve aralık tercihleri ilk yüklemede video ayarlarına da
kopyalanarak mevcut görünüm korunur. Normal fotoğraflara arka plan görsellerinin
okunabilirlik katmanı uygulanmaz; bu katman yalnızca arka plan görseline aittir.

## Geliştirme

```shell
flutter pub get
dart run build_runner build
flutter analyze
flutter test
```
