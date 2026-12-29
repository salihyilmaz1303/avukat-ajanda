import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../belge_deposu.dart';
import '../esitleme/birlestir.dart';
import '../store.dart';
import 'alan.dart';
import 'kurallar.dart';
import 'veri.dart';

Uint8List jsonBayt(Object? j) => Uint8List.fromList(utf8.encode(jsonEncode(j)));
Harita baytJson(Uint8List b) =>
    b.isEmpty ? {} : Harita.from(jsonDecode(utf8.decode(b)) as Map);

/// Belge okuma/yazma (testte bellekte tutulur).
abstract class BelgeKutusu {
  Future<Uint8List?> oku(String ad);
  Future<void> yaz(String ad, Uint8List v);
}

class CihazBelgeKutusu implements BelgeKutusu {
  const CihazBelgeKutusu();
  @override
  Future<Uint8List?> oku(String ad) async =>
      await BelgeDeposu.varMi(ad) ? BelgeDeposu.oku(ad) : null;
  @override
  Future<void> yaz(String ad, Uint8List v) => BelgeDeposu.yaz(ad, v);
}

/// Yöneticinin tarafı: ana veriyi Drive'da tutar, çalışanlardan gelen
/// değişiklikleri kurallara göre işler ve herkese yalnız kendi payını dağıtır.
class Merkez {
  final Depo depo;
  final OfisAlani alan;
  final String anahtar; // yerel saklama ön eki
  final BelgeKutusu belgeler;
  OfisVerisi ofis;
  String? anaId;

  /// Yöneticiye yeni düşen bildirimler (cihaz bildirimi göstermek için).
  void Function(List<OfisBildirimi>)? yeniBildirim;
  void Function()? degisti;

  Harita? _taban, _oncekiTaban;
  String? _sonYazim;
  final Map<String, String> _damgalar = {}; // giden dosyası -> işlenen damga
  final Map<String, String> _yazilan = {}; // gelen dosyası -> yazılan içerik
  SharedPreferences? _p;

  Merkez({
    required this.depo,
    required this.alan,
    required this.anahtar,
    this.belgeler = const CihazBelgeKutusu(),
    OfisVerisi? ofis,
  }) : ofis = ofis ?? OfisVerisi();

  static const _tumListeler = [...kayitListeleri, ...ofisListeleri];

  Future<void> yukle() async {
    _p = await SharedPreferences.getInstance();
    final h = _p!.getString('${anahtar}_ofis');
    if (h != null) ofis = OfisVerisi.fromJson(jsonDecode(h) as Harita);
    anaId = _p!.getString('${anahtar}_ana');
    _sonYazim = _p!.getString('${anahtar}_yazim');
    Harita? j(String k) {
      final s = _p!.getString('${anahtar}_$k');
      return s == null ? null : jsonDecode(s) as Harita;
    }

    _taban = j('taban');
    _oncekiTaban = j('taban0');
  }

  Future<void> kaydet() async =>
      _p?.setString('${anahtar}_ofis', jsonEncode(ofis.toJson()));

  Future<void> unut() async {
    _p ??= await SharedPreferences.getInstance();
    for (final k in ['ofis', 'ana', 'yazim', 'taban', 'taban0']) {
      await _p!.remove('${anahtar}_$k');
    }
  }

  /// Yöneticinin ekrandaki bir işlemi (atama, iş verme...) uygular.
  Future<T> islem<T>(T Function(Kurallar) f) async {
    final r = f(Kurallar(depo.toJson(), ofis));
    await kaydet();
    degisti?.call();
    return r;
  }

  /// Bu Google hesabında ofis varsa ona bağlanır, yoksa kurar.
  Future<void> kur(String ofisAdi) async {
    anaId = await alan.anaDosya();
    if (anaId == null) {
      ofis = OfisVerisi(ad: ofisAdi);
      ofis.kokKlasor = await alan.klasorOlustur('Avukat Ajanda - $ofisAdi');
      anaId = await alan.dosyaOlustur(
        'ofis-verisi.json',
        jsonBayt({...depo.toJson(), ...ofis.toJson(), 'yazimlar': <String>[]}),
        klasor: ofis.kokKlasor,
        ana: true,
      );
    }
    _p ??= await SharedPreferences.getInstance();
    await _p!.setString('${anahtar}_ana', anaId!);
    await kaydet();
    await dongu();
  }

