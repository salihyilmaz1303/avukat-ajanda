// UYAP Avukat Portalı'nın kendi veri servisleri. İstekler, avukatın giriş
// yaptığı sayfanın içinden (aynı oturumla) yapılır; ekrandaki yazılara ya da
// düğmelere basılmaz. Portal aynı anda tek istek kabul ettiği için istekler
// sırayla gider.

import 'dart:convert';
import 'dart:typed_data';

class UyapYanit {
  final int durum; // HTTP kodu, 0: ağ hatası
  final String icerikTuru;
  final String metin; // JSON / HTML
  final Uint8List? veri; // belge indirmede
  const UyapYanit(this.durum, this.icerikTuru, this.metin, {this.veri});
}

/// Portala istek: [govde] null ise GET (belge), değilse JSON POST.
typedef UyapIstek = Future<UyapYanit> Function(
  String yol,
  Map<String, Object?>? govde,
);

class UyapHata implements Exception {
  final String mesaj;

  /// Oturum kapandı ya da portal doğrulama istiyor: devam etmenin anlamı yok.
  final bool durdur;
  const UyapHata(this.mesaj, {this.durdur = false});
  @override
  String toString() => mesaj;
}

class UyapIptal implements Exception {}

class UyapKayit {
  final String dosyaId; // yalnız bu oturumda geçerli
  final String no; // 2026/123
  final String mahkeme;
  final String dosyaTuru; // Esas, Talimat, Değişik İş…
  final int? yargi;
  final bool acik;
  final DateTime? acilis;
  const UyapKayit({
    required this.dosyaId,
    required this.no,
    required this.mahkeme,
    this.dosyaTuru = '',
    this.yargi,
    this.acik = true,
    this.acilis,
  });

  static UyapKayit? oku(Map j, {int? yargi, bool? acik}) {
    final id = '${j['dosyaId'] ?? ''}';
    final no = RegExp(r'(\d{4})\s*/\s*(\d{1,8})').firstMatch('${j['dosyaNo']}');
    if (id.isEmpty || no == null) return null;
    final durum = '${j['dosyaDurum'] ?? ''}'.toLowerCase();
    return UyapKayit(
      dosyaId: id,
      no: '${no.group(1)}/${int.parse(no.group(2)!)}',
      mahkeme: '${j['birimAdi'] ?? ''}'.trim(),
      dosyaTuru: '${j['dosyaTur'] ?? j['dosyaTurKodAciklama'] ?? ''}'.trim(),
      yargi: yargi,
      acik: acik ?? !durum.startsWith('kapal'),
      acilis: uyapTarihi(j['dosyaAcilisTarihi']),
    );
  }

  /// Aynı mahkemede "2026/12 Esas" ile "2026/12 D.İş" ayrı dosyalardır.
  String get esasNo {
    final t = dosyaTuru.toLowerCase();
    if (t.contains('talimat')) return '$no Tal.';
    if (t.contains('değişik') || t.contains('d.iş')) return '$no D.İş';
    return '$no E.';
  }

  String get tur => switch (yargi) {
    0 => 'Ceza',
    2 || 11 => 'İcra',
    6 => 'İdare',
    25 => 'Arabuluculuk',
    26 => 'Diğer',
    _ => 'Hukuk',
  };

  String get anahtar => '$mahkeme|$no|$dosyaTuru';
}

class UyapEvrak {
  final String evrakId; // yalnız bu oturumda geçerli
  final String ad;
  final DateTime? tarih;
  final String kaynakNo; // kalıcı kimlik
  const UyapEvrak(this.evrakId, this.ad, this.tarih, this.kaynakNo);
}

class UyapDurusma {
  final String no;
  final String mahkeme;
  final DateTime tarih;
  const UyapDurusma(this.no, this.mahkeme, this.tarih);
}

