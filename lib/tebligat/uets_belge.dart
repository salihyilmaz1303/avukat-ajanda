// UETS'den indirilen tebligat belgelerini (tebligat evrakı + üst yazı)
// okur, dosyayla eşleştirir, süreyi bulur ve "Tebligatlarım"a kaydeder.

import 'dart:typed_data';

import '../belge_deposu.dart';
import '../metin_cikar.dart';
import '../models.dart';
import '../store.dart';
import '../tarih.dart';
import '../uets.dart';
import '../zabit.dart';

/// Belge metninden çıkarılan bilgiler.
class TebligatAnalizi {
  final String? esasNo;
  final String? dosyaId;
  final DateTime? ulasma; // UETS'ye ulaşma (gönderim) tarihi, bulunduysa
  final int? sureMiktar;
  final String sureBirim;
  final bool kesin;
  final String? isBasligi;
  final String? kurum;
  final bool ustYazi;
  const TebligatAnalizi({
    this.esasNo,
    this.dosyaId,
    this.ulasma,
    this.sureMiktar,
    this.sureBirim = 'gün',
    this.kesin = false,
    this.isBasligi,
    this.kurum,
    this.ustYazi = false,
  });
}

final _esasRe = RegExp(
  r'(?:esas|dosya)\s*(?:no|numarası|sayısı)?\s*[:.]?\s*(\d{4})\s*/\s*(\d{1,7})',
  caseSensitive: false,
);
final _yalinEsasRe = RegExp(r'\b(20\d{2})\s*/\s*(\d{1,7})\s*(?:E\.|Esas)');
final _herEsasRe = RegExp(r'\b(19|20)(\d{2})\s*/\s*(\d{1,7})\b');
final _tarihRe = RegExp(r'(\d{1,2})[./-](\d{1,2})[./-](\d{4})');

String? esasAnahtari(String s) {
  final m = _herEsasRe.firstMatch(s);
  return m == null
      ? null
      : '${m.group(1)}${m.group(2)}/${int.parse(m.group(3)!)}';
}

DateTime? _tarih(RegExpMatch m) {
  final g = int.parse(m.group(1)!),
      a = int.parse(m.group(2)!),
      y = int.parse(m.group(3)!);
  if (g < 1 || g > 31 || a < 1 || a > 12 || y < 2000 || y > 2100) return null;
  return DateTime(y, a, g);
}

/// Belge metnini çözümler.
TebligatAnalizi tebligatAnaliz(String metin, List<Dosya> dosyalar) {
  final duz = metin.replaceAll('\r', '');
  final k = trKucuk(duz);

  // Esas numarası: önce "Esas No: 2026/123", sonra "2026/123 E."
  String? esas;
  final em = _esasRe.firstMatch(duz) ?? _yalinEsasRe.firstMatch(duz);
  if (em != null) esas = '${em.group(1)}/${int.parse(em.group(2)!)}';
  esas ??= esasAnahtari(duz);
  String? dosyaId;
  if (esas != null) {
    for (final d in dosyalar) {
      if (esasAnahtari(d.esasNo) == esas) {
        dosyaId = d.id;
        break;
      }
    }
  }

  // Kurum (mahkeme, icra dairesi…)
  String? kurum;
  for (final satir in duz.split('\n')) {
    final s = satir.trim();
    final ks = trKucuk(s);
    if (s.length > 6 &&
        s.length < 90 &&
        (ks.contains('mahkemesi') ||
            ks.contains('müdürlüğü') ||
            ks.contains('dairesi') ||
            ks.contains('başsavcılığı'))) {
      kurum = s;
      break;
    }
  }

  // UETS'ye ulaşma / gönderim tarihi
  DateTime? ulasma;
  for (final anahtar in const [
    'ulaşma tarihi',
    'ulaştığı tarih',
    'adrese ulaşma',
    'gönderim tarihi',
    'gönderilme tarihi',
    'teslim tarihi',
    'tebligat tarihi',
  ]) {
    final i = k.indexOf(anahtar);
    if (i < 0) continue;
    final parca = duz.substring(i, (i + 80).clamp(0, duz.length));
    final m = _tarihRe.firstMatch(parca);
    if (m != null) {
      ulasma = _tarih(m);
      if (ulasma != null) break;
    }
  }

  // Üst yazı mı (UETS'nin oluşturduğu kapak / mazbata)?
  final ustYazi =
      k.contains('mazbata') ||
      k.contains('üst yazı') ||
      (k.contains('elektronik tebligat') &&
          (k.contains('barkod') || k.contains('alıcı'))) ||
      (k.contains('uets') && k.contains('barkod'));

  // Süre: "tebliğinden itibaren 2 hafta içinde ..." geçen cümle
  int? miktar;
  var birim = 'gün';
  var kesin = false;
  String? baslik;
  final cumleler = duz.split(RegExp(r'(?<=[.;])\s+|\n{2,}'));
  for (final c in cumleler) {
    final kc = trKucuk(c);
    if (!(kc.contains('içinde') ||
        kc.contains('içerisinde') ||
        kc.contains('zarfında') ||
        kc.contains('itibaren') ||
        kc.contains('süre'))) {
      continue;
    }
    final s = sureBul(kc);
    if (s == null) continue;
    miktar = s.$1;
    birim = s.$2;
    kesin = kc.contains('kesin süre') || kc.contains('kesin mehil');
    final b = sureliIsBasligi(c.replaceAll(RegExp(r'\s+'), ' '), s.$3);
    if (b.trim().length > 3) baslik = b;
    break;
  }

  return TebligatAnalizi(
    esasNo: esas,
    dosyaId: dosyaId,
    ulasma: ulasma,
    sureMiktar: miktar,
    sureBirim: birim,
    kesin: kesin,
    isBasligi: baslik,
    kurum: kurum,
    ustYazi: ustYazi,
  );
}

