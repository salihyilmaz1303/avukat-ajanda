import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../esitleme/birlestir.dart';
import '../store.dart';
import 'alan.dart';
import 'kurallar.dart';
import 'merkez.dart';
import 'veri.dart';

/// Davet: yöneticinin gönderdiği metinden okunan bilgiler.
class Davet {
  final String ofisAdi, ad, eposta, gelen, giden, paket;
  Davet(this.ofisAdi, this.ad, this.eposta, this.gelen, this.giden, this.paket);

  List<String> get dosyalar => [gelen, giden, paket];

  static String kod(String ofisAdi, Uye u) =>
      'AJ1.${base64Url.encode(utf8.encode(jsonEncode([ofisAdi, u.ad, u.eposta, u.gelen, u.giden, u.paket]))).replaceAll('=', '')}';

  static Davet? oku(String metin) {
    final m = RegExp(r'AJ1\.([\w-]+)')
        .firstMatch(metin.replaceAll(RegExp(r'[\r\n]'), ''));
    if (m == null) return null;
    try {
      final l = List<String>.from(
        jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(m.group(1)!))),
        ) as List,
      );
      return Davet(l[0], l[1], l[2], l[3], l[4], l[5]);
    } catch (_) {
      return null;
    }
  }

  List<String> toJson() => [ofisAdi, ad, eposta, gelen, giden, paket];
}

class ErisimKapatildi implements Exception {}

/// Çalışanın tarafı: kendi kutusundakini gösterir, yaptığı değişiklikleri
/// ofise gönderilmek üzere sıraya koyar.
class Calisan {
  final Depo depo;
  final OfisAlani alan;
  final String anahtar;
  final Davet kutu;
  final BelgeKutusu belgeler;
  OfisVerisi ofis = OfisVerisi();
  String benimId = '';
  void Function(List<OfisBildirimi>)? yeniBildirim;
  void Function(String)? red;
  void Function()? degisti;

  Harita _taban = {};
  final List<Degisiklik> _kuyruk = [];
  String _cihaz = '';
  int _sira = 0;
  bool _ilk = true;
  String? _gelenDamgasi;
  SharedPreferences? _p;

  static const paketSiniri = 20 * 1024 * 1024;

  Calisan({
    required this.depo,
    required this.alan,
    required this.anahtar,
    required this.kutu,
    this.belgeler = const CihazBelgeKutusu(),
  });

  /// Henüz yöneticinin uygulamasınca işlenmemiş değişiklik sayısı.
  int get bekleyen => _kuyruk.length;

  Future<void> yukle() async {
    final p = _p = await SharedPreferences.getInstance();
    _cihaz = p.getString('${anahtar}_cihaz') ?? yeniId();
    await p.setString('${anahtar}_cihaz', _cihaz);
    _sira = p.getInt('${anahtar}_sira') ?? 0;
    final t = p.getString('${anahtar}_taban');
    if (t != null) {
      _ilk = false;
      _tabanAl(jsonDecode(t) as Harita);
    }
    for (final e
        in jsonDecode(p.getString('${anahtar}_kuyruk') ?? '[]') as List) {
      _kuyruk.add(Degisiklik.fromJson(Harita.from(e as Map)));
    }
  }

  Future<void> unut() async {
    _p ??= await SharedPreferences.getInstance();
    for (final k in ['cihaz', 'sira', 'taban', 'kuyruk']) {
      await _p!.remove('${anahtar}_$k');
    }
  }

  void _tabanAl(Harita j) {
    ofis = OfisVerisi.fromJson(j);
    benimId = j['ben'] ?? '';
    // Kayıtları modelden geçir: eksik alanlar fark sanılmasın.
    final d = Depo()..jsondanYukle(jsonEncode(j), kaydet: false);
    _taban = kopya(d.toJson());
  }

  Future<void> _kuyrukKaydet() async {
    await _p?.setInt('${anahtar}_sira', _sira);
    await _p?.setString(
      '${anahtar}_kuyruk',
      jsonEncode([for (final d in _kuyruk) d.toJson()]),
    );
  }

  /// Ekranda yapılan değişiklikleri kuyruğa alır.
  Future<void> yerelleriTopla() async {
    if (_ilk) return;
    final fark = farkCikar(
      ustuneUygula(_taban, _kuyruk),
      kopya(depo.toJson()),
      _sira,
    );
    if (fark.isEmpty) return;
    _kuyruk.addAll(fark);
    _sira = fark.last.sira;
    await _kuyrukKaydet();
  }

  Future<void> gorevDurumu(Gorev g, GorevDurumu d, String yanit) async {
    g
      ..durum = d
      ..yanit = yanit;
    _kuyruk.add(
      Degisiklik(
        ++_sira,
        'gorev',
        g.id,
        'degistir',
        alanlar: {'durum': d.name, 'yanit': yanit},
      ),
    );
    await _kuyrukKaydet();
    degisti?.call();
  }