/// Portalın tarih biçimleri: {date:{…},time:{…}}, "05.03.2026 14:20",
/// ISO ya da epoch (ms). Saatler Türkiye saatidir.
DateTime? uyapTarihi(Object? v) {
  if (v is Map) {
    final d = v['date'], t = v['time'];
    if (d is! Map) return null;
    int s(Object? m, String k) => m is Map ? (m[k] as num?)?.toInt() ?? 0 : 0;
    if (s(d, 'year') == 0) return null;
    return DateTime(
      s(d, 'year'),
      s(d, 'month'),
      s(d, 'day'),
      s(t, 'hour'),
      s(t, 'minute'),
    );
  }
  if (v is num && v > 946684800000) {
    final u = DateTime.fromMillisecondsSinceEpoch(
      v.toInt(),
      isUtc: true,
    ).add(const Duration(hours: 3));
    return DateTime(u.year, u.month, u.day, u.hour, u.minute);
  }
  if (v is! String) return null;
  final m = RegExp(
    r'(\d{1,2})[./-](\d{1,2})[./-](\d{4})(?:\D{1,3}(\d{1,2}):(\d{2}))?',
  ).firstMatch(v);
  if (m != null) {
    int g(int i) => int.parse(m.group(i) ?? '0');
    if (g(2) < 1 || g(2) > 12 || g(1) < 1 || g(1) > 31) return null;
    return DateTime(g(3), g(2), g(1), g(4), g(5));
  }
  final d = DateTime.tryParse(v);
  if (d == null) return null;
  final u = d.isUtc ? d.add(const Duration(hours: 3)) : d;
  return DateTime(u.year, u.month, u.day, u.hour, u.minute);
}

/// Savcılık (3) burada yok: portal onu il il ayrı bir ekrandan sorguluyor.
const uyapYargiTurleri = {
  1: 'Hukuk',
  0: 'Ceza',
  2: 'İcra',
  6: 'İdari yargı',
  11: 'Satış memurluğu',
  25: 'Arabuluculuk',
  26: 'Tazminat komisyonu',
};

class UyapServisi {
  final UyapIstek istek;
  final bool Function() iptal;

  /// Yeniden denemeden önceki beklemeler.
  final List<Duration> beklemeler;

