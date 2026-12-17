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

class EmsalIstemci {
  final http.Client _c;
  EmsalIstemci([http.Client? c]) : _c = c ?? http.Client();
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
    await _oturum(k);
    if (k.aramaAdimi) {
      try {
        await _c
            .post(
              Uri.parse('${k.adres}/arama'),
              headers: _h(k),
              body: jsonEncode({
                'data': {'aranan': sorgu, 'arananKelime': sorgu},
              }),
            )
            .timeout(const Duration(seconds: 20));
      } catch (_) {}
    }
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
    final r = await _c
        .post(
          Uri.parse('${k.adres}/aramalist'),
          headers: _h(k),
          body: jsonEncode(govde),
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      throw EmsalHatasi('${k.ad} ${r.statusCode} döndü.');
    }
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw EmsalHatasi(
        '${k.ad} beklenmeyen bir cevap verdi (site güvenlik doğrulaması '
        'istiyor olabilir). Biraz sonra tekrar deneyin.',
      );
    }
    final d = (j['data'] as Map?) ?? const {};
    final satirlar = (d['data'] as List?) ?? const [];
    final toplam = (d['recordsFiltered'] as num?)?.toInt();
    final bas = (sayfa - 1) * boyut;
    final l = <EmsalKarar>[];
    for (var i = bas; i < satirlar.length && i < bas + boyut; i++) {
      final s = satirlar[i] as Map;
      l.add(
        EmsalKarar(
          kaynak: k,
          id: '${s['id']}',
          daire: '${s['daire'] ?? ''}',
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
    await _oturum(k.kaynak);
    final r = await _c
        .get(
          Uri.parse(
            '${k.kaynak.adres}/getDokuman?id=${k.id}${k.kaynak.belgeEki}',
          ),
          headers: _h(k.kaynak),
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      throw EmsalHatasi('Karar alınamadı (${r.statusCode}).');
    }
    var ham = utf8.decode(r.bodyBytes, allowMalformed: true);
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
