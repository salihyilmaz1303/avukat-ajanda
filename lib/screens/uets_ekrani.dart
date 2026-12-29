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
import '../tebligat/uets_tarih.dart';
import '../uyap.dart';
import '../uyap_evrak.dart';
import '../uyap_servis.dart';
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

/// UETS sayfasının kendi servisinden gelen tebligat listesini dinler (gerçek
/// ulaşma tarihi buradadır) ve belgeyi aynı oturumla indirebilmek için
/// isteğin yetki başlığını yalnız sayfanın içinde tutar.
const _uetsDinleBetigi = r'''
(function () {
  if (window.__ajandaUets) return;
  var d = window.__ajandaUets = {kok: '', baslik: {}};
  function bizim(u) {
    try { var a = new URL(u, location.href); return /(^|\.)etebligat\.gov\.tr$/.test(a.hostname) && /\/messages(\/|\?|$)/.test(a.pathname + a.search) ? a : null; } catch (e) { return null; }
  }
  function cevap(u, m) {
    var a = bizim(u);
    if (!a || !m || m.length > 5000000) return;
    d.kok = a.origin + a.pathname.replace(/\/messages.*$/, '/messages');
    var c = m.trim().charAt(0);
    if ((c === '{' || c === '[') && window.AjandaVeri) AjandaVeri.postMessage(m);
  }
  var ac = XMLHttpRequest.prototype.open, yolla = XMLHttpRequest.prototype.send, bas = XMLHttpRequest.prototype.setRequestHeader;
  XMLHttpRequest.prototype.open = function (y, u) { this.__ajandaU = String(u); return ac.apply(this, arguments); };
  XMLHttpRequest.prototype.setRequestHeader = function (k, v) {
    if (bizim(this.__ajandaU) && /^authorization$|token/i.test(k)) d.baslik[k] = v;
    return bas.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function () {
    var x = this;
    this.addEventListener('load', function () {
      try {
        if (x.responseType === '' || x.responseType === 'text') cevap(x.__ajandaU, x.responseText);
        else if (x.responseType === 'json') cevap(x.__ajandaU, JSON.stringify(x.response));
      } catch (e) {}
    });
    return yolla.apply(this, arguments);
  };
  var f = window.fetch;
  d.fetch = f;
  window.fetch = function (i, o) {
    var u = String((i && i.url) || i);
    if (bizim(u)) {
      try { new Headers((o && o.headers) || (i && i.headers) || {}).forEach(function (v, k) { if (/^authorization$|token/i.test(k)) d.baslik[k] = v; }); } catch (e) {}
    }
    return f.apply(this, arguments).then(function (y) {
      if (bizim(u) && /json/.test(y.headers.get('content-type') || '')) y.clone().text().then(function (m) { cevap(u, m); }).catch(function () {});
      return y;
    });
  };
})();
''';

