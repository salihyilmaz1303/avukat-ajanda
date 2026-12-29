import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';

import '../animasyon.dart';
import '../ortak.dart';
import '../surum.dart';
import '../tarih.dart';
import '../models.dart';
import '../store.dart';
import '../tebligat/uets_belge.dart';
import '../uyap.dart';
import '../uyap_evrak.dart';
import '../tercihler.dart';
import '../uets.dart';
import 'formlar.dart';
import 'tebligatlarim.dart';

/// Uygulama içi tarayıcı Android'de ve Windows'ta (WebView2) çalışır.
bool get gomuluTarayiciVar =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.windows);

/// Giriş gerektiren devlet portalı (UETS, UYAP) tanımı.
class Portal {
  final String ad;
  final String Function() adres;
  final void Function(String) adresKaydet;
  final String okuEtiketi;
  final String masaustuAciklama;
  final Future<void> Function(BuildContext, String) isle;

  /// İndirilen/görüntülenen PDF'leri yakalayıp "Tebligatlarım"a kaydet.
  final bool belgeYakala;

  /// Liste sayfası açık değilse tıklanacak menü yazıları (küçük harf).
  final List<String> listeMenusu;

  /// UYAP: açık dosyanın evraklarını dosyanın Belgeler sekmesine kaydet.
  final bool evrakYakala;
  const Portal({
    required this.ad,
    required this.adres,
    required this.adresKaydet,
    required this.okuEtiketi,
    required this.masaustuAciklama,
    required this.isle,
    this.belgeYakala = false,
    this.listeMenusu = const [],
    this.evrakYakala = false,
  });
}

final uetsPortal = Portal(
  ad: 'UETS',
  adres: () => Tercihler.ornek.uetsAdresi,
  adresKaydet: (v) => Tercihler.ornek.uetsAdresiAyarla = v,
  okuEtiketi: 'Tebligatları çek',
  masaustuAciklama:
      'Bu bilgisayarda uygulama içi tarayıcı açılamadı (Microsoft Edge '
      'WebView2 bileşeni eksik olabilir). UETS\'yi tarayıcınızda açıp '
      'tebligat listesinde Ctrl+A ve Ctrl+C ile her şeyi kopyalayın, sonra '
      'buraya dönüp "Sayfa metnini yapıştır"a basın.',
  isle: uetsMetniniIsle,
  belgeYakala: true,
  listeMenusu: const [
    'gelen tebligatlar',
    'tebligatlarım',
    'tebligatlar',
    'okunmamış',
    'gelen kutusu',
  ],
);

/// Sayfadaki PDF'leri yakalayan betik: fetch/XHR ile gelen ya da blob
/// olarak açılan PDF'ler "AjandaBelge" kanalına gönderilir.
const _yakalamaBetigi = r'''
(function () {
  if (window.__ajandaKanca) return;
  window.__ajandaKanca = true;
  function gonder(blob, ad) {
    try {
      if (!blob || blob.size < 200 || blob.size > 25000000) return;
      var t = (blob.type || '').toLowerCase();
      if (t && t.indexOf('pdf') < 0 && t.indexOf('octet') < 0 && t.indexOf('zip') < 0) return;
      var r = new FileReader();
      r.onload = function () {
        var s = String(r.result || '');
        var i = s.indexOf(',');
        if (window.AjandaBelge) AjandaBelge.postMessage(JSON.stringify({ad: ad || '', b64: s.substring(i + 1)}));
      };
      r.readAsDataURL(blob);
    } catch (e) {}
  }
  window.__ajandaGonder = gonder;
  var eskiURL = URL.createObjectURL;
  URL.createObjectURL = function (o) {
    try { if (o instanceof Blob) gonder(o, ''); } catch (e) {}
    return eskiURL.apply(this, arguments);
  };
  var eskiPencere = window.open;
  window.open = function (u) {
    try {
      if (u && window.fetch) {
        var tam = new URL(u, location.href).href;
        window.fetch(tam, {credentials: 'include'}).then(function (y) {
          var t = (y.headers.get('content-type') || '').toLowerCase();
          if (t.indexOf('pdf') >= 0 || t.indexOf('octet') >= 0 || t.indexOf('zip') >= 0) {
            var cd = y.headers.get('content-disposition') || '';
            y.blob().then(function (b) { gonder(b, cd); });
          } else {
            location.href = tam;
          }
        }).catch(function () { location.href = tam; });
        return null;
      }
    } catch (e) {}
    return eskiPencere.apply(window, arguments);
  };
  var eskiFetch = window.fetch;
  if (eskiFetch) {
    window.fetch = function () {
      return eskiFetch.apply(this, arguments).then(function (yanit) {
        try {
          var t = (yanit.headers.get('content-type') || '').toLowerCase();
          if (t.indexOf('pdf') >= 0) {
            var cd = yanit.headers.get('content-disposition') || '';
            yanit.clone().blob().then(function (b) { gonder(b, cd); });
          }
        } catch (e) {}
        return yanit;
      });
    };
  }
  var eskiAc = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function () {
    this.addEventListener('load', function () {
      try {
        var t = (this.getResponseHeader('content-type') || '').toLowerCase();
        if (t.indexOf('pdf') < 0) return;
        var cd = this.getResponseHeader('content-disposition') || '';
        if (this.response instanceof Blob) gonder(this.response, cd);
        else if (this.response instanceof ArrayBuffer) gonder(new Blob([this.response], {type: 'application/pdf'}), cd);
      } catch (e) {}
    });
    return eskiAc.apply(this, arguments);
  };
})();
''';

/// Sayfa metni ve belge bağlantıları.
const _okumaBetigi = r'''
var bag = [];
var goruldu = {};
document.querySelectorAll('a[href], iframe[src], embed[src], object[data]').forEach(function (a) {
  var h = a.href || a.src || a.data || '';
  if (!h || h.indexOf('javascript:') === 0 || goruldu[h]) return;
  var y = ((a.innerText || a.title || '') + ' ' + h).toLowerCase();
  if (/\.pdf|\.udf|indir|download|pdf|goruntule|görüntüle|belge|dokuman|doküman|evrak|ek\b/.test(y)) {
    goruldu[h] = 1;
    bag.push({h: h, t: (a.innerText || a.title || '').trim().substring(0, 80)});
  }
});
return JSON.stringify({metin: document.body ? document.body.innerText : '', baglantilar: bag.slice(0, 40)});
''';

/// Bağlantıdaki dosyayı oturum çerezleriyle indirip base64 döndürür.
const _indirmeBetigi = r'''
var y = await fetch(adres, {credentials: 'include'});
if (!y.ok) return '';
var t = (y.headers.get('content-type') || '').toLowerCase();
if (t.indexOf('html') >= 0) return '';
var b = await y.blob();
if (b.size < 200 || b.size > 25000000) return '';
return await new Promise(function (ok) {
  var r = new FileReader();
  r.onload = function () { var s = String(r.result || ''); ok(s.substring(s.indexOf(',') + 1)); };
  r.onerror = function () { ok(''); };
  r.readAsDataURL(b);
});
''';

const _satirSecici =
    'tbody tr, [role=row], .list-group-item, mat-row, .mat-row, '
    '.tebligat-item, .card.tebligat, li.tebligat';