String belgeUzantisi(Uint8List v, String ad) {
  if (v.length > 4 && v[0] == 0x25 && v[1] == 0x50 && v[2] == 0x44) {
    return '.pdf'; // %PD
  }
  final a = ad.toLowerCase();
  if (a.endsWith('.udf')) return '.udf';
  if (v.length > 2 && v[0] == 0x50 && v[1] == 0x4B) return '.udf'; // zip
  if (a.endsWith('.tif') || a.endsWith('.tiff')) return '.tif';
  return '';
}

/// İçerik imzası (aynı belgenin iki kez kaydedilmemesi için).
String belgeImzasi(Uint8List v) {
  var h = 0x811c9dc5;
  for (var i = 0; i < v.length; i++) {
    h = ((h ^ v[i]) * 0x01000193) & 0xffffffff;
  }
  return '${v.length}-${h.toRadixString(16)}';
}

/// Bir tarayıcı oturumunda gelen belgeleri tebligat gruplarına toplar.
class TebligatToplayici {
  final Depo depo;
  TebligatToplayici(this.depo);

  /// UETS liste sayfasından okunan tebligatlar (esas no → ulaşma tarihi).
  List<UetsTebligat> liste = const [];

  /// Toplu çekmede şu an açılan listedeki satır (ulaşma tarihi için).
  UetsTebligat? aktif;

  /// Sonraki belge yeni bir tebligat grubuna başlasın.
  void yeniGrup() {
    _sonGrup = null;
    _sonEsas = null;
  }

  final _imzalar = <String>{};
  String? _sonGrup;
  String? _sonEsas;
  DateTime _sonZaman = DateTime(2000);

  /// Belgeyi kaydeder; desteklenmeyen ya da daha önce kaydedilmiş belgede
  /// null döner.
  Future<Belge?> belgeGeldi(Uint8List veri, String ad) async {
    final uzanti = belgeUzantisi(veri, ad);
    if (uzanti.isEmpty || veri.length < 200) return null;
    final imza = belgeImzasi(veri);
    if (_imzalar.contains(imza)) return null;
    // Daha önceki oturumlarda kaydedildiyse tekrar ekleme
    if (depo.belgeler.any(
      (b) => b.tebligatGrubu != null && b.id.endsWith(imza),
    )) {
      _imzalar.add(imza);
      return null;
    }
    _imzalar.add(imza);

    final metin = uzanti == '.tif' ? '' : await metinCikar(veri, uzanti);
    final a = tebligatAnaliz(metin, depo.dosyalar);

    // Gruplama: aynı esas no ya da art arda (90 sn içinde) gelen belgeler
    final simdi = DateTime.now();
    final yakin = simdi.difference(_sonZaman).inSeconds < 90;
    String grup;
    if (_sonGrup != null &&
        yakin &&
        (a.esasNo == null || _sonEsas == null || a.esasNo == _sonEsas)) {
      grup = _sonGrup!;
    } else {
      grup = 'tg${simdi.microsecondsSinceEpoch}';
    }
    _sonGrup = grup;
    _sonEsas = a.esasNo ?? _sonEsas;
    _sonZaman = simdi;

    final grupBelgeleri = depo.belgeler.where((b) => b.tebligatGrubu == grup);
    final dosyaId =
        a.dosyaId ??
        grupBelgeleri
            .map((b) => b.dosyaId)
            .where((d) => d.isNotEmpty)
            .firstOrNull ??
        '';

    final id = '${yeniId()}_$imza';
    final dosyaAdi = '$id$uzanti';
    await BelgeDeposu.yaz(dosyaAdi, veri);
    final temizAd = ad.trim().isEmpty || ad == 'download'
        ? (a.ustYazi ? 'Tebligat üst yazısı' : 'Tebligat evrakı')
        : ad.trim();
    final b = Belge(
      id: id,
      dosyaId: dosyaId,
      ad: temizAd,
      tur: a.ustYazi ? 'Tebligat üst yazısı' : 'Tebligat',
      tarih: simdi,
      dosyaAdi: dosyaAdi,
      boyut: veri.length,
      tebligatGrubu: grup,
    );
    depo.belgeKaydet(b);
    _sureKaydi(grup, b, a, metin);
    return b;
  }