/// Tebligatın belgelerini UETS servisinden indirir: önce paketin tamamı,
/// olmazsa parçalar. Sonuç: [{ad, b64}].
const _uetsIndirBetigi = r'''
var d = window.__ajandaUets;
if (!d || !d.kok) return '[]';
var f = d.fetch.bind(window);
async function al(yol) {
  var y = await f(d.kok + '/' + encodeURIComponent(id) + yol, {headers: d.baslik, credentials: Object.keys(d.baslik).length ? 'same-origin' : 'include'});
  return y.ok ? y : null;
}
async function belge(y, ad) {
  var t = (y.headers.get('content-type') || '').toLowerCase();
  if (/html|json/.test(t)) return null;
  var b = await y.blob();
  if (b.size < 200 || b.size > 25000000) return null;
  var m = /filename\*?=(?:UTF-8'')?"?([^";]+)/i.exec(y.headers.get('content-disposition') || '');
  return await new Promise(function (ok) {
    var r = new FileReader();
    r.onload = function () { var s = String(r.result || ''); ok({ad: ad || (m ? m[1] : ''), b64: s.substring(s.indexOf(',') + 1)}); };
    r.onerror = function () { ok(null); };
    r.readAsDataURL(b);
  });
}
var l = [];
try { var y = await al('/_download'); if (y) { var b = await belge(y, ''); if (b) l.push(b); } } catch (e) {}
if (!l.length) {
  try {
    var p = await al('/parts');
    var j = p ? await p.json() : [];
    if (!Array.isArray(j)) j = j.data || j.content || j.parts || [];
    for (var i = 0; i < j.length && i < 40; i++) {
      var pid = j[i].id || j[i].partId;
      if (!pid) continue;
      var c = await al('/parts/' + encodeURIComponent(pid) + '/_download');
      var g = c ? await belge(c, j[i].name || j[i].fileName || j[i].filename || '') : null;
      if (g) l.push(g);
    }
  } catch (e) {}
}
return JSON.stringify(l);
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
  // "Gönderim Tarihi: 14.12.2026 · Okunma Tarihi: …" gibi başlıklı metin
  var tablo = r.closest('table, [role=table], [role=grid]');
  var bas = tablo ? tablo.querySelectorAll('thead th, [role=columnheader]') : [];
  var huc = r.querySelectorAll(':scope > td, :scope > [role=cell], :scope > [role=gridcell]');
  var e = t;
  if (bas.length && bas.length === huc.length) {
    e = Array.from(huc).map(function (h, i) {
      return ((bas[i].innerText || '').trim() + ': ' + (h.innerText || '')).replace(/\s+/g, ' ').trim();
    }).join(' · ');
  }
  sonuc.push({metin: t, okunmamis: okunmamis, etiketli: e});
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
  final _mesajlar = <String, UetsMesaj>{};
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
    unawaited(_ac(w));
  }

  /// Dinleyiciler ilk sayfadan önce kurulmalı; sayfa ondan sonra açılır.
  Future<void> _ac(WebViewController w) async {
    try {
      if (widget.p.evrakYakala) {
        await w.addUserScript(const WebViewUserScript(source: uyapDinleBetigi));
      } else if (widget.p.belgeYakala) {
        await _belgeYakalamayiKur(w);
      }
    } catch (_) {}
    try {
      await w.loadRequest(Uri.parse(widget.p.adres()));
    } catch (e) {
      if (mounted) {
        setState(() {
          _yukleniyor = false;
          _hata = '$e';
        });
      }
    }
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
      await w.addJavaScriptChannel(
        'AjandaVeri',
        onMessageReceived: (m) {
          try {
            for (final x in uetsMesajlari(jsonDecode(m.message))) {
              final eski = _mesajlar[x.id];
              // Ayrıntı cevabında tarih yoksa listedeki korunur
              _mesajlar[x.id] = eski == null
                  ? x
                  : UetsMesaj(
                      x.id,
                      x.metin.length > eski.metin.length ? x.metin : eski.metin,
                      x.ulasma ?? eski.ulasma,
                      x.okundu ?? eski.okundu,
                    );
            }
          } catch (_) {}
        },
      );
    } catch (_) {}
    for (final b in const [_uetsDinleBetigi, _yakalamaBetigi]) {
      try {
        await w.addUserScript(WebViewUserScript(source: b));
      } catch (_) {}
    }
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
    for (final b in [
      if (widget.p.evrakYakala)
        uyapDinleBetigi
      else ...[
        _uetsDinleBetigi,
        _yakalamaBetigi,
      ],
    ]) {
      try {
        await w.runJavaScript(b);
      } catch (_) {}
    }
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

  /// "Diğer": UETS'de öbür seçenekleri sorar.
  Future<void> _cekSecimi() async {
    if (widget.p.evrakYakala) return _uyapSecimi();
    if (!widget.p.belgeYakala) return _cek();
    final secim = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => const UetsSecenekleri(),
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
              title: const Text('Tüm dosyalarımı kaydet'),
              subtitle: const Text(
                'Açık ve kapalı bütün dosyalar ile duruşmalar; evraklar '
                'indirilmez, kısa sürer. Kapalılar Arşiv\'e eklenir. Savcılık '
                'dosyaları bu listede yoktur.',
              ),
              onTap: () => Navigator.pop(c, 'tum'),
            ),
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: const Text('Tüm dosyaları ve evraklarını çek'),
              subtitle: const Text(
                'Önce bütün dosyalar kaydedilir, sonra evraklar iner. Uzun '
                'sürer; durdurursanız sonra kaldığı yerden devam eder.',
              ),
              onTap: () => Navigator.pop(c, 'evrakli'),
            ),
            ListTile(
              leading: const Icon(Icons.auto_mode),
              title: const Text('Uygulamadaki dosyalarımın evraklarını çek'),
              subtitle: const Text(
                'Yeni dosya eklemez; arşivde olmayan dosyaların yeni '
                'evraklarını indirir',
              ),
              onTap: () => Navigator.pop(c, 'oto'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Açık dosyanın evraklarını çek'),
              subtitle: const Text(
                'UYAP\'ta en son açtığınız dosyanın evrakları',
              ),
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
        return _calistir(_acikDosyaEvraklari);
      case 'oto':
        return _calistir(() => _dosyalariCek(evrak: true, yalnizMevcut: true));
      case 'tum':
        return _calistir(() => _dosyalariCek(evrak: false));
      case 'evrakli':
        return _calistir(() => _dosyalariCek(evrak: true));
    }
  }

  /// UYAP işini çalıştırır; sonunda ne alındığını ve ne eksik kaldığını
  /// açıkça gösterir.
  Future<void> _calistir(Future<void> Function() is_) async {
    if (_calisiyor) return;
    _rapor.clear();
    _eksik.clear();
    setState(() {
      _calisiyor = true;
      _iptal = false;
      _ilerleme = 'Başlıyor…';
    });
    try {
      await is_();
    } on UyapIptal {
      _rapor.add('İşlem durduruldu. O ana kadar gelenler kaydedildi.');
    } catch (e) {
      _rapor.add('$e');
    } finally {
      if (mounted) {
        setState(() {
          _calisiyor = false;
          _ilerleme = null;
        });
      }
    }
    if (!mounted) return;
    final metin = [
      ..._rapor,
      if (_eksik.isNotEmpty) ...[
        '',
        'Alınamayanlar (${_eksik.length}):',
        for (final e in _eksik.take(30)) '• $e',
        if (_eksik.length > 30) '… ve ${_eksik.length - 30} tane daha',
        'Aynı düğmeye yeniden basarsanız yalnız eksikler indirilir.',
      ],
    ].join('\n');
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_eksik.isEmpty ? 'UYAP sonucu' : 'Eksik kalanlar var'),
        content: SingleChildScrollView(child: SelectableText(metin)),
        actions: [
          if (_eksik.isNotEmpty)
            TextButton(
              onPressed: () =>
                  metniKopyala(context, [..._rapor, ..._eksik].join('\n')),
              child: const Text('Kopyala'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  final _rapor = <String>[];
  final _eksik = <String>[];

  UyapServisi get _servis =>
      UyapServisi(_uyapIstek, iptal: () => _iptal || !mounted);

  Future<UyapYanit> _uyapIstek(String yol, Map<String, Object?>? govde) async {
    try {
      final adres = Uri.tryParse(await _w!.currentUrl() ?? '');
      if (adres == null || !adres.host.endsWith('uyap.gov.tr')) {
        return const UyapYanit(401, '', '');
      }
      final r = await _w!.callAsyncJavaScript(
        uyapIstekBetigi,
        arguments: {
          'yol': yol,
          'govde': govde == null ? null : jsonEncode(govde),
        },
        timeout: const Duration(seconds: 90),
      );
      final j = jsonDecode('$r') as Map;
      final b = '${j['b64'] ?? ''}';
      return UyapYanit(
        (j['durum'] as num).toInt(),
        '${j['tur']}',
        '${j['metin']}',
        veri: b.isEmpty ? null : base64Decode(b),
      );
    } catch (e) {
      return UyapYanit(0, '', '$e');
    }
  }

  Future<void> _acikDosyaEvraklari() async {
    Map j = const {};
    try {
      j = jsonDecode(
        '${await _w!.callAsyncJavaScript(uyapAcikDosyaBetigi)}',
      ) as Map;
    } catch (_) {}
    final id = '${j['dosyaId'] ?? ''}';
    if (id.isEmpty) {
      throw const UyapHata(
        'Açık dosya bulunamadı. UYAP\'ta Dosya Sorgulama\'dan dosyayı '
        'görüntüleyip bu düğmeye yeniden basın.',
      );
    }
    if (!mounted) return;
    final k = UyapKayit.oku(j, yargi: int.tryParse('${j['birimTuru3']}'));
    Dosya? d;
    if (k != null) {
      d = dosyaEslestir(k.esasNo, k.mahkeme, context.depo.dosyalar);
    }
    d ??= await _dosyaSor(k);
    if (d == null) throw UyapIptal();
    await _evraklariCek(_servis, d, id);
  }

  /// Açık UYAP dosyasının uygulamadaki karşılığını sorar.
  Future<Dosya?> _dosyaSor(UyapKayit? k) async {
    if (!mounted) return null;
    final depo = context.depo;
    String? secili;
    final secim = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Evraklar hangi dosyaya eklensin?'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (k != null) Text('UYAP\'ta açık: ${k.mahkeme} ${k.esasNo}'),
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
          if (k != null)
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
    if (secim == 'yeni' && k != null) {
      final d = uyapDosyasiKaydet(depo, k).dosya;
      depo.degisti();
      return d;
    }
    return secim == 'sec' ? depo.dosya(secili) : null;
  }

  /// Dosyanın bütün evraklarını indirir; daha önce inenleri atlar.
  Future<void> _evraklariCek(
    UyapServisi s,
    Dosya d,
    String uyapId, {
    String on = '',
  }) async {
    final t = _evrak!;
    var yeni = 0, vardi = 0;
    _durum('$on${d.baslik}: evrak listesi okunuyor…');
    final l = await s.evraklar(uyapId);
    for (var i = 0; i < l.length; i++) {
      if (_iptal || !mounted) throw UyapIptal();
      final e = l[i];
      if (t.varMi(d.id, e.kaynakNo)) {
        vardi++;
        continue;
      }
      _durum('$on${d.baslik}: evrak ${i + 1} / ${l.length}');
      try {
        final y = await s.indir(e.evrakId, uyapId);
        final n = await t.kaydet(
          d.id,
          y.veri!,
          ad: e.ad,
          kaynakNo: e.kaynakNo,
          tarih: e.tarih,
          icerikTuru: y.icerikTuru,
        );
        if (n == null) {
          _eksik.add('${d.baslik}: ${e.ad} (dosya türü tanınmadı)');
        } else {
          yeni += n;
        }
      } on UyapHata catch (h) {
        _eksik.add('${d.baslik}: ${e.ad}');
        if (h.durdur) rethrow;
      }
    }
    _yakalanan += yeni;
    if (on.isEmpty) {
      _rapor.add(
        '${d.baslik}: UYAP\'ta ${l.length} evrak var; $yeni belge eklendi, '
        '$vardi evrak zaten kayıtlıydı.',
      );
    }
  }

  /// Avukatın UYAP'taki bütün dosyaları; istenirse evraklarıyla.
  Future<void> _dosyalariCek({
    required bool evrak,
    bool yalnizMevcut = false,
  }) async {
    final depo = context.depo;
    final s = _servis;
    final esler = <(UyapKayit, Dosya)>[];
    var acik = 0, kapali = 0, eklenen = 0;
    final ilkBelge = _yakalanan;
    Object? hata;
    try {
      await s.dosyalar(
        ilerleme: _durum,
        eksik: _eksik,
        geldi: (yeni) {
          for (final k in yeni) {
            k.acik ? acik++ : kapali++;
            if (yalnizMevcut) {
              final d = dosyaEslestir(k.esasNo, k.mahkeme, depo.dosyalar);
              if (d != null && !d.arsiv) esler.add((k, d));
            } else {
              final r = uyapDosyasiKaydet(depo, k);
              if (r.yeni) eklenen++;
              esler.add((k, r.dosya));
            }
          }
          if (!yalnizMevcut) depo.degisti();
        },
      );
      _durum('Duruşmalar okunuyor…');
      var durusma = 0;
      for (final u in await s.durusmalar(eksik: _eksik)) {
        final d = dosyaEslestir(u.no, u.mahkeme, depo.dosyalar, turler: false);
        if (d == null) continue;
        if (depo.dosyaDurusmalari(d.id).any((x) => x.tarih == u.tarih)) {
          continue;
        }
        depo.durusmalar.add(
          Durusma(id: yeniId(), dosyaId: d.id, tarih: u.tarih),
        );
        durusma++;
      }
      if (durusma > 0) depo.degisti();
      _rapor.add('$durusma yeni duruşma eklendi.');
      if (evrak) {
        for (var i = 0; i < esler.length; i++) {
          final (k, d) = esler[i];
          try {
            await _evraklariCek(
              s,
              d,
              k.dosyaId,
              on: 'Dosya ${i + 1} / ${esler.length} · ',
            );
          } on UyapHata catch (h) {
            if (h.durdur) rethrow;
            _eksik.add('${d.baslik}: evrak listesi');
          }
        }
      }
    } catch (e) {
      hata = e;
    }
    _rapor.insert(
      0,
      acik + kapali == 0
          ? 'UYAP dosya listesi boş geldi.'
          : [
              'UYAP\'ta $acik açık, $kapali kapalı dosya bulundu.',
              if (yalnizMevcut)
                '${esler.length} tanesi uygulamadaki dosyalarla eşleşti.'
              else
                '$eklenen yeni dosya eklendi, ${esler.length - eklenen} dosya '
                    'zaten kayıtlıydı.',
              if (evrak) '${_yakalanan - ilkBelge} yeni belge eklendi.',
              'Savcılık (soruşturma) dosyaları bu listeye dahil değildir.',
            ].join('\n'),
    );
    if (hata != null) throw hata;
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

  Future<List<({String metin, bool okunmamis, String etiketli})>> _satirlar({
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
          (
            metin: '${e['metin']}',
            okunmamis: e['okunmamis'] == true,
            etiketli: '${e['etiketli'] ?? e['metin']}',
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  void _durum(String? m) {
    if (mounted) setState(() => _ilerleme = m);
  }

  /// Tebligatın belgelerini servisten indirir. Belge geldiyse (daha önce
  /// kayıtlı olsa bile) true.
  Future<bool> _servistenIndir(String id) async {
    try {
      final r = await _w!.callAsyncJavaScript(
        _uetsIndirBetigi,
        arguments: {'id': id},
        timeout: const Duration(seconds: 90),
      );
      final l = jsonDecode('$r') as List;
      for (final b in l) {
        await _belge(base64Decode('${b['b64']}'), _adAyikla('${b['ad']}'));
      }
      return l.isNotEmpty;
    } catch (_) {
      return false;
    }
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
        t.liste = uetsCozumle(
          satirlar.isEmpty
              ? '${veri['metin'] ?? ''}'
              : satirlar.map((s) => s.etiketli).join('\n'),
          context.depo.dosyalar,
        );
        bool okunmamisMi(({String metin, bool okunmamis, String etiketli}) s) {
          final o = satirinMesaji(s.metin, _mesajlar.values)?.okundu;
          return o == null ? s.okunmamis : !o;
        }

        final hedef = satirlar
            .where(
              (s) =>
                  !gorulen.contains(s.metin) &&
                  (!yalnizOkunmamis || okunmamisMi(s)),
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
            ..aktif = uetsCozumle(
              s.etiketli,
              context.depo.dosyalar,
            ).firstOrNull;
          final mesaj = satirinMesaji(s.metin, _mesajlar.values);
          t.servisTarihi = mesaj?.ulasma;
          // Önce UETS'nin kendi servisinden indir; olmazsa sayfada aç
          if (mesaj != null && await _servistenIndir(mesaj.id)) continue;
          if (!mounted) return;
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
        if (_iptal) break;
        // Sonraki sayfa (açılmamışlar da sonraki sayfalarda olabilir)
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
      t.yeniGrup();
      if (!mounted) return;
      final eklenen = _yakalanan - baslangic;
      final mesaj = acilan == 0
          ? (yalnizOkunmamis
                ? 'Açılmamış tebligat bulunamadı. "Tümünü çek"i deneyin; '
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
        // Sütun başlıklarıyla okunan satırlar varsa tarih kesinleşir
        final satirlar = await _satirlar();
        if (!mounted) return;
        if (satirlar.isNotEmpty) {
          metin = [
            for (final s in satirlar)
              if (satirinMesaji(s.metin, _mesajlar.values)?.ulasma
                  case final u?)
                'Ulaşma tarihi: ${gunFmt(u)} · ${s.etiketli}'
              else
                s.etiketli,
          ].join('\n');
          liste = uetsCozumle(metin, context.depo.dosyalar);
        }
        _toplayici?.yeniGrup();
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
      // Düğmeler sayfanın altındaki içeriği örtmesin diye çubukta
      bottomNavigationBar: UetsDugmeleri(
        uets: widget.p.belgeYakala,
        etiket: widget.p.okuEtiketi,
        acilmamislar: _calisiyor
            ? null
            : () => _topluCek(yalnizOkunmamis: true),
        tumu: _calisiyor ? null : () => _topluCek(yalnizOkunmamis: false),
        diger: _calisiyor ? null : _cekSecimi,
      ),
    );
  }
}

/// Tarayıcının altındaki çekme düğmeleri.
class UetsDugmeleri extends StatelessWidget {
  final bool uets;
  final String etiket;
  final VoidCallback? acilmamislar, tumu, diger;
  const UetsDugmeleri({
    super.key,
    required this.uets,
    required this.etiket,
    this.acilmamislar,
    this.tumu,
    this.diger,
  });
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        alignment: WrapAlignment.center,
        children: uets
            ? [
                FilledButton.icon(
                  onPressed: acilmamislar,
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  label: const Text('Açılmamışları çek'),
                ),
                OutlinedButton.icon(
                  onPressed: tumu,
                  icon: const Icon(Icons.all_inbox_outlined),
                  label: const Text('Tümünü çek'),
                ),
                TextButton(onPressed: diger, child: const Text('Diğer')),
              ]
            : [
                FilledButton.icon(
                  onPressed: diger,
                  icon: const Icon(Icons.download_done),
                  label: Text(etiket),
                ),
              ],
      ),
    ),
  );
}

/// "Hangi tebligatlar çekilsin?" seçenekleri.
class UetsSecenekleri extends StatelessWidget {
  const UetsSecenekleri({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text(
              'Hangi tebligatlar çekilsin?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Çekilen tebligat UETS\'de açılmış (okunmuş) görünür. Tebliğ '
              'tarihi bundan etkilenmez: ulaştığı günü izleyen 5. günün '
              'sonudur (Tebligat Kanunu m.7/a).',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.mark_email_unread_outlined),
            title: const Text('Açılmamışları çek'),
            subtitle: const Text('Yalnız henüz açmadığınız tebligatlar'),
            onTap: () => Navigator.pop(context, 'okunmamis'),
          ),
          ListTile(
            leading: const Icon(Icons.all_inbox_outlined),
            title: const Text('Tümünü çek'),
            subtitle: const Text(
              'Daha önce çekilenler tekrar eklenmez, tarihleri yeniden '
              'kontrol edilir',
            ),
            onTap: () => Navigator.pop(context, 'tum'),
          ),
          ListTile(
            leading: const Icon(Icons.list_alt),
            title: const Text('Yalnız listeyi oku'),
            subtitle: const Text('Tebligatları açmadan tarihleri al'),
            onTap: () => Navigator.pop(context, 'liste'),
          ),
        ],
      ),
    ),
  );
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
            if (t.belirsiz) 'Satırda birden çok tarih var, kontrol edin',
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
