// Emsal karar arama: Yargıtay, Danıştay ve UYAP Emsal sitelerinin kendi
// tam metin arama servisleri. Yapay zekâ yoktur; kelime eşleştirmesidir.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Sitenin kullandığı arama servisi.
enum EmsalApi {
  /// karararama.yargitay.gov.tr (2026 yeni arayüz): GET /api/kararlar
  yargitay,

  /// bedesten.adalet.gov.tr/emsal-karar (Danıştay ve UYAP Emsal sayfaları)
  bedesten,
}

class EmsalKaynak {
  final String ad;
  final String adres;
  final String onEk;
  final EmsalApi api;

  /// bedesten: aranacak karar türleri (boşsa sitenin varsayılanı).
  final List<String> turler;
  const EmsalKaynak(
    this.ad,
    this.adres, {
    this.onEk = '',
    this.api = EmsalApi.bedesten,
    this.turler = const [],
  });
}

const yargitayServisi = 'https://karararama-services.yargitay.gov.tr/api';
const bedestenServisi = 'https://bedesten.adalet.gov.tr/emsal-karar';

const emsalKaynaklari = [
  EmsalKaynak(
    'Yargıtay',
    'https://karararama.yargitay.gov.tr',
    onEk: 'Yargıtay ',
    api: EmsalApi.yargitay,
  ),
  EmsalKaynak(
    'UYAP Emsal (BAM, ilk derece)',
    'https://emsal.uyap.gov.tr',
    turler: ['ISTINAFHUKUK', 'YERELHUKUK', 'KYB', 'UYUSMAZLIK'],
  ),
  EmsalKaynak(
    'Danıştay',
    'https://karararama.danistay.gov.tr',
    onEk: 'Danıştay ',
    turler: ['DANISTAYKARAR'],
  ),
];