/// Listedeki tebligat satırları: metin ve okunmamış mı.
const _satirlarBetigi = r'''
var sonuc = [];
var gor = {};
document.querySelectorAll(secici).forEach(function (r) {
  if (r.closest('thead')) return;
  var t = (r.innerText || '').replace(/\s+/g, ' ').trim();
  if (t.length < 8 || t.length > 700 || gor[t]) return;
  if (!new RegExp(desen).test(t)) return;
  gor[t] = 1;
  var kalin = parseInt(getComputedStyle(r).fontWeight) >= 600;
  var ic = r.querySelector('td, span, div, a');
  if (ic && parseInt(getComputedStyle(ic).fontWeight) >= 600) kalin = true;
  var k = (String(r.getAttribute('class') || '') + ' ' + t).toLowerCase();
  var okunmamis = kalin || /unread|okunmam|okunmad|not-read|yeni tebligat|\bnew\b/.test(k);
  if (/\bokundu\b|okunmuş|okunan/.test(t.toLowerCase()) && !/okunmad|okunmam/.test(t.toLowerCase())) okunmamis = false;
  sonuc.push({metin: t, okunmamis: okunmamis});
});
return JSON.stringify(sonuc);
''';

/// Metni verilen satırı açar (silme vb. düğmelere asla basmaz).
const _satirAcBetigi = r'''
var hedef = null;
document.querySelectorAll(secici).forEach(function (r) {
  if (!hedef && (r.innerText || '').replace(/\s+/g, ' ').trim() === metin) hedef = r;
});
if (!hedef) return false;
hedef.scrollIntoView({block: 'center'});
var tehlike = /sil|delete|kaldır|arşiv|arsiv|reddet|iade/i;
var tik = null;
hedef.querySelectorAll('a, button, [role=button]').forEach(function (e) {
  var y = ((e.innerText || '') + ' ' + (e.title || '') + ' ' + (e.getAttribute('aria-label') || '')).toLowerCase();
  if (!tik && !tehlike.test(y) && /görüntüle|goruntule|aç|detay|incele|oku|göster|goster/.test(y)) tik = e;
});
if (!tik) {
  hedef.querySelectorAll('a[href]').forEach(function (e) {
    var y = (e.innerText || '') + ' ' + (e.title || '');
    var h = e.getAttribute('href') || '';
    if (!tik && !tehlike.test(y) && h && h !== '#' && h.indexOf('javascript:void') < 0) tik = e;
  });
}
(tik || hedef.querySelector('td') || hedef).click();
return true;
''';

/// Açık tebligattaki üst yazı / indirme düğmelerine basar (sayısını döner).
const _belgeDugmeleriBetigi = r'''
var tehlike = /sil|delete|kaldır|arşiv|arsiv|reddet|iade|çıkış|cikis|logout/i;
var n = 0;
document.querySelectorAll('button, [role=button], a:not([href]), a[href^="javascript"], a[href="#"]').forEach(function (e) {
  var y = ((e.innerText || '') + ' ' + (e.title || '') + ' ' + (e.getAttribute('aria-label') || '')).toLowerCase();
  if (tehlike.test(y) || y.length > 60) return;
  if (/üst ?yazı|ust ?yazi|indir|download|pdf|evrak|mazbata|ek(ler)?i? ?görüntüle|belge/.test(y)) {
    try { e.click(); n++; } catch (x) {}
  }
});
return n;
''';

/// Açık pencereyi kapatır / listeye döner.
const _kapatBetigi = r'''
var adaylar = document.querySelectorAll('.modal.show button, .modal button, [role=dialog] button, .mat-dialog-container button, .p-dialog button, button, a');
for (var i = 0; i < adaylar.length; i++) {
  var e = adaylar[i];
  var y = ((e.innerText || '') + ' ' + (e.title || '') + ' ' + (e.getAttribute('aria-label') || '')).trim().toLowerCase();
  if (y === '×' || y === 'x' || /^(kapat|close|geri|geri dön|listeye dön|vazgeç)$/.test(y)) { e.click(); return true; }
}
document.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', bubbles: true}));
return false;
''';

/// Sonraki sayfa düğmesi.
const _sonrakiSayfaBetigi = r'''
var adaylar = document.querySelectorAll('a, button, [role=button], li');
for (var i = 0; i < adaylar.length; i++) {
  var e = adaylar[i];
  var y = ((e.innerText || '') + ' ' + (e.title || '') + ' ' + (e.getAttribute('aria-label') || '')).trim().toLowerCase();
  if (/^(sonraki|ileri|next|›|»|>)$/.test(y) || /next page|sonraki sayfa/.test(y)) {
    if (e.disabled || /disabled/.test(String(e.getAttribute('class') || '')) || e.getAttribute('aria-disabled') === 'true') return false;
    e.click();
    return true;
  }
}
return false;
''';

/// UYAP evrak listesindeki öğeleri işaretler, adlarını döner.
const _evrakListesiBetigi = r'''
var tehlike = /sil|delete|kaldır|çıkış|cikis|logout|gönder|imzala|onayla/i;
var sec = '[role=treeitem], .jstree-anchor, .dx-treeview-item, .evrak, .evrak-item, tbody tr, li > a, .list-group-item';
var ad = [];
var gor = {};
document.querySelectorAll(sec).forEach(function (e) {
  if (e.closest('thead, nav, header, .navbar, .menu, .sidebar')) return;
  var t = (e.innerText || '').replace(/\s+/g, ' ').trim();
  if (t.length < 3 || t.length > 220 || gor[t] || tehlike.test(t)) return;
  if (e.querySelector('[role=treeitem], .jstree-anchor') && e.getAttribute('role') !== 'treeitem') return;
  var k = t.toLowerCase();
  var evrakMi = /\d{1,2}[./-]\d{1,2}[./-]\d{4}/.test(k) || /dilekçe|dilekce|zabt|zapt|tutanak|karar|rapor|tebligat|müzekkere|muzekkere|yazı|yazi|evrak|tensip|bilirkişi|makbuz|\.pdf|\.udf|\.tif/.test(k);
  if (!evrakMi) return;
  gor[t] = 1;
  e.setAttribute('data-ajanda-evrak', String(ad.length));
  ad.push(t);
});
return JSON.stringify(ad.slice(0, 200));
''';

const _evrakAcBetigi = r'''
var e = document.querySelector('[data-ajanda-evrak="' + sira + '"]');
if (!e) return false;
e.scrollIntoView({block: 'center'});
var a = e.querySelector('a, .jstree-anchor') || e;
a.click();
try { a.dispatchEvent(new MouseEvent('dblclick', {bubbles: true})); } catch (x) {}
return true;
''';

