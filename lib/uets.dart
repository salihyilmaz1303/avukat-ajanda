// UETS (Ulusal Elektronik Tebligat) sayfasından okunan metinden
// tebligatları ayıklar. Sayfa yapısı kullanıcıyla birlikte netleştirilecek;
// şimdilik satır bazlı, esas numarası ve tarihe dayalı genel bir çözümleme.

import 'models.dart';

class UetsTebligat {
  final String satir;
  final DateTime tarih; // UETS'ye ulaşma (gönderim) tarihi
  final String? esasNo; // ör. 2026/123
  final String? dosyaId; // eşleşen dosya
  final String ozet;
  UetsTebligat({
    required this.satir,
    required this.tarih,
    this.esasNo,
    this.dosyaId,
    required this.ozet,
  });
}

final _tarihRe = RegExp(r'(\d{1,2})[./-](\d{1,2})[./-](\d{4})');
final _esasRe = RegExp(r'(\d{4})\s*/\s*(\d{1,7})');

String? _esasAnahtar(String s) {
  final m = _esasRe.firstMatch(s);
  return m == null ? null : '${m.group(1)}/${int.parse(m.group(2)!)}';
}

/// Metni satır satır tarar: içinde tarih geçen her satır (veya tablo
/// satırı) bir tebligat adayıdır. Esas numarası bir dosyayla eşleşirse
/// dosya önerilir.
List<UetsTebligat> uetsCozumle(String metin, List<Dosya> dosyalar) {
  final dosyaEsas = <String, String>{};
  for (final d in dosyalar) {
    final k = _esasAnahtar(d.esasNo);
    if (k != null) dosyaEsas[k] = d.id;
  }
  final sonuc = <UetsTebligat>[];
  final gorulen = <String>{};
  final satirlar = metin
      .replaceAll('\r', '')
      .split('\n')
      .map((s) => s.replaceAll(RegExp(r'[\t ]+'), ' ').trim())
      .where((s) => s.length >= 8)
      .toList();
  for (var i = 0; i < satirlar.length; i++) {
    final s = satirlar[i];
    final tm = _tarihRe.firstMatch(s);
    if (tm == null) continue;
    final g = int.parse(tm.group(1)!),
        a = int.parse(tm.group(2)!),
        y = int.parse(tm.group(3)!);
    if (a < 1 || a > 12 || g < 1 || g > 31 || y < 2000) continue;
    // Tablo hücreleri ayrı satırlara düştüyse komşu satırlara da bak
    final cevre = [
      s,
      if (i + 1 < satirlar.length) satirlar[i + 1],
      if (i > 0) satirlar[i - 1],
    ].join(' ');
    final esas = _esasAnahtar(s) ?? _esasAnahtar(cevre);
    final anahtar = '$s|$esas';
    if (!gorulen.add(anahtar)) continue;
    final ozet = s.replaceAll(_tarihRe, '').replaceAll(RegExp(r'\s+'), ' ');
    sonuc.add(
      UetsTebligat(
        satir: s,
        tarih: DateTime(y, a, g),
        esasNo: esas,
        dosyaId: esas == null ? null : dosyaEsas[esas],
        ozet: ozet.trim().isEmpty ? s : ozet.trim(),
      ),
    );
  }
  // Önce dosyayla eşleşenler, sonra yeniden eskiye
  sonuc.sort((a, b) {
    if ((a.dosyaId == null) != (b.dosyaId == null)) {
      return a.dosyaId == null ? 1 : -1;
    }
    return b.tarih.compareTo(a.tarih);
  });
  return sonuc;
}
