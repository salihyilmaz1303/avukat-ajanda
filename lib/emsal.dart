// Emsal karar arama: Yargıtay, Danıştay ve UYAP Emsal sitelerinin kendi
// tam metin arama servisleri. Yapay zekâ yoktur; kelime eşleştirmesidir.

import 'dart:convert';

import 'package:http/http.dart' as http;

class EmsalKaynak {
  final String ad;
  final String adres;
  final String onEk;
  final bool kelimeDizisi; // Danıştay: andKelimeler
  final bool aramaAdimi;
  final String belgeEki;
  const EmsalKaynak(
    this.ad,
    this.adres, {
    this.onEk = '',
    this.kelimeDizisi = false,
    this.aramaAdimi = true,
    this.belgeEki = '',
  });
}

const emsalKaynaklari = [
  EmsalKaynak(
    'Yargıtay',
    'https://karararama.yargitay.gov.tr',
    onEk: 'Yargıtay ',
  ),
  EmsalKaynak('UYAP Emsal (BAM, ilk derece)', 'https://emsal.uyap.gov.tr'),
  EmsalKaynak(
    'Danıştay',
    'https://karararama.danistay.gov.tr',
    onEk: 'Danıştay ',
    kelimeDizisi: true,
    aramaAdimi: false,
    belgeEki: '&arananKelime=karar',
  ),
];

class EmsalKarar {
  final EmsalKaynak kaynak;
  final String id;
  final String daire;
  final String esasNo;
  final String kararNo;
  final String kararTarihi;
  EmsalKarar({
    required this.kaynak,
    required this.id,
    required this.daire,
    required this.esasNo,
    required this.kararNo,
    required this.kararTarihi,
  });
  String get baslik =>
      '${kaynak.onEk}$daire · E. $esasNo K. $kararNo · $kararTarihi';
}

class EmsalSonuc {
  final List<EmsalKarar> kararlar;
  final int? toplam;
  EmsalSonuc(this.kararlar, this.toplam);
}

/// Aramadaki kelimeleri ayırır ("tam ifade" bir kelime sayılır).
List<String> emsalKelimeleri(String q) {
  final l = <String>[];
  for (final m in RegExp(r'"([^"]+)"|(\S+)').allMatches(q)) {
    final k = (m.group(1) ?? m.group(2)!).replaceAll(RegExp(r'^[+\-]'), '');
    if (k.trim().length > 1 && !(m.group(2)?.startsWith('-') ?? false)) {
      l.add(k.trim());
    }
  }
  return l;
}

/// "tümü geçsin" seçiliyse her kelimeye + ekler (site operatörü).
String emsalSorgusu(String q, {required bool hepsi}) {
  if (!hepsi) return q.trim();
  return RegExp(r'"[^"]+"|\S+')
      .allMatches(q)
      .map((m) {
        final k = m.group(0)!;
        return k.startsWith('+') || k.startsWith('-') ? k : '+$k';
      })
      .join(' ');
}

/// Sitenin kendi sayfası içinden istek (uygulama içi tarayıcı):
/// (yol, JSON gövde ya da GET için null) → (durum kodu, metin).
typedef SayfaIstegi = Future<(int, String)> Function(
  EmsalKaynak k,
  String yol,
  String? govde,
);

/// Site güvenlik doğrulaması istiyor (kullanıcı tarayıcıda geçmeli).
class DogrulamaGerekli implements Exception {
  final EmsalKaynak kaynak;
  DogrulamaGerekli(this.kaynak);
  @override
  String toString() =>
      '${kaynak.ad} arama sonucu alınamadı. Üstte açılan sitede doğrulama '
      'varsa tamamlayıp tekrar arayın. Site normal görünüyorsa aynı kelimeyi '
      'sitede bir kez kendiniz aratın; uygulama sitenin arama biçimini öğrenir '
      've sonraki aramaları kendisi yapar.';
}

class EmsalIstemci {
  final http.Client _c;
  final SayfaIstegi? sayfa;
  EmsalIstemci({http.Client? istemci, this.sayfa})
    : _c = istemci ?? http.Client();

  Future<(int, String)> _istek(EmsalKaynak k, String yol, String? govde) async {
    final s = sayfa;
    if (s != null) return s(k, yol, govde);
    await _oturum(k);
    final u = Uri.parse('${k.adres}$yol');
    final r = govde == null
        ? await _c.get(u, headers: _h(k)).timeout(const Duration(seconds: 30))
        : await _c
              .post(u, headers: _h(k), body: govde)
              .timeout(const Duration(seconds: 30));
    return (r.statusCode, utf8.decode(r.bodyBytes, allowMalformed: true));
  }

  /// Cevap JSON değilse ya da erişim reddedildiyse doğrulama gerekir.
  Map<String, dynamic> _json(EmsalKaynak k, (int, String) r) {
    final (kod, metin) = r;
    if (kod == 403 || kod == 405 || kod == 429) throw DogrulamaGerekli(k);
    if (kod != 200) throw EmsalHatasi('${k.ad} $kod döndü.');
    try {
      final j = jsonDecode(metin);
      if (j is Map<String, dynamic>) return j;
    } catch (_) {}
    throw DogrulamaGerekli(k);
  }

  final _cerezler = <String, String>{};

  static const _basliklar = {
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/json; charset=UTF-8',
    'X-Requested-With': 'XMLHttpRequest',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
  };