  Future<Uye> uyeEkle(String ad, String eposta) async {
    final u = Uye(id: yeniId(), ad: ad, eposta: eposta.trim().toLowerCase());
    final kok = ofis.kokKlasor.isEmpty ? null : ofis.kokKlasor;
    // Klasör paylaşılmaz; yalnız bu üç dosya paylaşılır.
    final k = await alan.klasorOlustur('Kutu - $ad', ust: kok);
    final g = Kurallar(depo.toJson(), ofis).izdusum(u);
    u.gelen = await alan.dosyaOlustur(
      'Ofisten gelenler - $ad.json',
      jsonBayt(g),
      klasor: k,
    );
    u.giden = await alan.dosyaOlustur(
      'Ofise gidenler - $ad.json',
      jsonBayt({'cihazlar': {}}),
      klasor: k,
    );
    u.paket = await alan.dosyaOlustur(
      'Ofise giden belgeler - $ad.zip',
      _bosPaket(),
      klasor: k,
    );
    await alan.paylas(u.gelen, u.eposta);
    await alan.paylas(u.giden, u.eposta, yazabilir: true);
    await alan.paylas(u.paket, u.eposta, yazabilir: true);
    await islem((x) {
      ofis.uyeler.add(u);
      x.hareket(yoneticiKimligi, '${u.ad} ofise eklendi');
    });
    return u;
  }

  static Uint8List _bosPaket() => Uint8List.fromList(
    ZipEncoder().encode(Archive()..addFile(ArchiveFile('bos', 0, <int>[]))),
  );

  /// Erişimi kapatır: kutusu boşaltılır, yazma ve dosya paylaşımları kalkar.
  Future<void> uyeKapat(Uye u) async {
    await islem((x) {
      u.aktif = false;
      x.hareket(yoneticiKimligi, '${u.ad} kişisinin erişimi kapatıldı');
    });
    await dongu();
  }

  Future<void> uyeAc(Uye u) async {
    await alan.paylas(u.gelen, u.eposta);
    await alan.paylas(u.giden, u.eposta, yazabilir: true);
    await alan.paylas(u.paket, u.eposta, yazabilir: true);
    await islem((x) {
      u.aktif = true;
      x.hareket(yoneticiKimligi, '${u.ad} kişisinin erişimi yeniden açıldı');
    });
    await dongu();
  }

  Harita _tumu() => {...depo.toJson(), ...ofis.toJson()};

  void _yerlestir(Harita v) {
    ofis = OfisVerisi.fromJson(v);
    final yeni = icerikImzasi(v);
    if (yeni != icerikImzasi(jsonDecode(jsonEncode(depo.toJson())))) {
      depo.jsondanYukle(jsonEncode(v));
    }
  }

  /// Bir eşitleme turu. Hata olursa istisna fırlatır; yarım kalan tur bir
  /// sonrakinde tamamlanır.
  Future<void> dongu() {
    // Turlar üst üste binmesin.
    final once = _suren;
    return _suren = once.catchError((_) {}).then((_) => _dongu());
  }

  Future<void> _suren = Future.value();

  Future<void> _dongu() async {
    if (anaId == null) return;
    final gorulen = {for (final b in ofis.bildirimler) b.id};
    await _anaEsitle(); // başka cihazdaki yönetici değişiklikleri
    final paketler = await _gelenleriIsle();
    await _belgeleriYukle();
    await _anaEsitle();
    // Onaylar ancak ana veri Drive'a yazıldıktan sonra dağıtılır.
    await _paylasimlariUygula();
    await _dagit();
    _damgalar.addAll(paketler);
    final yeni = [
      for (final b in ofis.bildirimler)
        if (b.alici == yoneticiKimligi && !gorulen.contains(b.id)) b,
    ];
    if (yeni.isNotEmpty) yeniBildirim?.call(yeni);
    degisti?.call();
  }

  Future<void> _anaEsitle() async {
    final uzak = baytJson(await alan.oku(anaId!));
    final yazimlar = List<String>.from(uzak['yazimlar'] ?? const []);
    // Son yazdığımız, aynı anda yazan başka bir cihazca ezildiyse eski
    // ortak hâle göre birleştir; yoksa eklediklerimiz silinmiş sanılır.
    final taban = _sonYazim != null && !yazimlar.contains(_sonYazim)
        ? _oncekiTaban
        : _taban;
    Kurallar(depo.toJson(), ofis).temizle();
    final yerel = kopya(_tumu());
    final b = ucYolluBirlestir(taban, yerel, uzak, listeler: _tumListeler);
    if ((b['kokKlasor'] ?? '') == '') b['kokKlasor'] = uzak['kokKlasor'];
    if ((b['ofisAdi'] ?? '') == '') b['ofisAdi'] = uzak['ofisAdi'];
    String imza(Harita j) =>
        '${j['ofisAdi']}${icerikImzasi(j, listeler: _tumListeler)}';
    if (imza(b) != imza(yerel)) _yerlestir(b);
    await kaydet();
    final p = _p ??= await SharedPreferences.getInstance();
    if (imza(b) != imza(uzak)) {
      final no = yeniId();
      _oncekiTaban = {for (final k in _tumListeler) k: uzak[k] ?? const []};
      await p.setString('${anahtar}_taban0', jsonEncode(_oncekiTaban));
      yazimlar.add(no);
      b['yazimlar'] = yazimlar.length > 40
          ? yazimlar.sublist(yazimlar.length - 40)
          : yazimlar;
      await alan.yaz(anaId!, jsonBayt(b));
      _sonYazim = no;
      await p.setString('${anahtar}_yazim', no);
    }
    _taban = {for (final k in _tumListeler) k: b[k] ?? const []};
    await p.setString('${anahtar}_taban', jsonEncode(_taban));
  }