class EmsalKarar {
  final EmsalKaynak kaynak;
  final String id;
  final String daire;
  final String esasNo;
  final String kararNo;
  final String kararTarihi;
  final String ozet;
  EmsalKarar({
    required this.kaynak,
    required this.id,
    required this.daire,
    required this.esasNo,
    required this.kararNo,
    required this.kararTarihi,
    this.ozet = '',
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
/// (tam adres, JSON gövde ya da GET için null, başlıklar) → (durum, metin).
typedef SayfaIstegi = Future<(int, String)> Function(
  EmsalKaynak k,
  String adres,
  String? govde,
  Map<String, String> basliklar,
);

/// Site güvenlik doğrulaması istiyor (kullanıcı tarayıcıda geçmeli).
class DogrulamaGerekli implements Exception {
  final EmsalKaynak kaynak;
  DogrulamaGerekli(this.kaynak);
  @override
  String toString() =>
      '${kaynak.ad} arama sonucu alınamadı. Üstte açılan sitede doğrulama '
      'varsa tamamlayıp tekrar arayın. Site normal görünüyorsa aynı kelimeyi '
      'sitede kendiniz aratın; sitedeki sonuçlar listeye gelir.';
}

/// "2025-05-07" → "07.05.2025".
String _tarih(Object? t) {
  final s = '${t ?? ''}';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  return m == null ? s : '${m.group(3)}.${m.group(2)}.${m.group(1)}';
}

String _no(Object? yil, Object? sira) =>
    yil == null || sira == null ? '' : '$yil/$sira';

class EmsalIstemci {
  final http.Client _c;
  final SayfaIstegi? sayfa;
  EmsalIstemci({http.Client? istemci, this.sayfa})
    : _c = istemci ?? http.Client();

  static Map<String, String> basliklar(EmsalKaynak k, {bool govdeli = false}) =>
      {
        'Accept': 'application/json, text/plain, */*',
        if (govdeli) 'Content-Type': 'application/json',
        if (k.api == EmsalApi.bedesten) 'AdaletCurrentPath': '/',
      };

  Future<(int, String)> _istek(
    EmsalKaynak k,
    String adres,
    String? govde,
  ) async {
    final h = basliklar(k, govdeli: govde != null);
    final s = sayfa;
    if (s != null) return s(k, adres, govde, h);
    final u = Uri.parse(adres);
    final tam = {
      ...h,
      'Origin': k.adres,
      'Referer': '${k.adres}/',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
    };
    final r = govde == null
        ? await _c.get(u, headers: tam).timeout(const Duration(seconds: 30))
        : await _c
              .post(u, headers: tam, body: govde)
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

  /// Arama isteğinin adresi ve gövdesi. [sayfa] 1'den başlar, 10 sonuç.
  static (String, String?) aramaIstegi(
    EmsalKaynak k,
    String sorgu, {
    int sayfa = 1,
  }) {
    if (k.api == EmsalApi.yargitay) {
      final q = Uri.encodeQueryComponent(sorgu.trim());
      return (
        '$yargitayServisi/kararlar?page=${sayfa - 1}&size=10&searchText=$q',
        null,
      );
    }
    final hepsi = RegExp(r'(^|\s)\+').hasMatch(sorgu);
    final kelimeler = emsalKelimeleri(sorgu);
    final degil = RegExp(r'(?:^|\s)-(\S+)')
        .allMatches(sorgu)
        .map((m) => m.group(1)!)
        .toList();
    return (
      '$bedestenServisi/getEmsalKarar',
      jsonEncode({
        'data': {
          if (k.turler.isNotEmpty) 'itemTypeList': k.turler,
          'andKelimeler': hepsi || kelimeler.length < 2
              ? kelimeler
              : <String>[],
          'orKelimeler': hepsi || kelimeler.length < 2 ? <String>[] : kelimeler,
          'notKelimeler': degil,
          'sortDirection': 'DESC',
          'sortFieldKod': 0,
          'pageNumber': sayfa,
          'pageSize': 10,
        },
      }),
    );
  }

  Future<EmsalSonuc> ara(EmsalKaynak k, String sorgu, {int sayfa = 1}) async {
    final (adres, govde) = aramaIstegi(k, sorgu, sayfa: sayfa);
    final j = _json(k, await _istek(k, adres, govde));
    final s = listeCoz(k, j);
    if (s == null) {
      throw EmsalHatasi(
        '${k.ad} cevabı tanınmadı: '
        '${jsonEncode(j).substring(0, 200.clamp(0, jsonEncode(j).length))}',
      );
    }
    return s;
  }

  /// Arama cevabını çözer (Yargıtay yeni servis, bedesten ve eski biçim).
  /// Tanınmazsa null.
  static EmsalSonuc? listeCoz(EmsalKaynak k, Map<String, dynamic> j) {
    // Yargıtay: {content:[...], totalElements}
    final icerik = j['content'];
    if (icerik is List) {
      return EmsalSonuc([
        for (final s in icerik.whereType<Map>())
          EmsalKarar(
            kaynak: k,
            id: '${s['id']}',
            daire: '${s['daireAdi'] ?? s['mahkemeAdi'] ?? ''}',
            esasNo: _no(s['dosyaYil'], s['dosyaSira']),
            kararNo: _no(s['kararYil'], s['kararSira']),
            kararTarihi: _tarih(s['kararTarihi']),
            ozet: htmlMetin('${s['snippet'] ?? ''}'),
          ),
      ], (j['totalElements'] as num?)?.toInt());
    }
    final d = j['data'];
    // bedesten: {data:{emsalKararList:[...], total}}
    if (d is Map && d['emsalKararList'] is List) {
      return EmsalSonuc([
        for (final s in (d['emsalKararList'] as List).whereType<Map>())
          EmsalKarar(
            kaynak: k,
            id: '${s['documentId']}',
            daire:
                '${s['birimAdi'] ?? (s['itemType'] as Map?)?['description'] ?? ''}',
            esasNo: '${s['esasNo'] ?? _no(s['esasNoYil'], s['esasNoSira'])}',
            kararNo:
                '${s['kararNo'] ?? _no(s['kararNoYil'], s['kararNoSira'])}',
            kararTarihi: '${s['kararTarihiStr'] ?? _tarih(s['kararTarihi'])}',
          ),
      ], (d['total'] as num?)?.toInt());
    }
    // Eski biçim: {data:{data:[...], recordsFiltered}}
    final satirlar = d is List ? d : (d is Map ? d['data'] : null);
    if (satirlar is List) {
      return EmsalSonuc([
        for (final s in satirlar.whereType<Map>())
          EmsalKarar(
            kaynak: k,
            id: '${s['id']}',
            daire: '${s['daire'] ?? s['birimAdi'] ?? ''}',
            esasNo: '${s['esasNo'] ?? ''}',
            kararNo: '${s['kararNo'] ?? ''}',
            kararTarihi: '${s['kararTarihi'] ?? ''}',
          ),
      ], d is Map ? (d['recordsFiltered'] as num?)?.toInt() : satirlar.length);
    }
    return null;
  }

  Future<String> metin(EmsalKarar k) async {
    if (!RegExp(r'^[A-Za-z0-9\-]{1,64}$').hasMatch(k.id)) {
      throw EmsalHatasi('Geçersiz karar kimliği.');
    }
    final r = k.kaynak.api == EmsalApi.yargitay
        ? await _istek(
            k.kaynak,
            '$yargitayServisi/kararlar/karar/${k.id}',
            null,
          )
        : await _istek(
            k.kaynak,
            '$bedestenServisi/getDocContent',
            jsonEncode({
              'data': {'documentId': k.id},
            }),
          );
    final j = _json(k.kaynak, r);
    final t = htmlMetin(belgeHtml(j));
    if (t.trim().length < 40) throw EmsalHatasi('Karar metni boş geldi.');
    return t;
  }

  /// Karar cevabından HTML'i çıkarır.
  static String belgeHtml(Map<String, dynamic> j) {
    if (j['kvtcontent'] is String) return j['kvtcontent'] as String;
    final d = j['data'];
    if (d is String) return d;
    if (d is Map && d['content'] is String) {
      final c = d['content'] as String;
      try {
        final b = base64.decode(c.replaceAll(RegExp(r'\s'), ''));
        if (b.length > 4 && String.fromCharCodes(b.take(4)) == '%PDF') {
          throw EmsalHatasi(
            'Bu karar sitede PDF olarak duruyor; "Siteyi göster" ile açın.',
          );
        }
        return utf8.decode(b, allowMalformed: true);
      } on FormatException {
        return c;
      }
    }
    // En uzun metin alanı
    var en = '';
    void gez(Object? o) {
      if (o is String && o.length > en.length) en = o;
      if (o is Map) o.values.forEach(gez);
      if (o is List) o.forEach(gez);
    }

    gez(j);
    return en;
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