  /// İki belge indirme arasındaki süre (portal hızlı indirmeyi engelliyor).
  final Duration belgeArasi;
  UyapServisi(
    this.istek, {
    required this.iptal,
    this.beklemeler = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 12),
    ],
    this.belgeArasi = const Duration(seconds: 3),
  });

  static final _dogrulama = RegExp(
    'captcha|turnstile|doğrulama kodu|güvenlik doğrulama',
    caseSensitive: false,
  );

  Future<UyapYanit> _gonder(String yol, Map<String, Object?>? govde) async {
    var hata = '';
    for (var deneme = 0; deneme <= beklemeler.length; deneme++) {
      if (iptal()) throw UyapIptal();
      if (deneme > 0) await Future<void>.delayed(beklemeler[deneme - 1]);
      if (iptal()) throw UyapIptal();
      final y = await istek(yol, govde);
      final html = y.icerikTuru.contains('html');
      if (y.durum != 200 || html) {
        if (_dogrulama.hasMatch(y.metin)) {
          throw const UyapHata(
            'UYAP güvenlik doğrulaması istiyor. Sayfada doğrulamayı yapıp '
            'aynı düğmeye yeniden basın; kaldığı yerden devam eder.',
            durdur: true,
          );
        }
        final giris =
            y.durum == 401 ||
            (html &&
                RegExp(
                  r'login\.uyap|/giris|giris\.turkiye|e-imza ile giriş',
                  caseSensitive: false,
                ).hasMatch(y.metin));
        if (giris) {
          throw const UyapHata(
            'UYAP oturumu kapalı. Giriş yapıp yeniden deneyin.',
            durdur: true,
          );
        }
      }
      if (y.durum == 200) {
        if (govde == null) return y;
        if (!html) {
          final m = y.metin.trimLeft();
          if (!m.startsWith('{') ||
              !RegExp(r'"errorCode"|"fmty"').hasMatch(m)) {
            return y;
          }
          final j = jsonDecode(m) as Map;
          if (!j.containsKey('errorCode') && j['fmty'] != 'error') return y;
          hata = '${j['error'] ?? j['message'] ?? j['errorCode']}';
          continue;
        }
      }
      hata = y.durum == 0 ? 'bağlantı hatası' : 'HTTP ${y.durum}';
    }
    throw UyapHata('UYAP cevap vermedi ($hata)');
  }

  Future<Object?> _json(String yol, Map<String, Object?> govde) async {
    final m = (await _gonder(yol, govde)).metin.trim();
    if (m.isEmpty) return null;
    try {
      return jsonDecode(m);
    } catch (_) {
      throw UyapHata('UYAP beklenmeyen bir cevap verdi ($yol)');
    }
  }

  /// Avukatın dosyaları. Alınamayan her bölüm [eksik] listesine yazılır;
  /// hata, "başka dosya yok" sayılmaz.
  Future<List<UyapKayit>> dosyalar({
    required void Function(String durum) ilerleme,
    required void Function(List<UyapKayit> yeni) geldi,
    required List<String> eksik,
  }) async {
    final hepsi = <String, UyapKayit>{};
    for (final y in uyapYargiTurleri.entries) {
      List birimler;
      try {
        ilerleme('${y.value}: mahkeme türleri okunuyor…');
        final v = await _json('/yargiBirimleriSorgula_brd.ajx', {
          'yargiTuru': '${y.key}',
        });
        birimler = v is List ? v : const [];
      } on UyapHata catch (e) {
        if (e.durdur) rethrow;
        eksik.add('${y.value} (tümü)');
        continue;
      }
      for (final b in birimler) {
        if (b is! Map || b['tablo'] == null) continue;
        for (final acik in const [true, false]) {
          final ad = '${b['kod']} ${acik ? 'açık' : 'kapalı'}';
          try {
            final tam = await _birimDosyalari(
              yargi: y.key,
              birim: '${b['tablo']}',
              acik: acik,
              sayfaGeldi: (l) {
                final yeni = [
                  for (final k in l)
                    if (!hepsi.containsKey(k.anahtar)) k,
                ];
                for (final k in yeni) {
                  hepsi[k.anahtar] = k;
                }
                if (yeni.isNotEmpty) geldi(yeni);
                ilerleme('${y.value} · $ad: toplam ${hepsi.length} dosya');
              },
            );
            if (!tam) eksik.add('${y.value} · $ad');
          } on UyapHata catch (e) {
            if (e.durdur) rethrow;
            eksik.add('${y.value} · $ad');
          }
        }
      }
    }
    return hepsi.values.toList();
  }

  /// Bir mahkeme türünün bütün sayfaları. UYAP'ın bildirdiği toplama
  /// ulaşılamadıysa false.
  Future<bool> _birimDosyalari({
    required int yargi,
    required String birim,
    required bool acik,
    required void Function(List<UyapKayit>) sayfaGeldi,
  }) async {
    final gorulen = <String>{};
    int? toplam;
    var okunamayan = 0;
    for (var sayfa = 1; sayfa <= 200; sayfa++) {
      final v = await _json('/search_phrase_detayli.ajx', {
        'dosyaDurumKod': acik ? 0 : 1,
        'pageSize': 500,
        'pageNumber': sayfa,
        'birimTuru2': birim,
        'birimTuru3': '$yargi',
      });
      var satirlar = const [];
      if (v is List && v.isNotEmpty) {
        if (v.first is List) {
          satirlar = v.first as List;
          if (v.length > 1) toplam = int.tryParse('${v[1]}') ?? toplam;
        } else {
          satirlar = v;
        }
      }
      final yeni = <UyapKayit>[];
      var ilerledi = false;
      for (final s in satirlar) {
        if (s is! Map) continue;
        final k = UyapKayit.oku(s, yargi: yargi, acik: acik);
        // Okunamayan satır da sayılır; sessizce atlanmaz
        if (!gorulen.add(k?.anahtar ?? jsonEncode(s))) continue;
        ilerledi = true;
        k == null ? okunamayan++ : yeni.add(k);
      }
      if (yeni.isNotEmpty) sayfaGeldi(yeni);
      // Portal 500'den az satır da gönderebilir: sayfa boyutuna değil toplama
      // ve yeni satır gelip gelmediğine bakılır.
      if (!ilerledi) break;
      if (toplam != null && gorulen.length >= toplam) break;
    }
    return okunamayan == 0 && (toplam == null || gorulen.length >= toplam);
  }

  Future<List<UyapEvrak>> evraklar(String dosyaId) async {
    final sonuc = <String, UyapEvrak>{};
    var sayfaSayisi = 1;
    for (var sayfa = 1; sayfa <= sayfaSayisi && sayfa <= 200; sayfa++) {
      final v = await _json('/list_dosya_evraklar.ajx', {
        'dosyaId': dosyaId,
        'pageNumber': sayfa,
      });
      if (v is! Map) continue;
      if (sayfa == 1) {
        var n = int.tryParse('${v['pageTotal']}');
        if (n == null) {
          final t = await _json('/listDosyaEvraklarPageTotal.ajx', {
            'dosyaId': dosyaId,
            'pageNumber': 1,
          });
          n = int.tryParse('${t is Map ? t['pageTotal'] : t}');
        }
        sayfaSayisi = n == null || n < 1 ? 1 : n;
      }
      _evrakTopla(v['tumEvraklar'], sonuc);
      _evrakTopla(v['son20Evrak'], sonuc);
    }
    return sonuc.values.toList();
  }

  void _evrakTopla(Object? n, Map<String, UyapEvrak> sonuc) {
    void gez(Object? n, Map? ust, int sira) {
      if (n is List) {
        for (var i = 0; i < n.length; i++) {
          gez(n[i], ust, i);
        }
        return;
      }
      if (n is! Map) return;
      final id = '${n['evrakId'] ?? ''}';
      if (id.isEmpty) {
        for (final x in n.values) {
          gez(x, ust, 0);
        }
        return;
      }
      Object? al(Map? m) =>
          m?['onaylandigiTarih'] ??
          m?['onayTarihi'] ??
          m?['evrakTarihi'] ??
          m?['tarih'];
      final tarih = uyapTarihi(al(n) ?? al(ust));
      final ustTur = '${ust?['tur'] ?? ''}'.trim();
      var tur = '${n['tur'] ?? ''}'.trim();
      if (tur.isEmpty) tur = ust == null ? 'Evrak' : '$ustTur eki'.trim();
      final no = '${n['birimEvrakNo'] ?? ust?['birimEvrakNo'] ?? ''}'.trim();
      final aciklama = '${n['aciklama'] ?? ''}'.trim();
      final kaynakNo =
          '$no|$tur|$aciklama|${tarih?.toIso8601String() ?? ''}'
          '${ust == null ? '' : '|ek$sira'}';
      sonuc.putIfAbsent(
        kaynakNo,
        () => UyapEvrak(id, no.isEmpty ? tur : '$tur $no', tarih, kaynakNo),
      );
      gez(n['ekEvrakListesi'], n, 0);
    }

    gez(n, null, 0);
  }

  /// Belgenin kendisi. [dosyaId] aramadan gelen kimlik olmalı.
  Future<UyapYanit> indir(String evrakId, String dosyaId) async {
    if (belgeArasi > Duration.zero) await Future<void>.delayed(belgeArasi);
    final s =
        'evrakId=${Uri.encodeQueryComponent(evrakId)}'
        '&dosyaId=${Uri.encodeQueryComponent(dosyaId)}';
    final y = await _gonder('/view_document_brd.uyap?$s', null);
    if ((y.veri?.length ?? 0) < 100) {
      throw const UyapHata('belge boş geldi');
    }
    return y;
  }

  /// Önümüzdeki [gun] günün duruşmaları (portal en çok ~30 gün veriyor).
  Future<List<UyapDurusma>> durusmalar({
    int gun = 360,
    DateTime? simdi,
    required List<String> eksik,
  }) async {
    String g(DateTime d) => '${d.day}.${d.month}.${d.year}';
    final bugun = simdi ?? DateTime.now();
    final l = <UyapDurusma>[];
    for (var i = 0; i < gun; i += 30) {
      final bas = DateTime(bugun.year, bugun.month, bugun.day + i);
      final son = DateTime(bas.year, bas.month, bas.day + 29);
      try {
        final v = await _json('/avukat_durusma_sorgula_brd.ajx', {
          'baslangicTarihi': g(bas),
          'bitisTarihi': g(son),
        });
        void gez(Object? n) {
          if (n is List) return n.forEach(gez);
          if (n is! Map) return;
          final t = uyapTarihi(n['tarihSaat']);
          final no = RegExp(r'(\d{4})\s*/\s*(\d{1,8})')
              .firstMatch('${n['dosyaNo'] ?? ''}');
          if (t == null || no == null) return n.values.forEach(gez);
          l.add(
            UyapDurusma(
              '${no.group(1)}/${int.parse(no.group(2)!)}',
              '${n['yerelBirimAd'] ?? n['birimAdi'] ?? ''}'.trim(),
              t,
            ),
          );
        }

        gez(v);
      } on UyapHata catch (e) {
        if (e.durdur) rethrow;
        eksik.add('duruşmalar ${g(bas)}–${g(son)}');
      }
    }
    return l;
  }
}