/// UYAP dosya sorgu formunu adım adım doldurur.
const _sorguFormuBetigi = r'''
function kucuk(s) { return (s || '').replace(/İ/g, 'i').replace(/I/g, 'ı').toLowerCase().replace(/\s+/g, ' ').trim(); }
function degistir(el, v) {
  el.value = v;
  el.dispatchEvent(new Event('input', {bubbles: true}));
  el.dispatchEvent(new Event('change', {bubbles: true}));
}
function etiket(el) {
  var t = (el.getAttribute('placeholder') || '') + ' ' + (el.getAttribute('name') || '') + ' ' + (el.id || '') + ' ' + (el.getAttribute('aria-label') || '');
  if (el.id) { var l = document.querySelector('label[for="' + el.id + '"]'); if (l) t += ' ' + l.innerText; }
  var p = el.closest('div, td, .form-group'); if (p) { var l2 = p.querySelector('label'); if (l2) t += ' ' + l2.innerText; }
  return kucuk(t);
}
var secimler = Array.from(document.querySelectorAll('select')).filter(function (s) { return s.offsetParent !== null; });
if (adim === 'yargi') {
  for (var i = 0; i < secimler.length; i++) {
    var o = Array.from(secimler[i].options).find(function (x) { return kucuk(x.text).indexOf(yargi) === 0 || kucuk(x.text) === yargi; });
    if (o) { degistir(secimler[i], o.value); return 'ok'; }
  }
  return 'yok';
}
if (adim === 'mahkeme') {
  var hedef = kucuk(mahkeme).replace(/mahkemesi|müdürlüğü|dairesi/g, '').split(' ').filter(function (x) { return x.length > 1; });
  var enIyi = null, puan = 0;
  secimler.forEach(function (s) {
    Array.from(s.options).forEach(function (o) {
      var t = kucuk(o.text);
      var p = 0;
      hedef.forEach(function (h) { if (t.indexOf(h) >= 0) p++; });
      var oran = hedef.length ? p / hedef.length : 0;
      if (oran > puan) { puan = oran; enIyi = [s, o]; }
    });
  });
  if (enIyi && puan >= 0.6) { degistir(enIyi[0], enIyi[1].value); return 'ok'; }
  return 'yok';
}
if (adim === 'esas') {
  var girdiler = Array.from(document.querySelectorAll('input[type=text], input[type=number], input:not([type])')).filter(function (s) { return s.offsetParent !== null; });
  var yilK = null, siraK = null, esasK = null;
  girdiler.forEach(function (g) {
    var e = etiket(g);
    if (!yilK && /yıl|yil|year/.test(e)) yilK = g;
    else if (!siraK && /sıra|sira|numara|no\b|number/.test(e)) siraK = g;
    else if (!esasK && /esas/.test(e)) esasK = g;
  });
  if (yilK && siraK) { degistir(yilK, String(yil)); degistir(siraK, String(sira)); return 'ok'; }
  if (esasK) { degistir(esasK, yil + '/' + sira); return 'ok'; }
  return 'yok';
}
if (adim === 'sorgula') {
  var d = Array.from(document.querySelectorAll('button, input[type=submit], input[type=button], a')).find(function (b) {
    var t = kucuk(b.innerText || b.value || '');
    return t === 'sorgula' || t === 'ara' || t.indexOf('sorgula') === 0;
  });
  if (d) { d.click(); return 'ok'; }
  return 'yok';
}
if (adim === 'sonuc') {
  var re = new RegExp('\\b' + yil + '\\s*/\\s*0*' + sira + '\\b');
  var satir = Array.from(document.querySelectorAll('tbody tr, [role=row], .list-group-item')).find(function (r) { return re.test(r.innerText || ''); });
  if (!satir) return 'yok';
  var a = Array.from(satir.querySelectorAll('a, button, [role=button]')).find(function (x) {
    var t = kucuk((x.innerText || '') + ' ' + (x.title || ''));
    return /görüntüle|goruntule|aç|detay|incele|dosya/.test(t) && !/sil|kaldır/.test(t);
  });
  (a || satir.querySelector('td') || satir).click();
  try { satir.dispatchEvent(new MouseEvent('dblclick', {bubbles: true})); } catch (x) {}
  return 'ok';
}
return 'yok';
''';

/// Liste menüsüne tıklar (bulursa true).
const _menuBetigi = r'''
var adaylar = document.querySelectorAll('a, button, [role=menuitem], [role=tab], li, span');
for (var i = 0; i < adaylar.length; i++) {
  var e = adaylar[i];
  var y = (e.innerText || '').trim().toLowerCase();
  if (!y || y.length > 40) continue;
  for (var j = 0; j < kelimeler.length; j++) {
    if (y === kelimeler[j] || y.indexOf(kelimeler[j]) === 0) { e.click(); return true; }
  }
}
return false;
''';

/// Portala giriş ve bilgileri çekme ekranı (uygulama içi tarayıcı).
class UetsEkrani extends StatefulWidget {
  final Portal? portal;
  const UetsEkrani({super.key, this.portal});
  Portal get p => portal ?? uetsPortal;
  @override
  State<UetsEkrani> createState() => _UetsEkraniState();
}

class _UetsEkraniState extends State<UetsEkrani> {
  WebViewController? _w;
  bool _yukleniyor = true;
  bool _calisiyor = false;
  bool _iptal = false;
  String? _ilerleme;
  String? _hata;
  String? _kurulumHatasi;
  TebligatToplayici? _toplayici;
  EvrakToplayici? _evrak;
  int _yakalanan = 0;

  @override
  void initState() {
    super.initState();
    if (gomuluTarayiciVar) {
      try {
        _kur();
      } catch (e) {
        _w = null;
        _kurulumHatasi = '$e';
      }
    }
  }