  /// Grubun süre kaydını açar ya da yeni bilgiyle günceller.
  void _sureKaydi(String grup, Belge b, TebligatAnalizi a, String metin) {
    final grupBelgeleri = depo.belgeler
        .where((x) => x.tebligatGrubu == grup)
        .toList();
    final isId = grupBelgeleri
        .map((x) => x.isId)
        .whereType<String>()
        .firstOrNull;
    var i = isId == null
        ? null
        : depo.isler.where((x) => x.id == isId).firstOrNull;

    // Ulaşma tarihi: belgede yazıyorsa o, yoksa UETS listesinde aynı esas no,
    // o da yoksa bugün (avukat düzeltebilir).
    var ulasma = a.ulasma ?? aktif?.tarih;
    if (ulasma == null && a.esasNo != null) {
      ulasma = liste
          .where((t) => t.esasNo == a.esasNo)
          .map((t) => t.tarih)
          .firstOrNull;
    }

    if (i == null) {
      final gun = gunBasi(ulasma ?? DateTime.now());
      // E-posta/SMS'ten açılmış, henüz süresi girilmemiş aynı günkü kayıt
      i = depo.isler
          .where(
            (x) =>
                x.otomatik &&
                !x.tamamlandi &&
                x.sureMiktar == null &&
                x.uetsTarihi != null &&
                ayniGun(x.uetsTarihi!, gun) &&
                !(x.kaynak ?? '').contains('uets'),
          )
          .firstOrNull;
      if (i != null) {
        i.kaynak = '${i.kaynak}+uets';
      } else {
        final teblig = uetsTeblig(gun);
        i = Is(
          id: yeniId(),
          baslik: 'Tebligat',
          uetsTarihi: gun,
          tebligTarihi: teblig,
          sonGun: teblig,
          kaynak: 'uets',
        );
      }
    } else if (a.ulasma != null && i.uetsTarihi != a.ulasma) {
      i.uetsTarihi = gunBasi(a.ulasma!);
      i.tebligTarihi = uetsTeblig(i.uetsTarihi!);
    }

    if (b.dosyaId.isNotEmpty) i.dosyaId ??= b.dosyaId;
    if (a.sureMiktar != null && i.sureMiktar == null) {
      i.sureMiktar = a.sureMiktar;
      i.sureBirim = a.sureBirim;
      i.kesin = a.kesin;
    }
    final teblig =
        i.tebligTarihi ?? uetsTeblig(i.uetsTarihi ?? gunBasi(DateTime.now()));
    i.tebligTarihi = teblig;
    i.sonGun = i.sureMiktar == null
        ? teblig
        : sureHesapla(teblig, i.sureMiktar!, i.sureBirim).sonGun;

    final eskiBaslik = i.baslik;
    if (eskiBaslik == 'Tebligat' ||
        eskiBaslik.startsWith('UETS tebligatı geldi')) {
      final parca =
          a.isBasligi ?? (a.kurum == null ? null : 'Tebligat: ${a.kurum}');
      if (parca != null) i.baslik = parca;
    }
    if (!a.ustYazi || (i.kaynakMetni ?? '').isEmpty) {
      final ozet = metin.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (ozet.isNotEmpty) {
        i.kaynakMetni = ozet.length > 800 ? '${ozet.substring(0, 800)}…' : ozet;
      }
    }
    depo.isKaydet(i);
    for (final x in grupBelgeleri) {
      x.isId = i.id;
      if (x.dosyaId.isEmpty && i.dosyaId != null) x.dosyaId = i.dosyaId!;
    }
    depo.degisti();
  }
}