/// Portalın son açtığı dosyayı ve listelediği kayıtları sayfada hatırlar.
/// Yalnız dinler; sayfanın isteklerini değiştirmez.
const uyapDinleBetigi = r'''
(function () {
  if (window.__ajandaUyap) return;
  var d = window.__ajandaUyap = {acik: null, kayit: {}};
  function govdeOku(url, g) {
    try {
      if (!/\.ajx/.test(url) || !/dosya|evrak|taraf|safahat/i.test(url)) return;
      var id = null;
      if (typeof g === 'string') {
        if (g.trim().charAt(0) === '{') id = JSON.parse(g).dosyaId;
        else id = new URLSearchParams(g).get('dosyaId');
      } else if (g && g.get) id = g.get('dosyaId');
      if (id) d.acik = String(id);
    } catch (e) {}
  }
  function cevapOku(url, m) {
    try {
      if (!/search_phrase|dosya_sorgula/.test(url)) return;
      (function gez(n) {
        if (Array.isArray(n)) return n.forEach(gez);
        if (!n || typeof n !== 'object') return;
        if (n.dosyaId && n.dosyaNo) d.kayit[String(n.dosyaId)] = {
          dosyaId: n.dosyaId, dosyaNo: n.dosyaNo, birimAdi: n.birimAdi,
          dosyaTur: n.dosyaTur || n.dosyaTurKodAciklama, dosyaDurum: n.dosyaDurum,
          birimTuru3: n.birimTuru3};
        else Object.keys(n).forEach(function (k) { gez(n[k]); });
      })(typeof m === 'string' ? JSON.parse(m) : m);
    } catch (e) {}
  }
  var ac = XMLHttpRequest.prototype.open, yolla = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (y, u) { this.__ajandaUrl = String(u); return ac.apply(this, arguments); };
  XMLHttpRequest.prototype.send = function (g) {
    var x = this, u = this.__ajandaUrl || '';
    govdeOku(u, g);
    this.addEventListener('load', function () {
      try { cevapOku(u, x.responseType === '' || x.responseType === 'text' ? x.responseText : x.response); } catch (e) {}
    });
    return yolla.apply(this, arguments);
  };
  var f = window.fetch;
  window.__ajandaFetch = f;
  window.fetch = function (i, o) {
    var u = String((i && i.url) || i);
    if (o) govdeOku(u, o.body);
    return f.apply(this, arguments).then(function (y) {
      if (/search_phrase|dosya_sorgula/.test(u)) { try { y.clone().text().then(function (m) { cevapOku(u, m); }).catch(function () {}); } catch (e) {} }
      return y;
    });
  };
})();
''';

