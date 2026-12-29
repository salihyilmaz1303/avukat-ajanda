// UETS'den indirilen tebligat belgelerini (tebligat evrakı + üst yazı)
// okur, dosyayla eşleştirir, süreyi bulur ve "Tebligatlarım"a kaydeder.

import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../belge_deposu.dart';
import '../metin_cikar.dart';
import '../models.dart';
import '../store.dart';
import '../tarih.dart';
import '../uets.dart';
import '../zabit.dart';
import 'uets_tarih.dart';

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

String? esasAnahtari(String s) {
  final m = _herEsasRe.firstMatch(s);
  return m == null
      ? null
      : '${m.group(1)}${m.group(2)}/${int.parse(m.group(3)!)}';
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

  // Üst yazı mı (UETS'nin oluşturduğu kapak / mazbata)?
  final ustYazi =
      k.contains('mazbata') ||
      k.contains('üst yazı') ||
      (k.contains('elektronik tebligat') &&
          (k.contains('barkod') || k.contains('alıcı'))) ||
      (k.contains('uets') && k.contains('barkod'));

  // UETS'ye ulaşma tarihi yalnız UETS'nin kendi kapağından okunur: mahkeme
  // evrakının içindeki "tebliğ tarihi" başka bir tebligata ait olabilir.
  final ulasma = ustYazi
      ? uetsTarihiBul(duz, yalnizEtiketli: true)?.ulasma
      : null;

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
  if (v.length > 2 && v[0] == 0x50 && v[1] == 0x4B) {
    // zip: UYAP belgesi (.udf), Word ya da e-yazışma paketi (.eyp)
    try {
      final z = ZipDecoder().decodeBytes(v);
      if (z.findFile('content.xml') != null) return '.udf';
      if (z.findFile('word/document.xml') != null) return '.docx';
      return '.eyp';
    } catch (_) {}
    return '.udf';
  }
  if (a.endsWith('.udf')) return '.udf';
  if (a.endsWith('.tif') || a.endsWith('.tiff')) return '.tif';
  return '';
}