  Future<Map<String, String>> _gelenleriIsle() async {
    final islenen = <String, String>{};
    for (final u in ofis.uyeler.where((u) => u.aktif).toList()) {
      final d = await alan.damga(u.giden);
      if (_damgalar[u.giden] != d) {
        final Map cihazlar;
        try {
          cihazlar =
              (baytJson(await alan.oku(u.giden))['cihazlar'] as Map?) ?? {};
        } on FormatException {
          islenen[u.giden] = d; // bozuk kutu: çalışan yeniden yazınca okunur
          continue;
        }
        final veri = kopya(depo.toJson());
        final k = Kurallar(veri, ofis);
        var oldu = false;
        for (final e in cihazlar.entries) {
          final l = <Degisiklik>[];
          for (final x in (e.value as List?) ?? const []) {
            try {
              l.add(Degisiklik.fromJson(Harita.from(x as Map)));
            } catch (_) {}
          }
          if (k.uygula(u, '${e.key}', l)) oldu = true;
        }
        if (oldu) depo.jsondanYukle(jsonEncode(veri));
        islenen[u.giden] = d;
      }
      final pd = await alan.damga(u.paket);
      if (_damgalar[u.paket] != pd) {
        await _paketAc(u);
        islenen[u.paket] = pd;
      }
    }
    await kaydet();
    return islenen;
  }

  /// Çalışanın gönderdiği PDF'leri, yalnız onun eklediği belge kayıtları için
  /// alır.
  Future<void> _paketAc(Uye u) async {
    final Archive z;
    try {
      z = ZipDecoder().decodeBytes(await alan.oku(u.paket));
    } catch (_) {
      return;
    }
    for (final b in depo.belgeler) {
      if (b.uzakId != null || ofis.ekleyenler[b.id] != u.id) continue;
      final f = z.findFile(b.dosyaAdi);
      if (f == null || f.size > 60 * 1024 * 1024) continue;
      await belgeler.yaz(b.dosyaAdi, f.content);
    }
  }

  Future<void> _belgeleriYukle() async {
    var oldu = false;
    for (final b in depo.belgeler.toList()) {
      if (b.uzakId != null) continue;
      final v = await belgeler.oku(b.dosyaAdi);
      if (v == null) continue;
      b.uzakId = await alan.dosyaOlustur(
        b.dosyaAdi,
        v,
        klasor: await _klasor(b.dosyaId),
      );
      oldu = true;
    }
    if (oldu) depo.degisti();
  }

  /// Dosyasız belgeler kök klasörde durur ve kimseyle paylaşılmaz.
  Future<String?> _klasor(String dosyaId) async {
    final kok = ofis.kokKlasor.isEmpty ? null : ofis.kokKlasor;
    if (dosyaId.isEmpty) return kok;
    final k = ofis.klasorler.where((k) => k.id == dosyaId).firstOrNull;
    if (k != null) return k.uzakId;
    final id = await alan.klasorOlustur(depo.dosyaBasligi(dosyaId), ust: kok);
    ofis.klasorler.add(Klasor(dosyaId, id));
    await kaydet();
    return id;
  }

  /// Drive klasör paylaşımlarını atamalarla aynı hâle getirir.
  Future<void> _paylasimlariUygula() async {
    for (final k in ofis.klasorler.toList()) {
      final var_ = depo.dosya(k.id) != null;
      final istenen = {
        if (var_)
          for (final u in ofis.dosyayaBakanlar(k.id)) u.id,
      };
      for (final id in k.paylasilan.toList()) {
        if (istenen.contains(id)) continue;
        final u = ofis.uye(id);
        if (u != null) await alan.paylasimiKaldir(k.uzakId, u.eposta);
        k.paylasilan.remove(id);
      }
      for (final id in istenen) {
        if (k.paylasilan.contains(id)) continue;
        await alan.paylas(k.uzakId, ofis.uye(id)!.eposta);
        k.paylasilan.add(id);
      }
      if (!var_) {
        await alan.sil(k.uzakId);
        ofis.klasorler.remove(k);
      }
    }
    await kaydet();
  }

  Future<void> _dagit() async {
    final kurallar = Kurallar(kopya(depo.toJson()), ofis);
    for (final u in ofis.uyeler.toList()) {
      final icerik = jsonEncode(kurallar.izdusum(u));
      if (_yazilan[u.gelen] == icerik) continue;
      await alan.yaz(u.gelen, Uint8List.fromList(utf8.encode(icerik)));
      if (!u.aktif) {
        await alan.paylasimiKaldir(u.giden, u.eposta);
        await alan.paylasimiKaldir(u.paket, u.eposta);
      }
      _yazilan[u.gelen] = icerik;
    }
  }
}
