import 'dart:math' as math;

/// Medya kartlarının (fotoğraf/video) yuvarlatılmış köşelerine yerleştirilen
/// bindirmelerin (AI rozeti, menü düğmesi, seçim göstergesi…) güvenli iç
/// boşluğunu hesaplayan yardımcılar.
///
/// Köşe yarıçapı büyüdükçe (ör. "Daire yap") sabit bir iç boşluk bindirmeyi
/// yuvarlatılmış alanın dışına taşırıyordu. Buradaki hesap, bindirmeyi kartın
/// görünen yuvarlatılmış sınırının içinde ve kenardan [margin] uzakta tutar.

double _cappedRadius(double radius, double width, double height) =>
    radius.clamp(0.0, math.min(width, height) / 2);

/// Dairesel bindirme için köşeden gereken en küçük iç boşluk.
///
/// [radius] kartın o köşesinin yarıçapı, [overlayDiameter] bindirmenin çapı,
/// [margin] bindirme ile kart kenarı arasında istenen en küçük boşluktur.
/// Sonuç, bindirmenin sol/üst (ya da sağ/üst) kenarına verilecek uzaklıktır.
double mediaCircularOverlayInset({
  required double radius,
  required double cardWidth,
  required double cardHeight,
  required double overlayDiameter,
  double margin = 8,
}) {
  final r = _cappedRadius(radius, cardWidth, cardHeight);
  final half = overlayDiameter / 2;
  final straight = half + margin;
  if (r <= straight) return margin;
  // Bindirme dairesi yuvarlak köşe yayının içinde kalsın diye merkezi, yay
  // merkezine en fazla (r - half - margin) uzaklıkta durabilir. Köşe
  // karesinin 45° çaprazı boyunca bu, merkezin köşeden
  // r - (r - half - margin) / √2 uzaklıkta olması demektir.
  return (r - half - (r - straight) / math.sqrt2).clamp(margin, r);
}

/// Köşeye oturan dikdörtgen/ilaç (pill) biçimli bindirme için iç boşluk.
///
/// [margin] kadar dış boşluk bırakır; kabın köşe yayından dışarı taşmaması
/// için yayın 45° noktasına göre hesaplanır.
double mediaBoxOverlayInset({
  required double radius,
  required double cardWidth,
  required double cardHeight,
  double margin = 8,
}) {
  final r = _cappedRadius(radius, cardWidth, cardHeight);
  if (r <= margin) return margin;
  return (r - (r - margin) / math.sqrt2).clamp(margin, r);
}