/// Paketin (UETS tebligat paketi, .eyp ya da zip) içindeki belgeler: önce üst
/// yazı, sonra ekler. Paket değilse belgenin kendisi.
List<({String ad, Uint8List veri})> paketiAc(Uint8List v, String ad) {
  if (belgeUzantisi(v, ad) != '.eyp') return [(ad: ad, veri: v)];
  final ust = <({String ad, Uint8List veri})>[];
  final ek = <({String ad, Uint8List veri})>[];
  void ac(Uint8List z, int derinlik) {
    for (final f in ZipDecoder().decodeBytes(z)) {
      if (!f.isFile) continue;
      final icerik = f.readBytes();
      if (icerik == null || icerik.length < 200) continue;
      final fAd = f.name.split(RegExp(r'[\\/]')).last;
      final u = belgeUzantisi(icerik, fAd);
      if (u.isEmpty) continue;
      if (u == '.eyp') {
        if (derinlik < 2) ac(icerik, derinlik + 1);
        continue;
      }
      (trKucuk(f.name).contains('ustyazi') ? ust : ek).add((
        ad: fAd,
        veri: icerik,
      ));
    }
  }

  try {
    ac(v, 0);
  } catch (_) {}
  return [...ust, ...ek];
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
  final Future<void> Function(String dosyaAdi, Uint8List veri) yaz;
  final Future<String> Function(Uint8List veri, String uzanti) metinOku;
  TebligatToplayici(
    this.depo, {
    this.yaz = BelgeDeposu.yaz,
    this.metinOku = metinCikar,
  });

  /// UETS liste sayfasından okunan tebligatlar (esas no → ulaşma tarihi).
  List<UetsTebligat> liste = const [];

  /// Toplu çekmede şu an açılan listedeki satır (ulaşma tarihi için).
  UetsTebligat? aktif;

  /// UETS servisinin bu tebligat için verdiği ulaşma günü (en güvenilir).
  DateTime? servisTarihi;

  /// Sonraki belge yeni bir tebligat grubuna başlasın.
  void yeniGrup() {
    _sonGrup = null;
    _sonEsas = null;
    aktif = null;
    servisTarihi = null;
  }

  final _imzalar = <String>{};
  String? _sonGrup;
  String? _sonEsas;
  DateTime _sonZaman = DateTime(2000);

  /// Belgeyi (paketse içindekileri) kaydeder; desteklenmeyen ya da daha önce
  /// kaydedilmiş belgede null döner.
  Future<Belge?> belgeGeldi(Uint8List veri, String ad) async {
    Belge? son;
    for (final p in paketiAc(veri, ad)) {
      son = await _tekBelge(p.veri, p.ad) ?? son;
    }
    return son;
  }

  Future<Belge?> _tekBelge(Uint8List veri, String ad) async {
    final uzanti = belgeUzantisi(veri, ad);
    if (uzanti.isEmpty || veri.length < 200) return null;
    final imza = belgeImzasi(veri);
    // Daha önce kaydedildiyse tekrar ekleme, ama tarihini doğrula
    final eski = depo.belgeler
        .where((b) => b.tebligatGrubu != null && b.id.endsWith('_$imza'))
        .firstOrNull;
    if (eski != null) {
      final t =
          servisTarihi ?? (aktif?.belirsiz == false ? aktif!.tarih : null);
      final i = depo.isler.where((x) => x.id == eski.isId).firstOrNull;
      if (t != null && i != null) {
        ulasmaDuzelt(depo, i, t, servisTarihi != null ? 'uets' : 'liste');
        depo.isKaydet(i);
      }
      return null;
    }
    if (!_imzalar.add(imza)) return null;

    final metin = uzanti == '.tif' ? '' : await metinOku(veri, uzanti);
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
    await yaz(dosyaAdi, veri);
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

    // Ulaşma tarihi: UETS servisi, yoksa üst yazı, yoksa listedeki satır.
    // Hiçbiri yoksa boş bırakılır; bugünün tarihi yazılmaz.
    var ulasma = servisTarihi ?? a.ulasma;
    var kaynak = servisTarihi != null ? 'uets' : 'belge';
    var belirsiz = false;
    if (ulasma == null) {
      var satir = aktif;
      if (satir == null && a.esasNo != null) {
        // Aynı dosyadan birden çok tebligat varsa hangisi olduğu bilinemez
        final ayni = liste.where((t) => t.esasNo == a.esasNo).toList();
        if (ayni.map((t) => t.tarih).toSet().length == 1) satir = ayni.first;
      }
      ulasma = satir?.tarih;
      kaynak = 'liste';
      belirsiz = satir?.belirsiz ?? false;
    }

    if (i == null && ulasma != null) {
      final gun = gunBasi(ulasma);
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
      if (i != null) i.kaynak = '${i.kaynak}+uets';
    }
    i ??= Is(
      id: yeniId(),
      baslik: 'Tebligat',
      sonGun: gunBasi(DateTime.now()),
      kaynak: 'uets',
    );
    const guven = {'uets': 3, 'belge': 2, 'elle': 4, 'liste': 1};
    if (ulasma != null && guven[kaynak]! > (guven[i.tarihKaynagi] ?? 0)) {
      i.uetsTarihi = gunBasi(ulasma);
      i.tebligTarihi = uetsTeblig(i.uetsTarihi!);
      i.tarihKaynagi = kaynak;
      i.tarihNotu = belirsiz
          ? 'UETS listesinde birden çok tarih vardı. Ulaşma tarihini kontrol '
                'edin.'
          : null;
    } else if (i.uetsTarihi == null) {
      i.tarihKaynagi = 'bilinmiyor';
      i.tarihNotu =
          'Tebliğ tarihi okunamadı, son gün hesaplanmadı. UETS\'ye ulaşma '
          'tarihini girin.';
    }

    if (b.dosyaId.isNotEmpty) i.dosyaId ??= b.dosyaId;
    if (a.sureMiktar != null && i.sureMiktar == null) {
      i.sureMiktar = a.sureMiktar;
      i.sureBirim = a.sureBirim;
      i.kesin = a.kesin;
    }
    sonGunuHesapla(depo, i);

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

/// Tebliğ tarihi ve süreden son günü yeniden hesaplar.
void sonGunuHesapla(Depo depo, Is i) {
  final teblig = i.tebligTarihi;
  if (teblig == null) return;
  i.sonGun = _hesapla(depo, i, teblig);
}

DateTime _hesapla(Depo depo, Is i, DateTime teblig) => i.sureMiktar == null
    ? teblig
    : sureHesapla(
        teblig,
        i.sureMiktar!,
        i.sureBirim,
        ceza: depo.dosya(i.dosyaId)?.tur == 'Ceza',
      ).sonGun;

/// Kaydın ulaşma tarihini doğrulanmış tarihle değiştirir. Avukatın elle
/// girdiği tarih ya da son gün korunur, yalnız uyarı yazılır.
void ulasmaDuzelt(Depo depo, Is i, DateTime ulasma, String kaynak) {
  final u = gunBasi(ulasma);
  final eskiUlasma = i.uetsTarihi;
  if (eskiUlasma != null && ayniGun(eskiUlasma, u)) {
    if (i.tarihKaynagi != 'elle') i.tarihKaynagi = kaynak;
    i.tarihNotu = null;
    return;
  }
  if (i.tarihKaynagi == 'elle') {
    i.tarihNotu =
        'Girdiğiniz ulaşma tarihi UETS\'dekinden (${gunFmt(u)}) farklı.';
    return;
  }
  // Listeden okunan tarih, daha güvenilir kaynaktan alınmışı değiştirmez
  if (kaynak == 'liste' && const {'uets', 'belge'}.contains(i.tarihKaynagi)) {
    return;
  }
  final eskiSon = i.sonGun;
  final eskiTeblig = i.tebligTarihi;
  // Önceki sürüm son günü ceza ayrımı yapmadan hesaplıyordu; ikisi de otomatik
  final otomatikti =
      eskiTeblig == null ||
      ayniGun(eskiSon, _hesapla(depo, i, eskiTeblig)) ||
      (i.sureMiktar != null &&
          ayniGun(
            eskiSon,
            sureHesapla(eskiTeblig, i.sureMiktar!, i.sureBirim).sonGun,
          ));
  i
    ..uetsTarihi = u
    ..tebligTarihi = uetsTeblig(u)
    ..tarihKaynagi = kaynak;
  if (otomatikti) {
    sonGunuHesapla(depo, i);
    i.tarihNotu = eskiTeblig == null
        ? null
        : 'Tarih düzeltildi: son gün ${gunFmt(eskiSon)} yerine '
              '${gunFmt(i.sonGun)}.';
  } else {
    i.tarihNotu =
        'Tebliğ tarihi düzeltildi (${gunFmt(i.tebligTarihi!)}). Son günü siz '
        'değiştirmiştiniz, kontrol edin.';
  }
}

/// 0.3.22 ve önceki sürümlerin kaydettiği tebligatların tarihini saklanan
/// belgelerden yeniden okur; doğrulanamayanlara uyarı yazar. Her kayıt bir
/// kez işlenir. Değişen/uyarılan kayıt sayısını döner.
Future<int> eskiTebligatlariOnar(
  Depo depo, {
  Future<Uint8List?> Function(String dosyaAdi)? oku,
  Future<String> Function(Uint8List veri, String uzanti)? metin,
  Future<void> Function(String dosyaAdi, Uint8List veri)? yaz,
  Future<void> Function(String dosyaAdi)? sil,
}) async {
  final okuyucu = oku ?? BelgeDeposu.oku;
  final cikar = metin ?? metinCikar;
  var n = 0;
  final eskiler = depo.isler
      .where(
        (i) =>
            i.tarihKaynagi == null &&
            i.uetsTarihi != null &&
            (i.kaynak ?? '').split('+').contains('uets'),
      )
      .toList();
  for (final i in eskiler) {
    DateTime? ulasma;
    for (final b in depo.belgeler.where((b) => b.isId == i.id).toList()) {
      try {
        final v = await okuyucu(b.dosyaAdi);
        if (v == null) continue;
        // Önceki sürüm UETS paketini tek parça ".udf" diye kaydediyordu;
        // içindeki belgeler ayrılır, okunamamış süresi de okunur.
        final paketMi = belgeUzantisi(v, b.dosyaAdi) == '.eyp';
        final icindekiler = paketiAc(v, b.dosyaAdi);
        for (final p in icindekiler) {
          final u = belgeUzantisi(p.veri, p.ad);
          if (u.isEmpty) continue;
          final a = tebligatAnaliz(
            u == '.tif' ? '' : await cikar(p.veri, u),
            depo.dosyalar,
          );
          ulasma ??= a.ulasma;
          if (!paketMi) continue;
          if (i.sureMiktar == null && a.sureMiktar != null) {
            i
              ..sureMiktar = a.sureMiktar
              ..sureBirim = a.sureBirim
              ..kesin = a.kesin;
            if (i.baslik == 'Tebligat') i.baslik = a.isBasligi ?? i.baslik;
            sonGunuHesapla(depo, i);
          }
          i.dosyaId ??= a.dosyaId;
          final id = '${yeniId()}_${belgeImzasi(p.veri)}';
          await (yaz ?? BelgeDeposu.yaz)('$id$u', p.veri);
          depo.belgeler.add(
            Belge(
              id: id,
              dosyaId: b.dosyaId.isEmpty ? (i.dosyaId ?? '') : b.dosyaId,
              ad: p.ad,
              tur: a.ustYazi ? 'Tebligat üst yazısı' : 'Tebligat',
              tarih: b.tarih,
              dosyaAdi: '$id$u',
              boyut: p.veri.length,
              tebligatGrubu: b.tebligatGrubu,
              isId: i.id,
            ),
          );
        }
        if (paketMi && icindekiler.isNotEmpty) {
          depo.belgeler.remove(b);
          await (sil ?? BelgeDeposu.sil)(b.dosyaAdi);
        }
      } catch (_) {}
    }
    if (ulasma != null) {
      ulasmaDuzelt(depo, i, ulasma, 'belge');
    } else {
      i.tarihKaynagi = 'bilinmiyor';
      i.tarihNotu =
          'Bu tarih önceki sürümde yanlış alınmış olabilir. UETS\'deki ulaşma '
          'tarihiyle karşılaştırın ya da tebligatları yeniden çekin.';
    }
    if (i.tamamlandi) i.tarihNotu = null;
    if (i.tarihNotu != null) n++;
  }
  if (eskiler.isNotEmpty) depo.degisti();
  return n;
}