  void _kur() {
    final w = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _yukleniyor = true;
                _hata = null;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _yukleniyor = false);
            _kancaTak();
          },
          onWebResourceError: (e) {
            if ((e.isForMainFrame ?? true) && mounted) {
              setState(() {
                _yukleniyor = false;
                _hata = e.description;
              });
            }
          },
        ),
      );
    _w = w;
    if (widget.p.belgeYakala) {
      _toplayici = TebligatToplayici(context.depo);
    }
    if (widget.p.evrakYakala) _evrak = EvrakToplayici(context.depo);
    if (widget.p.belgeYakala || widget.p.evrakYakala) {
      unawaited(_belgeYakalamayiKur(w));
    }
    unawaited(
      w.loadRequest(Uri.parse(widget.p.adres())).catchError((Object e) {
        if (mounted) {
          setState(() {
            _yukleniyor = false;
            _hata = '$e';
          });
        }
      }),
    );
  }

  Future<void> _belgeYakalamayiKur(WebViewController w) async {
    try {
      await w.addJavaScriptChannel(
        'AjandaBelge',
        onMessageReceived: (m) {
          try {
            final j = jsonDecode(m.message) as Map<String, dynamic>;
            _belge(base64Decode(j['b64'] as String), _adAyikla(j['ad'] ?? ''));
          } catch (_) {}
        },
      );
    } catch (_) {}
    try {
      await w.addUserScript(const WebViewUserScript(source: _yakalamaBetigi));
    } catch (_) {}
    try {
      await w.setDownloadDelegate(
        WebViewDownloadDelegate(
          onDownloadRequest: _indirmeIstegi,
          onDownloadResult: (r) async {
            final yol = r.path;
            if (r.status == WebViewDownloadStatus.completed && yol != null) {
              try {
                final f = File(yol);
                await _belge(await f.readAsBytes(), f.uri.pathSegments.last);
              } catch (_) {}
            }
          },
        ),
      );
    } catch (_) {}
  }

  Future<WebViewDownloadDecision> _indirmeIstegi(
    WebViewDownloadRequest r,
  ) async {
    final ad =
        r.suggestedFilename ??
        _adAyikla(r.contentDisposition ?? '', adres: r.url);
    if (r.supportedActions.contains(WebViewDownloadAction.saveToFile)) {
      final k = await getTemporaryDirectory();
      final d = Directory('${k.path}${Platform.pathSeparator}uets_indirilen');
      if (!await d.exists()) await d.create(recursive: true);
      final guvenli = ad.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      return WebViewDownloadDecision.saveToFile(
        '${d.path}${Platform.pathSeparator}'
        '${DateTime.now().millisecondsSinceEpoch}_$guvenli',
      );
    }
    // Android: dosyayı sayfanın oturumuyla kendimiz indiririz
    unawaited(_bagIndir(r.url, ad));
    return const WebViewDownloadDecision.handledExternally();
  }

  /// Content-Disposition başlığından ya da adresten dosya adı.
  String _adAyikla(String s, {String adres = ''}) {
    final m = RegExp(
      r'''filename\*?\s*=\s*(?:UTF-8'')?"?([^";]+)"?''',
      caseSensitive: false,
    ).firstMatch(s);
    var ad = m == null ? (s.contains('=') ? '' : s) : m.group(1)!;
    try {
      ad = Uri.decodeComponent(ad);
    } catch (_) {}
    if (ad.trim().isEmpty && adres.isNotEmpty) {
      ad = Uri.tryParse(adres)?.pathSegments.lastOrNull ?? '';
    }
    return ad.split(RegExp(r'[\\/]')).last.trim();
  }

  Future<void> _kancaTak() async {
    final w = _w;
    if (w == null || !(widget.p.belgeYakala || widget.p.evrakYakala)) return;
    try {
      await w.runJavaScript(_yakalamaBetigi);
    } catch (_) {}
  }

  Future<bool> _bagIndir(String adres, String ad) async {
    final w = _w;
    if (w == null) return false;
    try {
      final r = await w.callAsyncJavaScript(
        _indirmeBetigi,
        arguments: {'adres': adres},
        timeout: const Duration(seconds: 45),
      );
      if (r is String && r.isNotEmpty) {
        return await _belge(base64Decode(r), ad);
      }
    } catch (_) {}
    return false;
  }

  Future<bool> _belge(Uint8List veri, String ad) async {
    final e = _evrak;
    if (e != null) {
      final b = await e.belgeGeldi(veri, ad);
      if (b == null || !mounted) return false;
      setState(() => _yakalanan++);
      _durum('$_yakalanan evrak kaydedildi: ${b.ad}');
      return true;
    }
    final t = _toplayici;
    if (t == null) return false;
    final b = await t.belgeGeldi(veri, ad);
    if (b == null || !mounted) return false;
    setState(() => _yakalanan++);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        content: Text(
          '${b.tur} kaydedildi'
          '${b.dosyaId.isEmpty ? '' : ' (${context.depo.dosyaBasligi(b.dosyaId)})'}.',
        ),
        action: SnackBarAction(
          label: 'Tebligatlarım',
          onPressed: _tebligatlarim,
        ),
      ),
    );
    return true;
  }

  void _tebligatlarim() =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const TebligatlarimEkrani()));

  Future<Map<String, dynamic>> _oku() async {
    final w = _w!;
    try {
      final r = await w.callAsyncJavaScript(_okumaBetigi);
      if (r is String) return jsonDecode(r) as Map<String, dynamic>;
      if (r is Map) return Map<String, dynamic>.from(r);
    } catch (_) {}
    // Eski yol: yalnız metin
    final r = await w.runJavaScriptReturningResult(
      'document.body ? document.body.innerText : ""',
    );
    var metin = r is String ? r : r.toString();
    if (metin.startsWith('"') && metin.endsWith('"')) {
      try {
        metin = jsonDecode(metin) as String;
      } catch (_) {}
    }
    return {'metin': metin, 'baglantilar': const []};
  }

  /// "Tebligatları çek": UETS'de seçenek sorar.
  Future<void> _cekSecimi() async {
    if (widget.p.evrakYakala) return _uyapSecimi();
    if (!widget.p.belgeYakala) return _cek();
    final secim = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Hangi tebligatlar çekilsin?',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Uygulama tebligatları sırayla açar, üst yazı ve evrakı '
                'indirip Tebligatlarım\'a ekler, süreleri atar.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.mark_email_unread_outlined),
              title: const Text('Okunmamış tebligatlar'),
              onTap: () => Navigator.pop(c, 'okunmamis'),
            ),
            ListTile(
              leading: const Icon(Icons.all_inbox_outlined),
              title: const Text('Tüm tebligatlar'),
              subtitle: const Text('Daha önce çekilenler tekrar eklenmez'),
              onTap: () => Navigator.pop(c, 'tum'),
            ),
            ListTile(
              leading: const Icon(Icons.list_alt),
              title: const Text('Yalnız listeyi oku'),
              subtitle: const Text('Tebligatları açmadan tarihleri al'),
              onTap: () => Navigator.pop(c, 'liste'),
            ),
          ],
        ),
      ),
    );
    if (secim == null || !mounted) return;
    if (secim == 'liste') return _cek();
    return _topluCek(yalnizOkunmamis: secim == 'okunmamis');
  }

  Future<void> _uyapSecimi() async {
    final secim = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.travel_explore),
              title: const Text('Vekili olduğum tüm dosyaları çek'),
              subtitle: const Text(
                'UYAP\'taki dosyalarınızı tek tek açar, uygulamada yoksa '
                'oluşturur, tüm evrakları Belgeler sekmesine ekler',
              ),
              onTap: () => Navigator.pop(c, 'tum'),
            ),
            ListTile(
              leading: const Icon(Icons.auto_mode),
              title: const Text('Uygulamadaki dosyalarımı sorgula'),
              subtitle: const Text(
                'Her dosyayı yargı türü, mahkeme ve esas no ile bulur, '
                'Evraklar\'daki belgeleri dosyanın Belgeler sekmesine ekler',
              ),
              onTap: () => Navigator.pop(c, 'oto'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Açık dosyanın evraklarını çek'),
              subtitle: const Text('UYAP\'ta açtığınız dosyanın evrakları'),
              onTap: () => Navigator.pop(c, 'acik'),
            ),
            ListTile(
              leading: const Icon(Icons.list_alt),
              title: const Text('Dosya ve duruşma listesini oku'),
              onTap: () => Navigator.pop(c, 'liste'),
            ),
          ],
        ),
      ),
    );
    if (secim == null || !mounted) return;
    switch (secim) {
      case 'liste':
        return _cek();
      case 'acik':
        return _calistir(() async {
          final d = await _acikDosya();
          if (d != null) await _evraklariCek(d);
        });
      case 'oto':
        return _calistir(_otoSorgu);
      case 'tum':
        return _calistir(_tumDosyalar);
    }
  }

  Future<void> _calistir(Future<void> Function() is_) async {
    if (_calisiyor) return;
    final once = _yakalanan;
    setState(() {
      _calisiyor = true;
      _iptal = false;
      _ilerleme = 'Başlıyor…';
    });
    String? hata;
    try {
      await is_();
    } catch (e) {
      hata = '$e';
    } finally {
      _evrak?.dosyaId = null;
      if (mounted) {
        setState(() {
          _calisiyor = false;
          _ilerleme = null;
        });
      }
    }
    if (!mounted) return;
    final n = _yakalanan - once;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 5),
        content: Text(
          hata != null
              ? 'İşlem yarıda kaldı: $hata'
              : n > 0
              ? '$n evrak ilgili dosyaların Belgeler sekmesine eklendi.'
              : (_sonUyari ??
                    'Yeni evrak bulunamadı. Evraklar listesinin açık olduğu '
                        'sayfada "Açık dosyanın evraklarını çek"i deneyin; '
                        'olmazsa sayfa metnini bana gönderin.'),
        ),
        action: SnackBarAction(
          label: 'Sayfa metni',
          onPressed: () async {
            final v = await _oku();
            if (mounted) metniKopyala(context, '${v['metin']}');
          },
        ),
      ),
    );
    _sonUyari = null;
  }

  String? _sonUyari;

  /// UYAP'ta açık olan dosyayı uygulamadaki dosyayla eşleştirir.
  Future<Dosya?> _acikDosya() async {
    final v = await _oku();
    if (!mounted) return null;
    final depo = context.depo;
    final l = uyapCozumle('${v['metin']}', depo.dosyalar);
    final eslesen = l.where((u) => u.dosyaId != null).firstOrNull;
    if (eslesen != null) return depo.dosya(eslesen.dosyaId);
    String? secili;
    final ilk = l.firstOrNull;
    final yeni = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Evraklar hangi dosyaya eklensin?'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ilk != null)
                Text('UYAP\'ta görünen: ${ilk.mahkeme} ${ilk.esasNo}'),
              bosluk,
              DosyaSecici(secili: null, degisti: (v) => secili = v),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Vazgeç'),
          ),
          if (ilk != null)
            TextButton(
              onPressed: () => Navigator.pop(c, 'yeni'),
              child: const Text('Yeni dosya olarak ekle'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'sec'),
            child: const Text('Seçili dosyaya ekle'),
          ),
        ],
      ),
    );
    if (yeni == 'yeni' && ilk != null) {
      final d = Dosya(id: yeniId(), esasNo: ilk.esasNo, mahkeme: ilk.mahkeme);
      depo.dosyaKaydet(d);
      return d;
    }
    if (yeni == 'sec' && secili != null) return depo.dosya(secili);
    return null;
  }

  /// Açık dosyanın Evraklar bölümündeki tüm belgeleri indirir.
  Future<void> _evraklariCek(Dosya d) async {
    final w = _w!;
    final e = _evrak!;
    e.dosyaId = d.id;
    final baslik = context.depo.dosyaBasligi(d.id);
    // Duruşmalar: dosya sayfasındaki ve "Duruşma" sekmesindeki saatli tarihler
    _durum('$baslik: duruşmalar okunuyor…');
    final bugun = gunBasi(DateTime.now());
    final onceki = <DateTime>{};
    void ekle(Iterable<DateTime> l) {
      final depo = context.depo;
      for (final t in l) {
        if (t.isBefore(bugun.subtract(const Duration(days: 400)))) continue;
        if (depo.dosyaDurusmalari(d.id).any((x) => x.tarih == t)) continue;
        depo.durusmaKaydet(Durusma(id: yeniId(), dosyaId: d.id, tarih: t));
      }
    }

    // 1) Sayfada "duruşma" geçen satırlardaki saatli tarihler
    final ilk = '${(await _oku())['metin']}';
    if (!mounted) return;
    onceki.addAll(saatliTarihler(ilk));
    ekle(
      saatliTarihler(
        ilk
            .split('\n')
            .where(
              (l) =>
                  RegExp('duruşma|durusma', caseSensitive: false).hasMatch(l),
            )
            .join('\n'),
      ),
    );
    // 2) "Duruşma" sekmesi açılınca yeni görünen saatli tarihler
    try {
      final r = await w.callAsyncJavaScript(
        _menuBetigi,
        arguments: {
          'kelimeler': ['duruşmalar', 'duruşma bilgileri', 'duruşma'],
        },
      );
      if (r == true) {
        await _bekle(2000);
        final ikinci = '${(await _oku())['metin']}';
        if (!mounted) return;
        ekle(saatliTarihler(ikinci).where((t) => !onceki.contains(t)));
      }
    } catch (_) {}
    _durum('$baslik: Evraklar açılıyor…');
    try {
      await w.callAsyncJavaScript(
        _menuBetigi,
        arguments: {
          'kelimeler': [
            'evraklar',
            'evrak',
            'dosya evrakları',
            'evrak listesi',
          ],
        },
      );
    } catch (_) {}
    await _bekle(2500);
    // Sayfadaki doğrudan bağlantılar
    final v = await _oku();
    for (final b in (v['baglantilar'] as List?) ?? const []) {
      if (_iptal) return;
      if (b is Map) await _bagIndir('${b['h']}', '${b['t'] ?? ''}');
    }
    List adlar = const [];
    try {
      adlar = jsonDecode(
        '${await w.callAsyncJavaScript(_evrakListesiBetigi)}',
      ) as List;
    } catch (_) {}
    for (var i = 0; i < adlar.length && !_iptal && mounted; i++) {
      _durum('$baslik: evrak ${i + 1} / ${adlar.length}');
      final adres = await w.currentUrl();
      try {
        await w.callAsyncJavaScript(_evrakAcBetigi, arguments: {'sira': i});
      } catch (_) {}
      await _bekle(1800);
      try {
        await w.callAsyncJavaScript(_belgeDugmeleriBetigi);
      } catch (_) {}
      final ic = await _oku();
      for (final b in (ic['baglantilar'] as List?) ?? const []) {
        if (b is Map) await _bagIndir('${b['h']}', '${adlar[i]}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (await w.currentUrl() != adres && adres != null) {
        if (await w.canGoBack()) await w.goBack();
        await _bekle(1500);
      } else {
        try {
          await w.callAsyncJavaScript(_kapatBetigi);
        } catch (_) {}
      }
      // Liste yeniden çizildiyse işaretleri tazele
      try {
        await w.callAsyncJavaScript(_evrakListesiBetigi);
      } catch (_) {}
    }
  }

  static const _esasDeseni = r'\d{4}\s*/\s*\d{1,7}';

  /// Listede görünen dosyaları tek tek açıp evraklarını çeker.
  Future<int> _listedekiDosyalar(Set<String> gorulen) async {
    final w = _w!;
    var n = 0;
    for (var sayfa = 0; sayfa < 30 && !_iptal; sayfa++) {
      final satirlar = await _satirlar(desen: _esasDeseni);
      final listeAdresi = await w.currentUrl();
      final yeni = satirlar.where((x) => !gorulen.contains(x.metin)).toList();
      if (yeni.isEmpty) break;
      for (final s in yeni) {
        if (_iptal || !mounted) return n;
        gorulen.add(s.metin);
        final depo = context.depo;
        final u = uyapCozumle(s.metin, depo.dosyalar).firstOrNull;
        if (u == null) continue;
        Dosya? d = depo.dosya(u.dosyaId);
        if (d == null) {
          d = Dosya(id: yeniId(), esasNo: u.esasNo, mahkeme: u.mahkeme);
          depo.dosyaKaydet(d);
        }
        for (final t in u.durusmalar) {
          if (!depo.dosyaDurusmalari(d.id).any((x) => x.tarih == t)) {
            depo.durusmaKaydet(Durusma(id: yeniId(), dosyaId: d.id, tarih: t));
          }
        }
        n++;
        _durum('Dosya $n: ${d.baslik} açılıyor…');
        Object? acildi;
        try {
          acildi = await w.callAsyncJavaScript(
            _satirAcBetigi,
            arguments: {'metin': s.metin, 'secici': _satirSecici},
          );
        } catch (_) {}
        if (acildi != true) continue;
        await _bekle(3000);
        if (!mounted) return n;
        await _evraklariCek(d);
        // Listeye dön
        if (await w.currentUrl() != listeAdresi && listeAdresi != null) {
          if (await w.canGoBack()) await w.goBack();
          await _bekle(2000);
        } else {
          for (var k = 0; k < 2; k++) {
            try {
              await w.callAsyncJavaScript(_kapatBetigi);
            } catch (_) {}
            await _bekle(1000);
          }
        }
      }
      Object? ileri;
      try {
        ileri = await w.callAsyncJavaScript(_sonrakiSayfaBetigi);
      } catch (_) {}
      if (ileri != true) break;
      await _bekle(3000);
    }
    return n;
  }

  /// Vekili olunan tüm dosyalar: önce açık listedekiler, sonra her yargı
  /// türü için sorgu yapılıp çıkan liste.
  Future<void> _tumDosyalar() async {
    final w = _w!;
    final gorulen = <String>{};
    var toplam = await _listedekiDosyalar(gorulen);
    if (_iptal || !mounted) return;
    for (final yargi in const [
      'hukuk',
      'ceza',
      'idari',
      'icra',
      'satış',
      'cbs',
      'adli tıp',
    ]) {
      if (_iptal || !mounted) return;
      _durum(
        '${yargi[0].toUpperCase()}${yargi.substring(1)} dosyaları sorgulanıyor…',
      );
      try {
        await w.callAsyncJavaScript(
          _menuBetigi,
          arguments: {
            'kelimeler': [
              'dosya sorgulama',
              'dosya sorgu',
              'dosyalarım',
              'vekil olduğum dosyalar',
            ],
          },
        );
      } catch (_) {}
      await _bekle(2500);
      if (await _form('yargi', {'yargi': yargi}) != 'ok') continue;
      await _bekle(1500);
      if (await _form('sorgula', {}) != 'ok') continue;
      await _bekle(4000);
      toplam += await _listedekiDosyalar(gorulen);
    }
    if (toplam == 0) {
      _sonUyari =
          'UYAP\'ta dosya listesi bulunamadı. "Dosya Sorgulama" ekranında '
          'dosyalarınızı listeleyip tekrar deneyin; olmazsa sayfa metnini '
          'bana gönderin, ona göre düzeltirim.';
    }
  }

  Future<String> _form(String adim, Map<String, Object?> a) async {
    try {
      final r = await _w!.callAsyncJavaScript(
        _sorguFormuBetigi,
        arguments: {'adim': adim, ...a},
      );
      return '$r';
    } catch (_) {
      return 'yok';
    }
  }

  /// Uygulamadaki dosyaları UYAP'ta tek tek sorgulayıp evraklarını çeker.
  Future<void> _otoSorgu() async {
    final depo = context.depo;
    final dosyalar = depo.dosyalar
        .where((d) => !d.arsiv && !d.davasiz && esasParca(d.esasNo) != null)
        .toList();
    var basarisiz = 0;
    var basarili = 0;
    for (var i = 0; i < dosyalar.length && !_iptal && mounted; i++) {
      final d = dosyalar[i];
      final (yil, sira) = esasParca(d.esasNo)!;
      _durum('Dosya ${i + 1} / ${dosyalar.length}: ${d.baslik} sorgulanıyor…');
      try {
        await _w!.callAsyncJavaScript(
          _menuBetigi,
          arguments: {
            'kelimeler': [
              'dosya sorgulama',
              'dosya sorgu',
              'dosya sorgulama işlemleri',
            ],
          },
        );
      } catch (_) {}
      await _bekle(2500);
      final a = {
        'yargi': yargiTuru(d),
        'mahkeme': d.mahkeme,
        'yil': yil,
        'sira': sira,
      };
      final y = await _form('yargi', a);
      await _bekle(1500);
      final m = await _form('mahkeme', a);
      await _bekle(1500);
      final e = await _form('esas', a);
      if (e != 'ok') {
        basarisiz++;
        _sonUyari =
            'UYAP sorgu formu doldurulamadı (yargı: $y, mahkeme: $m, esas: $e). '
            'Dosyayı UYAP\'ta kendiniz açıp "Açık dosyanın evraklarını çek"i '
            'kullanın ve sorgu sayfasının metnini bana gönderin.';
        if (basarili == 0 && basarisiz >= 2) break;
        continue;
      }
      await _form('sorgula', a);
      await _bekle(3500);
      if (await _form('sonuc', a) != 'ok') {
        basarisiz++;
        _sonUyari ??= '${d.baslik} UYAP sonuçlarında bulunamadı.';
        if (basarili == 0 && basarisiz >= 2) break;
        continue;
      }
      await _bekle(3000);
      if (!mounted) return;
      await _evraklariCek(d);
      basarili++;
    }
    if (basarili == 0 && dosyalar.isEmpty) {
      _sonUyari = 'Esas numarası olan dosya yok.';
    }
  }

  Future<void> _bekle(int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    final w = _w;
    if (w == null) return;
    for (var i = 0; i < 20; i++) {
      try {
        final r = await w.runJavaScriptReturningResult('document.readyState');
        if ('$r'.contains('complete')) return;
      } catch (_) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<List<({String metin, bool okunmamis})>> _satirlar({
    String desen = r'\d{1,2}[./-]\d{1,2}[./-]\d{4}',
  }) async {
    try {
      final r = await _w!.callAsyncJavaScript(
        _satirlarBetigi,
        arguments: {'secici': _satirSecici, 'desen': desen},
      );
      final l = jsonDecode('$r') as List;
      return [
        for (final e in l)
          (metin: '${e['metin']}', okunmamis: e['okunmamis'] == true),
      ];
    } catch (_) {
      return const [];
    }
  }

  void _durum(String? m) {
    if (mounted) setState(() => _ilerleme = m);
  }

  /// Tebligatları tek tek açıp belgelerini indirir.
  Future<void> _topluCek({required bool yalnizOkunmamis}) async {
    final w = _w;
    final t = _toplayici;
    if (w == null || t == null || _calisiyor) return;
    setState(() {
      _calisiyor = true;
      _iptal = false;
      _ilerleme = 'Tebligat listesi aranıyor…';
    });
    final baslangic = _yakalanan;
    var acilan = 0;
    var bulunan = 0;
    try {
      var satirlar = await _satirlar();
      if (satirlar.isEmpty && widget.p.listeMenusu.isNotEmpty) {
        try {
          await w.callAsyncJavaScript(
            _menuBetigi,
            arguments: {'kelimeler': widget.p.listeMenusu},
          );
        } catch (_) {}
        await _bekle(3500);
        satirlar = await _satirlar();
      }
      final gorulen = <String>{};
      for (var sayfa = 0; sayfa < 15 && !_iptal; sayfa++) {
        if (!mounted) return;
        final veri = await _oku();
        if (!mounted) return;
        t.liste = uetsCozumle('${veri['metin'] ?? ''}', context.depo.dosyalar);
        final hedef = satirlar
            .where(
              (s) =>
                  !gorulen.contains(s.metin) &&
                  (!yalnizOkunmamis || s.okunmamis),
            )
            .toList();
        bulunan += hedef.length;
        final listeAdresi = await w.currentUrl();
        for (final s in hedef) {
          if (_iptal || !mounted) break;
          gorulen.add(s.metin);
          acilan++;
          _durum('Tebligat $acilan / $bulunan açılıyor…');
          t
            ..yeniGrup()
            ..aktif = uetsCozumle(s.metin, context.depo.dosyalar).firstOrNull;
          Object? acildi;
          try {
            acildi = await w.callAsyncJavaScript(
              _satirAcBetigi,
              arguments: {'metin': s.metin, 'secici': _satirSecici},
            );
          } catch (_) {}
          if (acildi != true) continue;
          await _bekle(2500);
          // Bağlantıları indir, üst yazı/indir düğmelerine bas
          final ic = await _oku();
          for (final b in (ic['baglantilar'] as List?) ?? const []) {
            if (b is Map) await _bagIndir('${b['h']}', '${b['t'] ?? ''}');
          }
          try {
            await w.callAsyncJavaScript(_belgeDugmeleriBetigi);
          } catch (_) {}
          await Future<void>.delayed(const Duration(seconds: 3));
          // Listeye dön
          final simdi = await w.currentUrl();
          if (simdi != listeAdresi && listeAdresi != null) {
            if (await w.canGoBack()) await w.goBack();
            await _bekle(1500);
            if (await w.currentUrl() != listeAdresi) {
              await w.loadRequest(Uri.parse(listeAdresi));
              await _bekle(2500);
            }
          } else {
            try {
              await w.callAsyncJavaScript(_kapatBetigi);
            } catch (_) {}
            await _bekle(1200);
          }
        }
        if (yalnizOkunmamis || _iptal) break;
        // Tüm tebligatlar: sonraki sayfa
        Object? ileri;
        try {
          ileri = await w.callAsyncJavaScript(_sonrakiSayfaBetigi);
        } catch (_) {}
        if (ileri != true) break;
        _durum('Sonraki sayfa açılıyor…');
        await _bekle(3000);
        satirlar = await _satirlar();
        if (satirlar.every((s) => gorulen.contains(s.metin))) break;
      }
      t.aktif = null;
      if (!mounted) return;
      final eklenen = _yakalanan - baslangic;
      final mesaj = acilan == 0
          ? (yalnizOkunmamis
                ? 'Okunmamış tebligat bulunamadı. "Tüm tebligatlar"ı deneyin; '
                      'yine olmazsa böcek simgesiyle sayfa metnini bana gönderin.'
                : 'Tebligat listesi bulunamadı. Tebligat listesinin açık '
                      'olduğu sayfada tekrar deneyin.')
          : '$acilan tebligat açıldı, $eklenen belge Tebligatlarım\'a eklendi.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          content: Text(mesaj),
          duration: const Duration(seconds: 5),
          action: eklenen > 0
              ? SnackBarAction(label: 'Aç', onPressed: _tebligatlarim)
              : SnackBarAction(
                  label: 'Sayfa metni',
                  onPressed: () async {
                    final v = await _oku();
                    if (mounted) metniKopyala(context, '${v['metin']}');
                  },
                ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(persist: false, content: Text('Tebligatlar çekilemedi: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _calisiyor = false;
          _ilerleme = null;
        });
      }
    }
  }

  Future<void> _cek() async {
    final w = _w;
    if (w == null || _calisiyor) return;
    setState(() => _calisiyor = true);
    try {
      var veri = await _oku();
      var metin = (veri['metin'] ?? '') as String;
      if (!mounted) return;
      if (widget.p.belgeYakala) {
        var liste = uetsCozumle(metin, context.depo.dosyalar);
        // Liste açık değilse "Gelen tebligatlar" menüsünü bulup aç
        if (liste.isEmpty && widget.p.listeMenusu.isNotEmpty) {
          Object? tiklandi;
          try {
            tiklandi = await w.callAsyncJavaScript(
              _menuBetigi,
              arguments: {'kelimeler': widget.p.listeMenusu},
            );
          } catch (_) {}
          if (tiklandi == true) {
            await Future<void>.delayed(const Duration(seconds: 4));
            veri = await _oku();
            metin = (veri['metin'] ?? '') as String;
            if (!mounted) return;
            liste = uetsCozumle(metin, context.depo.dosyalar);
          }
        }
        _toplayici?.liste = liste;
        // Sayfadaki belge bağlantılarını indir
        final baglar = (veri['baglantilar'] as List?) ?? const [];
        for (final b in baglar) {
          if (b is! Map) continue;
          final h = '${b['h']}';
          await _bagIndir(h, '${b['t'] ?? ''}');
        }
      }
      if (mounted) await widget.p.isle(context, metin);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(persist: false, content: Text('Sayfa okunamadı: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  Future<void> _adresiKaydet() async {
    final u = await _w?.currentUrl();
    if (u == null || !mounted) return;
    widget.p.adresKaydet(u);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        content: Text('${widget.p.ad} artık bu adresten açılacak: $u'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    if (w == null) {
      return _UetsMasaustu(widget.p, hata: _kurulumHatasi);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.p.ad),
        actions: [
          IconButton(
            tooltip: 'Geri',
            icon: const Icon(Icons.arrow_back_ios_new),
            onPressed: () async {
              if (await w.canGoBack()) await w.goBack();
            },
          ),
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: w.reload,
          ),
          if (widget.p.belgeYakala)
            IconButton(
              tooltip: 'Tebligatlarım',
              icon: Badge(
                isLabelVisible: _yakalanan > 0,
                label: Text('$_yakalanan'),
                child: const Icon(Icons.folder_special_outlined),
              ),
              onPressed: _tebligatlarim,
            ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'giris':
                  w.loadRequest(Uri.parse(widget.p.adres()));
                case 'kaydet':
                  _adresiKaydet();
                case 'tarayici':
                  launchUrl(
                    Uri.parse(widget.p.adres()),
                    mode: LaunchMode.externalApplication,
                  );
                case 'yapistir':
                  portalYapistir(context, widget.p);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'giris',
                child: Text('Giriş sayfasına dön'),
              ),
              const PopupMenuItem(
                value: 'kaydet',
                child: Text('Bu sayfayı açılış adresi yap'),
              ),
              const PopupMenuItem(
                value: 'tarayici',
                child: Text('Tarayıcıda aç'),
              ),
              const PopupMenuItem(
                value: 'yapistir',
                child: Text('Sayfa metni yapıştır'),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: w),
          if (_yukleniyor && !_calisiyor)
            IgnorePointer(
              child: Center(child: TeraziBekleme('${widget.p.ad} açılıyor…')),
            ),
          if (_calisiyor)
            ColoredBox(
              color: Colors.black26,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TeraziBekleme(
                      _ilerleme ??
                          (widget.p.belgeYakala
                              ? 'Tebligatlar ve belgeler çekiliyor…'
                              : 'Dosyalar okunuyor…'),
                    ),
                    if (_ilerleme != null) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: () => setState(() => _iptal = true),
                        child: const Text('Durdur'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_hata != null)
            _HataKutusu(_hata!, adres: widget.p.adres(), yenile: w.reload),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _calisiyor ? null : _cekSecimi,
        icon: const Icon(Icons.download_done),
        label: Text(widget.p.okuEtiketi),
      ),
    );
  }
}

class _UetsMasaustu extends StatelessWidget {
  final Portal p;
  final String? hata;
  const _UetsMasaustu(this.p, {this.hata});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(p.ad)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(p.masaustuAciklama, style: const TextStyle(height: 1.4)),
          if (hata != null) ...[
            const SizedBox(height: 8),
            Text(
              'Ayrıntı: $hata',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
          bosluk,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(p.adres()),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_browser),
                label: Text('${p.ad}\'yi tarayıcıda aç'),
              ),
              OutlinedButton.icon(
                onPressed: () => portalYapistir(context, p),
                icon: const Icon(Icons.content_paste),
                label: const Text('Sayfa metnini yapıştır'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> uetsYapistir(BuildContext context) =>
    portalYapistir(context, uetsPortal);

Future<void> portalYapistir(BuildContext context, Portal p) async {
  final c = TextEditingController();
  final veri = await Clipboard.getData(Clipboard.kTextPlain);
  if (veri?.text != null) c.text = veri!.text!;
  if (!context.mounted) return;
  final metin = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('${p.ad} sayfa metni'),
      content: SizedBox(
        width: 560,
        child: TextField(
          controller: c,
          maxLines: 12,
          minLines: 6,
          decoration: kutu('Kopyaladığınız metin'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Bilgileri bul'),
        ),
      ],
    ),
  );
  if (metin == null || metin.trim().isEmpty || !context.mounted) return;
  await p.isle(context, metin);
}

Future<void> uetsMetniniIsle(BuildContext context, String metin) async {
  final liste = uetsCozumle(metin, context.depo.dosyalar);
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => UetsSonucEkrani(liste, hamMetin: metin)),
  );
}

class UetsSonucEkrani extends StatefulWidget {
  final List<UetsTebligat> liste;
  final String hamMetin;
  const UetsSonucEkrani(this.liste, {super.key, required this.hamMetin});
  @override
  State<UetsSonucEkrani> createState() => _UetsSonucEkraniState();
}

class _UetsSonucEkraniState extends State<UetsSonucEkrani> {
  final _eklenen = <int>{};

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulunan tebligatlar'),
        actions: [
          IconButton(
            tooltip: 'Sayfa metnini kopyala (sorun bildirmek için)',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => metniKopyala(context, widget.hamMetin),
          ),
        ],
      ),
      body: widget.liste.isEmpty
          ? const BosMesaj(
              'Bu sayfada tebligat bulunamadı. Tebligat listesinin açık '
              'olduğu sayfada tekrar deneyin.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Her tebligat için "Süre ekle"ye basın; tebliğ tarihi '
                    '(UETS\'ye ulaşma + 5 gün) otomatik hesaplanır, siz yalnızca '
                    'süre türünü seçersiniz.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                for (var i = 0; i < widget.liste.length; i++)
                  _satir(context, i, widget.liste[i], depo.dosyaBasligi),
              ],
            ),
    );
  }

  Widget _satir(
    BuildContext context,
    int i,
    UetsTebligat t,
    String Function(String?) baslik,
  ) {
    final eklendi = _eklenen.contains(i);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: Icon(
          eklendi ? Icons.check_circle : Icons.mark_email_unread_outlined,
          color: eklendi ? Colors.green : durusmaRengi,
        ),
        title: Text(t.ozet, maxLines: 3, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            'UETS: ${gunFmt(t.tarih)} → tebliğ ${gunFmt(uetsTeblig(t.tarih))}',
            if (t.dosyaId != null)
              baslik(t.dosyaId)
            else if (t.esasNo != null)
              '${t.esasNo} (dosya bulunamadı)',
          ].join('\n'),
        ),
        isThreeLine: true,
        trailing: eklendi
            ? null
            : FilledButton.tonal(
                onPressed: () async {
                  final depo = context.depo;
                  // E-posta/SMS'ten açılmış bekleyen kayıt varsa onu tamamla
                  final bekleyen = depo.isler
                      .where(
                        (x) =>
                            x.otomatik &&
                            !x.tamamlandi &&
                            x.sureMiktar == null &&
                            x.uetsTarihi != null &&
                            ayniGun(x.uetsTarihi!, t.tarih) &&
                            !(x.kaynak ?? '').contains('uets'),
                      )
                      .firstOrNull;
                  if (bekleyen != null) bekleyen.dosyaId ??= t.dosyaId;
                  final r = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => bekleyen != null
                          ? IsFormu(is_: bekleyen)
                          : IsFormu(
                              tebligat: true,
                              dosyaId: t.dosyaId,
                              uetsTarihi: t.tarih,
                            ),
                    ),
                  );
                  if (r != null && bekleyen != null) {
                    bekleyen.kaynak = '${bekleyen.kaynak}+uets';
                    depo.isKaydet(bekleyen);
                  }
                  if (r != null && mounted) setState(() => _eklenen.add(i));
                },
                child: const Text('Süre ekle'),
              ),
      ),
    );
  }
}