/// Sayfada açık olan dosyanın kaydı ({} : bilinmiyor).
const uyapAcikDosyaBetigi = r'''
var d = window.__ajandaUyap;
if (!d || !d.acik) return '{}';
return JSON.stringify(d.kayit[d.acik] || {dosyaId: d.acik});
''';

/// Aynı oturumla istek; cevabı {durum, tur, metin, b64} olarak verir.
const uyapIstekBetigi = r'''
try {
  var f = (window.__ajandaFetch || window.fetch).bind(window);
  var s = {credentials: 'include'};
  if (govde) {
    s.method = 'POST';
    s.headers = {'Content-Type': 'application/json', 'Accept': 'application/json, text/plain, */*'};
    s.body = govde;
  }
  var y = await f(yol, s);
  var tur = (y.headers.get('content-type') || '').toLowerCase();
  if (govde) return JSON.stringify({durum: y.status, tur: tur, metin: await y.text()});
  var b = await y.blob();
  var metin = tur.indexOf('html') >= 0 ? (y.url + ' ' + await b.text()).substring(0, 20000) : '';
  if (b.size > 40000000) return JSON.stringify({durum: 413, tur: tur, metin: 'cok buyuk'});
  var b64 = await new Promise(function (ok) {
    var r = new FileReader();
    r.onload = function () { var t = String(r.result || ''); ok(t.substring(t.indexOf(',') + 1)); };
    r.onerror = function () { ok(''); };
    r.readAsDataURL(b);
  });
  return JSON.stringify({durum: y.status, tur: tur, metin: metin, b64: b64});
} catch (e) {
  return JSON.stringify({durum: 0, tur: '', metin: String(e)});
}
''';
