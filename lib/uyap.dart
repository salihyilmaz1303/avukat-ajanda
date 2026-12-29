// UYAP Avukat Portalı sayfasından okunan metinden dosya ve duruşma
// bilgilerini ayıklar. Sayfa yapısı kullanıcıyla birlikte netleştirilecek;
// şimdilik esas numarası, mahkeme adı ve tarih-saat örüntülerine dayanır.

import 'models.dart';

class UyapDosya {
  final String esasNo; // 2026/123 Esas
  final String mahkeme;
  final List<DateTime> durusmalar;
  final String? dosyaId; // uygulamadaki eşleşen dosya
  final String satir;
  UyapDosya({
    required this.esasNo,
    required this.mahkeme,
    required this.durusmalar,
    required this.dosyaId,
    required this.satir,
  });
}

final _esasRe = RegExp(
  r'(\d{4})\s*/\s*(\d{1,7})(\s*(Esas|E\.|Talimat|Değişik İş|D\.İş))?',
);
final _tarihSaatRe = RegExp(
  r'(\d{1,2})[./-](\d{1,2})[./-](\d{4})(?:\s*(?:saat)?\s*(\d{1,2})[:.](\d{2}))?',
);
final _mahkemeRe = RegExp(
  r"([A-ZÇĞİÖŞÜ0-9][A-Za-zÇĞİÖŞÜçğıöşü0-9 .'\-]{3,90}?(Mahkemesi|MAHKEMESİ|Dairesi|DAİRESİ|Müdürlüğü|MÜDÜRLÜĞÜ|Savcılığı|SAVCILIĞI|Başsavcılığı|BAŞSAVCILIĞI))",
);

String? esasAnahtar(String s) {
  final m = _esasRe.firstMatch(s);
  return m == null ? null : '${m.group(1)}/${int.parse(m.group(2)!)}';
}

String _kucuk(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

/// Mahkeme adlarını kabaca karşılaştırmak için sadeleştirir.
String _mahkemeAnahtar(String m) =>
    _kucuk(m)
        .replaceAll('müdürlüğü', 'dairesi')
        .replaceAll('mahkemesi', '')
        .replaceAll(RegExp(r'[^a-zçğıöşü0-9]'), '');

List<UyapDosya> uyapCozumle(String metin, List<Dosya> dosyalar) {
  final satirlar = metin
      .replaceAll('\r', '')
      .split('\n')
      .map((s) => s.replaceAll(RegExp(r'[\t ]+'), ' ').trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final sonuc = <String, UyapDosya>{};
  String? sonMahkeme;
  for (var i = 0; i < satirlar.length; i++) {
    final s = satirlar[i];
    final mm = _mahkemeRe.firstMatch(s);
    if (mm != null) sonMahkeme = mm.group(1)!.trim();
    final esas = esasAnahtar(s);
    if (esas == null) continue;
    // Bu satır ve tablo hücreleri ayrı satırlara düştüyse sonraki 3 satır
    final cevre = [
      s,
      for (var j = i + 1; j < satirlar.length && j <= i + 3; j++)
        if (esasAnahtar(satirlar[j]) == null) satirlar[j],
    ].join(' ');
    final mahkeme =
        _mahkemeRe.firstMatch(cevre)?.group(1)?.trim() ?? sonMahkeme ?? '';
    final tarihler = <DateTime>[];
    for (final t in _tarihSaatRe.allMatches(cevre)) {
      if (t.group(4) == null) continue; // yalnız saatli tarihler duruşmadır
      final g = int.parse(t.group(1)!),
          a = int.parse(t.group(2)!),
          y = int.parse(t.group(3)!),
          sa = int.parse(t.group(4)!),
          dk = int.parse(t.group(5)!);
      if (a < 1 || a > 12 || g < 1 || g > 31 || sa > 23 || dk > 59) continue;
      tarihler.add(DateTime(y, a, g, sa, dk));
    }
    final anahtar = '$esas|${_mahkemeAnahtar(mahkeme)}';
    final onceki = sonuc[anahtar];
    final eslesen = _eslestir(esas, mahkeme, dosyalar);
    sonuc[anahtar] = UyapDosya(
      esasNo: '$esas E.',
      mahkeme: mahkeme,
      durusmalar: {...?onceki?.durusmalar, ...tarihler}.toList()..sort(),
      dosyaId: eslesen,
      satir: onceki?.satir ?? s,
    );
  }
  return sonuc.values.toList();
}

/// Esas dışındaki numaralar (talimat, değişik iş) ayrı dosyalardır.
String _noTuru(String esasNo) {
  final k = _kucuk(esasNo);
  if (k.contains('tal')) return 'talimat';
  if (RegExp(r'd\.?\s*iş|değişik').hasMatch(k)) return 'değişik iş';
  return 'esas';
}

String? _eslestir(String esas, String mahkeme, List<Dosya> dosyalar) =>
    dosyaEslestir(esas, mahkeme, dosyalar, turler: false)?.id;

/// Aynı esas no'lu dosyalardan mahkemesi de tutanı bulur. Başka mahkemenin
/// aynı numaralı dosyası eşleşme sayılmaz (yoksa yeni dosya hiç eklenmez).
Dosya? dosyaEslestir(
  String esasNo,
  String mahkeme,
  List<Dosya> dosyalar, {
  bool turler = true,
}) {
  final esas = esasAnahtar(esasNo);
  if (esas == null) return null;
  final adaylar = dosyalar
      .where(
        (d) =>
            esasAnahtar(d.esasNo) == esas &&
            (!turler || _noTuru(d.esasNo) == _noTuru(esasNo)),
      )
      .toList();
  final mk = _mahkemeAnahtar(mahkeme);
  if (mk.isEmpty) return adaylar.length == 1 ? adaylar.first : null;
  for (final d in adaylar) {
    if (_mahkemeAnahtar(d.mahkeme) == mk) return d;
  }
  final benzer = adaylar.where((d) {
    final k = _mahkemeAnahtar(d.mahkeme);
    return k.isEmpty || k.contains(mk) || mk.contains(k);
  }).toList();
  return benzer.length == 1 ? benzer.first : null;
}

/// Metindeki saatli tarihler (duruşma olabilecekler), tekrarsız.
List<DateTime> saatliTarihler(String metin) {
  final l = <DateTime>[];
  for (final m in _tarihSaatRe.allMatches(metin)) {
    if (m.group(4) == null) continue;
    final g = int.parse(m.group(1)!),
        a = int.parse(m.group(2)!),
        y = int.parse(m.group(3)!),
        s = int.parse(m.group(4)!),
        dk = int.parse(m.group(5)!);
    if (g < 1 || g > 31 || a < 1 || a > 12 || y < 2000 || s > 23 || dk > 59) {
      continue;
    }
    final t = DateTime(y, a, g, s, dk);
    if (!l.contains(t)) l.add(t);
  }
  return l;
}