/// E-posta / SMS'ten otomatik açılan tebligat kayıtları (hatalıysa silinir).
class OtomatikTebligatlarEkrani extends StatelessWidget {
  const OtomatikTebligatlarEkrani({super.key});

  static String kaynakMetni(String? k) => (k ?? '')
      .split('+')
      .map(
        (e) => switch (e) {
          'e-posta' => 'E-posta',
          'sms' => 'SMS',
          'uets' => 'UETS',
          _ => e,
        },
      )
      .join(' + ');

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final l = depo.isler.where((i) => i.otomatik).toList()
      ..sort(
        (a, b) =>
            (b.uetsTarihi ?? b.sonGun).compareTo(a.uetsTarihi ?? a.sonGun),
      );
    return Scaffold(
      appBar: AppBar(title: const Text('Otomatik yakalanan tebligatlar')),
      body: l.isEmpty
          ? const BosMesaj(
              playSurumu
                  ? 'Henüz otomatik kaydedilen tebligat yok.'
                  : 'Henüz e-posta veya SMS\'ten yakalanan tebligat yok.',
            )
          : ListView(
              children: [
                for (final i in l)
                  ExpansionTile(
                    leading: Icon(
                      i.tamamlandi
                          ? Icons.check_circle
                          : Icons.mark_email_unread_outlined,
                      color: i.tamamlandi ? Colors.green : durusmaRengi,
                    ),
                    title: Text(i.baslik.isEmpty ? 'Tebligat' : i.baslik),
                    subtitle: Text(
                      '${kaynakMetni(i.kaynak)} · UETS ${gunFmt(i.uetsTarihi ?? i.sonGun)}'
                      '${i.dosyaId == null ? '' : ' · ${depo.dosyaBasligi(i.dosyaId)}'}',
                    ),
                    children: [
                      if ((i.kaynakMetni ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Text(
                            i.kaynakMetni!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      OverflowBar(
                        children: [
                          TextButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Düzenle / süre gir'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => IsFormu(is_: i),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Hatalı, sil'),
                            onPressed: () async {
                              if (await onayla(
                                    context,
                                    'Bu kayıt silinsin mi? Aynı mesaj tekrar eklenmez.',
                                  ) &&
                                  context.mounted) {
                                depo.isSil(i.id);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _HataKutusu extends StatelessWidget {
  final String hata;
  final String adres;
  final VoidCallback yenile;
  const _HataKutusu(this.hata, {required this.adres, required this.yenile});
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 48),
              bosluk,
              Text(
                'Sayfa açılamadı ($hata).\nAdres: $adres',
                textAlign: TextAlign.center,
              ),
              bosluk,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(
                    onPressed: yenile,
                    child: const Text('Tekrar dene'),
                  ),
                  OutlinedButton(
                    onPressed: () => launchUrl(
                      Uri.parse(adres),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text('Tarayıcıda aç'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> metniKopyala(BuildContext context, String metin) async {
  await Clipboard.setData(ClipboardData(text: metin));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        persist: false,
        content: Text(
          'Sayfa metni kopyalandı; bana yapıştırıp gönderebilirsiniz.',
        ),
      ),
    );
  }
}