  Future<void> _oturum(EmsalKaynak k) async {
    if (_cerezler.containsKey(k.adres)) return;
    final r = await _c
        .get(Uri.parse('${k.adres}/'), headers: {'Accept': 'text/html'})
        .timeout(const Duration(seconds: 20));
    final sc = r.headers['set-cookie'] ?? '';
    final ciftler = RegExp(r'(?:^|,\s*)([A-Za-z0-9_\-\.]+)=([^;,]*)')
        .allMatches(sc)
        .where((m) {
          final ad = m.group(1)!.toLowerCase();
          return !const {
            'path',
            'domain',
            'expires',
            'max-age',
            'samesite',
          }.contains(ad);
        })
        .map((m) => '${m.group(1)}=${m.group(2)}');
    _cerezler[k.adres] = ciftler.join('; ');
  }

  Map<String, String> _h(EmsalKaynak k) => {
    ..._basliklar,
    'Origin': k.adres,
    'Referer': '${k.adres}/',
    if ((_cerezler[k.adres] ?? '').isNotEmpty) 'Cookie': _cerezler[k.adres]!,
  };

  /// Sayfa [sayfa] (1'den) için 10 sonuç.
  Future<EmsalSonuc> ara(EmsalKaynak k, String sorgu, {int sayfa = 1}) async {
    const boyut = 10;
    final govde = k.kelimeDizisi
        ? {
            'data': {
              'andKelimeler': emsalKelimeleri(sorgu),
              'orKelimeler': <String>[],
              'notAndKelimeler': <String>[],
              'notOrKelimeler': <String>[],
              'pageSize': boyut * sayfa,
              'pageNumber': sayfa,
            },
          }
        : {
            'data': {
              'aranan': sorgu,
              'arananKelime': sorgu,
              'pageSize': boyut * sayfa,
              'pageNumber': sayfa,
            },
          };
    final j = _json(k, await _istek(k, '/aramalist', jsonEncode(govde)));
    return listeCoz(k, j, sayfa: sayfa);
  }

  /// Arama cevabını çözer. Site yalnız istenen sayfayı döndürdüyse hepsi alınır.
  static EmsalSonuc listeCoz(
    EmsalKaynak k,
    Map<String, dynamic> j, {
    int sayfa = 1,
  }) {
    const boyut = 10;
    final ham = j['data'];
    final d = ham is Map ? ham : const {};
    final satirlar = ham is List ? ham : ((d['data'] as List?) ?? const []);
    final toplam =
        (d['recordsFiltered'] as num?)?.toInt() ??
        (d['recordsTotal'] as num?)?.toInt() ??
        (ham is List ? ham.length : null);
    final bas = satirlar.length <= boyut ? 0 : (sayfa - 1) * boyut;
    final son = satirlar.length <= boyut ? satirlar.length : bas + boyut;
    final l = <EmsalKarar>[];
    for (var i = bas; i < satirlar.length && i < son; i++) {
      final s = satirlar[i];
      if (s is! Map) continue;
      l.add(
        EmsalKarar(
          kaynak: k,
          id: '${s['id']}',
          daire: '${s['daire'] ?? s['birimAdi'] ?? ''}',
          esasNo: '${s['esasNo'] ?? ''}',
          kararNo: '${s['kararNo'] ?? ''}',
          kararTarihi: '${s['kararTarihi'] ?? ''}',
        ),
      );
    }
    return EmsalSonuc(l, toplam);
  }

  Future<String> metin(EmsalKarar k) async {
    if (!RegExp(r'^\d{1,20}$').hasMatch(k.id)) {
      throw EmsalHatasi('Geçersiz karar kimliği.');
    }
    final (kod, govde) = await _istek(
      k.kaynak,
      '/getDokuman?id=${k.id}${k.kaynak.belgeEki}',
      null,
    );
    if (kod == 403 || kod == 405 || kod == 429) {
      throw DogrulamaGerekli(k.kaynak);
    }
    if (kod != 200) throw EmsalHatasi('Karar alınamadı ($kod).');
    var ham = govde;
    try {
      final j = jsonDecode(ham);
      if (j is Map && j['data'] is String) ham = j['data'] as String;
    } catch (_) {}
    final t = htmlMetin(ham);
    if (t.trim().length < 40) throw EmsalHatasi('Karar metni boş geldi.');
    return t;
  }
}

class EmsalHatasi implements Exception {
  final String mesaj;
  EmsalHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

String _varlik(String s) => s
    .replaceAll(RegExp('&nbsp;', caseSensitive: false), ' ')
    .replaceAll(RegExp('&lt;', caseSensitive: false), '<')
    .replaceAll(RegExp('&gt;', caseSensitive: false), '>')
    .replaceAll(RegExp('&quot;', caseSensitive: false), '"')
    .replaceAll(RegExp('&#39;|&apos;', caseSensitive: false), "'")
    .replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!)),
    )
    .replaceAll(RegExp('&amp;', caseSensitive: false), '&');

String _etiketsiz(String s) => s
    .replaceAll(RegExp(r'<\?xml[^>]*\?>', caseSensitive: false), '')
    .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
    .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<p(\s[^>]*)?>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'</(p|div|li|tr|h[1-6])>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]+>'), '');

/// Karar HTML'ini düz metne çevirir.
String htmlMetin(String html) {
  var s = _varlik(_etiketsiz(html));
  if (RegExp(
    r'<(html|body|p|div|br|span|b)\b',
    caseSensitive: false,
  ).hasMatch(s)) {
    s = _varlik(_etiketsiz(s));
  }
  s = s
      .replaceAll('\r', '')
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return s;
}