  Future<void> dongu() {
    final once = _suren;
    return _suren = once.catchError((_) {}).then((_) => _dongu());
  }

  Future<void> _suren = Future.value();

  Future<void> _dongu() async {
    await yerelleriTopla();
    await _al();
    await _gonder();
    degisti?.call();
  }

  Future<void> _al() async {
    final d = await alan.damga(kutu.gelen);
    if (d == _gelenDamgasi) return;
    final j = baytJson(await alan.oku(kutu.gelen));
    if (j['kapali'] == true) throw ErisimKapatildi();
    if (j.isEmpty) return;
    // Okuma sürerken ekranda yapılanlar da korunur.
    await yerelleriTopla();
    final gorulen = {for (final b in ofis.bildirimler) b.id};
    _tabanAl(j);
    final isl = ofis.islenenler
        .where((i) => i.id == '$benimId|$_cihaz')
        .firstOrNull;
    if (isl != null) {
      for (final r in isl.redler) {
        final s = r['sira'] as int;
        if (_kuyruk.any((k) => k.sira == s)) red?.call('${r['mesaj']}');
      }
      _kuyruk.removeWhere((k) => k.sira <= isl.sira);
      if (isl.sira > _sira) _sira = isl.sira;
    }
    // Onaylanmamış iş durumları ekranda kalsın.
    for (final k in _kuyruk.where((k) => k.tur == 'gorev')) {
      final g = ofis.gorevler.where((g) => g.id == k.id).firstOrNull;
      if (g == null) continue;
      g
        ..durum = GorevDurumu.values.byName(k.alanlar['durum'])
        ..yanit = k.alanlar['yanit'] ?? g.yanit;
    }
    final yeni = ustuneUygula(_taban, _kuyruk);
    if (icerikImzasi(yeni) != icerikImzasi(kopya(depo.toJson()))) {
      depo.jsondanYukle(jsonEncode(yeni));
    }
    final ilkMi = _ilk;
    _ilk = false;
    await _p?.setString('${anahtar}_taban', jsonEncode(j));
    await _kuyrukKaydet();
    _gelenDamgasi = d;
    if (!ilkMi) {
      final l = [
        for (final b in ofis.bildirimler)
          if (!gorulen.contains(b.id)) b,
      ];
      if (l.isNotEmpty) yeniBildirim?.call(l);
    }
  }

  Future<void> _gonder() async {
    final uzak = baytJson(await alan.oku(kutu.giden));
    final cihazlar = Harita.from((uzak['cihazlar'] as Map?) ?? const {});
    final benim = [for (final d in _kuyruk) d.toJson()];
    if (!ayniDeger(cihazlar[_cihaz] ?? const [], benim)) {
      if (benim.isEmpty) {
        cihazlar.remove(_cihaz);
      } else {
        cihazlar[_cihaz] = benim;
      }
      await alan.yaz(kutu.giden, jsonBayt({'cihazlar': cihazlar}));
    }
    await _belgeGonder();
  }

  /// Yeni eklenen PDF'leri, yönetici alana kadar pakette tutar. Çok sayıda
  /// belge parça parça gönderilir.
  Future<void> _belgeGonder() async {
    final bekleyenler = <String, Uint8List>{};
    var boyut = 0;
    for (final b in depo.belgeler) {
      if (b.uzakId != null) continue;
      final v = await belgeler.oku(b.dosyaAdi);
      if (v == null) continue;
      if (bekleyenler.isNotEmpty && boyut + v.length > paketSiniri) break;
      bekleyenler[b.dosyaAdi] = v;
      boyut += v.length;
    }
    if (bekleyenler.isEmpty) return;
    Archive eski;
    try {
      eski = ZipDecoder().decodeBytes(await alan.oku(kutu.paket));
    } catch (_) {
      eski = Archive();
    }
    if (bekleyenler.keys.every((a) => eski.findFile(a) != null)) return;
    // Diğer cihazımın henüz alınmamış belgeleri de pakette kalsın.
    final alinan = {
      for (final b in depo.belgeler)
        if (b.uzakId != null) b.dosyaAdi,
    };
    final yeni = Archive();
    for (final f in eski.files) {
      if (f.size == 0 ||
          bekleyenler.containsKey(f.name) ||
          alinan.contains(f.name) ||
          boyut + f.size > 2 * paketSiniri) {
        continue;
      }
      boyut += f.size;
      yeni.addFile(ArchiveFile(f.name, f.size, f.content));
    }
    bekleyenler.forEach((a, v) => yeni.addFile(ArchiveFile(a, v.length, v)));
    await alan.yaz(kutu.paket, Uint8List.fromList(ZipEncoder().encode(yeni)));
  }
}
