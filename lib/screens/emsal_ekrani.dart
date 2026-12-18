import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_all/webview_all.dart';

import '../belge_deposu.dart';
import '../emsal.dart';
import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../zabit.dart' show trKucuk;
import 'formlar.dart';
import 'uets_ekrani.dart' show gomuluTarayiciVar;

/// Emsal karar arama (yapay zekâsız, kelimeyle).
class EmsalEkrani extends StatefulWidget {
  final String? dosyaId;
  const EmsalEkrani({super.key, this.dosyaId});
  @override
  State<EmsalEkrani> createState() => _EmsalEkraniState();
}

class _EmsalEkraniState extends State<EmsalEkrani> {
  late final EmsalIstemci _ist;
  WebViewController? _w;
  Completer<void>? _yuklendi;
  bool _siteGoster = false;

  /// Sitenin kendi yaptığı arama/karar isteklerinden öğrenilen kalıplar.
  Map<String, dynamic>? _aramaKalibi;
  Map<String, dynamic>? _belgeKalibi;
  final _yakalanan = StreamController<Map<String, dynamic>>.broadcast();
  String? _ayrinti;

  static const _kancaBetigi = r'''
(function () {
  if (window.__ajandaEmsal) return;
  window.__ajandaEmsal = true;
  function ilgili(u) { return /aramalist|arama|dokuman|karar/i.test(String(u || '')); }
  function bildir(o) {
    try {
      if (o.metin && o.metin.length > 3000000) o.metin = o.metin.substring(0, 3000000);
      if (window.AjandaEmsal) AjandaEmsal.postMessage(JSON.stringify(o));
    } catch (e) {}
  }
  var eskiFetch = window.fetch;
  if (eskiFetch) {
    window.fetch = function (girdi, ayar) {
      var u = typeof girdi === 'string' ? girdi : (girdi && girdi.url) || '';
      var m = (ayar && ayar.method) || (girdi && girdi.method) || 'GET';
      var b = ayar && typeof ayar.body === 'string' ? ayar.body : null;
      return eskiFetch.apply(this, arguments).then(function (y) {
        try {
          if (ilgili(u)) {
            y.clone().text().then(function (t) {
              bildir({url: new URL(u, location.href).href, method: m, body: b, durum: y.status, metin: t});
            });
          }
        } catch (e) {}
        return y;
      });
    };
  }
  var eskiAc = XMLHttpRequest.prototype.open;
  var eskiGonder = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (m, u) {
    this.__a = {method: m, url: u};
    return eskiAc.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function (govde) {
    var x = this;
    try {
      if (x.__a && ilgili(x.__a.url)) {
        x.addEventListener('load', function () {
          try {
            var t = (x.responseType === '' || x.responseType === 'text') ? x.responseText : (typeof x.response === 'string' ? x.response : JSON.stringify(x.response));
            bildir({url: new URL(x.__a.url, location.href).href, method: x.__a.method, body: typeof govde === 'string' ? govde : null, durum: x.status, metin: t});
          } catch (e) {}
        });
      }
    } catch (e) {}
    return eskiGonder.apply(this, arguments);
  };
})();
''';

  /// Sitenin arama kutusuna yazar ve arar.
  static const _arayuzBetigi = r'''
function gorunur(e) { return e.offsetParent !== null && !e.disabled && !e.readOnly; }
var girdiler = Array.from(document.querySelectorAll('input[type=text], input[type=search], input:not([type]), textarea')).filter(gorunur);
var g = girdiler.find(function (e) { return /aran|kelime|search|sorgu/i.test((e.id || '') + ' ' + (e.name || '') + ' ' + (e.placeholder || '') + ' ' + (e.getAttribute('aria-label') || '')); }) || girdiler[0];
if (!g) return 'girdi yok';
g.focus();
var setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(g), 'value').set;
setter.call(g, q);
g.dispatchEvent(new Event('input', {bubbles: true}));
g.dispatchEvent(new Event('change', {bubbles: true}));
var dug = Array.from(document.querySelectorAll('button, input[type=submit], input[type=button], a, [role=button]')).find(function (b) {
  if (b.offsetParent === null) return false;
  var t = ((b.innerText || b.value || '') + '').trim().toLowerCase().replace(/İ/g, 'i');
  var ik = (b.id || '') + ' ' + (b.getAttribute('aria-label') || '') + ' ' + (b.title || '');
  return t === 'ara' || t === 'arama yap' || t === 'aramayı başlat' || t === 'search' || (t === '' && /ara|search/i.test(ik));
});
if (dug) { dug.click(); return 'dugme'; }
['keydown', 'keypress', 'keyup'].forEach(function (k) {
  g.dispatchEvent(new KeyboardEvent(k, {key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true}));
});
if (g.form) { if (g.form.requestSubmit) g.form.requestSubmit(); else g.form.submit(); return 'form'; }
return 'enter';
''';

  /// Sayfa içinden istek; (durum, metin).
  static const _istekBetigi = r'''
var ayar = {credentials: 'include', method: yontem, headers: {'Accept': 'application/json, text/plain, */*', 'X-Requested-With': 'XMLHttpRequest'}};
if (govde !== null) {
  ayar.headers['Content-Type'] = 'application/json; charset=UTF-8';
  ayar.body = govde;
}
var y = await fetch(adres, ayar);
return JSON.stringify({durum: y.status, metin: await y.text(), url: y.url});
''';

  @override
  void initState() {
    super.initState();
    if (gomuluTarayiciVar) {
      try {
        final w = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setNavigationDelegate(
            NavigationDelegate(
              onPageFinished: (_) {
                _w?.runJavaScript(_kancaBetigi).catchError((_) {});
                final c = _yuklendi;
                if (c != null && !c.isCompleted) c.complete();
              },
            ),
          );
        _w = w;
        w
            .addJavaScriptChannel(
              'AjandaEmsal',
              onMessageReceived: (m) {
                try {
                  final j = Map<String, dynamic>.from(
                    jsonDecode(m.message) as Map,
                  );
                  _ogren(j);
                  _yakalanan.add(j);
                  _sitedenSonuc(j);
                } catch (_) {}
              },
            )
            .catchError((_) {});
        w
            .addUserScript(const WebViewUserScript(source: _kancaBetigi))
            .catchError((_) => '');
      } catch (_) {
        _w = null;
      }
    }
    _ist = EmsalIstemci(sayfa: _w == null ? null : _sayfaIstegi);
  }

  /// Kullanıcı sitede kendisi aradıysa sonuçları listeye al.
  void _sitedenSonuc(Map<String, dynamic> j) {
    if (!mounted || _yukleniyor || !_siteGoster) return;
    if (!_listeMi('${j['metin']}')) return;
    try {
      final r = EmsalIstemci.listeCoz(
        _kaynak,
        Map<String, dynamic>.from(jsonDecode('${j['metin']}') as Map),
      );
      setState(() {
        _sonuc
          ..clear()
          ..addAll(r.kararlar);
        _toplam = r.kararlar.length;
        _hata = null;
        _sayfa = 2;
        if (_sorgu.isEmpty) _sorgu = _q.text.trim();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sitedeki arama sonuçları alındı (${r.kararlar.length}). '
            'Sonraki aramaları uygulama kendisi yapabilir.',
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _yakalanan.close();
    super.dispose();
  }

  static bool _listeMi(String metin) {
    try {
      final j = jsonDecode(metin);
      final d = j is Map ? j['data'] : null;
      return (d is Map && d['data'] is List) || d is List;
    } catch (_) {
      return false;
    }
  }

  void _ogren(Map<String, dynamic> j) {
    final url = '${j['url']}';
    if ((j['durum'] as num?)?.toInt() != 200) return;
    final metin = '${j['metin']}';
    if (_listeMi(metin)) {
      _aramaKalibi = {'url': url, 'method': j['method'], 'body': j['body']};
    } else if (RegExp('dokuman', caseSensitive: false).hasMatch(url)) {
      _belgeKalibi = {'url': url, 'method': j['method'], 'body': j['body']};
    }
  }

  Future<(int, String)> _getir(
    String adres,
    String yontem,
    String? govde,
  ) async {
    final r = await _w!.callAsyncJavaScript(
      _istekBetigi,
      arguments: {'adres': adres, 'yontem': yontem, 'govde': govde},
      timeout: const Duration(seconds: 40),
    );
    final j = jsonDecode('$r') as Map;
    final kod = (j['durum'] as num).toInt();
    final metin = '${j['metin']}';
    _ayrinti =
        '$yontem $adres → $kod\n'
        '${govde == null ? '' : 'Gövde: $govde\n'}'
        'Cevap: ${metin.length > 600 ? metin.substring(0, 600) : metin}';
    return (kod, metin);
  }

  /// JSON gövdedeki arama alanlarını yeni değerlerle değiştirir.
  static Object? _degistir(Object? o, Map<String, Object> yeni) {
    if (o is Map) {
      return {
        for (final e in o.entries)
          e.key: yeni.containsKey(e.key)
              ? yeni[e.key]
              : _degistir(e.value, yeni),
      };
    }
    if (o is List) return [for (final x in o) _degistir(x, yeni)];
    return o;
  }

  Future<void> _siteyiAc(EmsalKaynak k) async {
    final w = _w!;
    final simdi = await w.currentUrl() ?? '';
    if (simdi.startsWith(k.adres)) return;
    _aramaKalibi = null;
    _belgeKalibi = null;
    _yuklendi = Completer<void>();
    await w.loadRequest(Uri.parse('${k.adres}/'));
    await _yuklendi!.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () {},
    );
    await Future<void>.delayed(const Duration(milliseconds: 1500));
  }

  /// Sitenin kendi sayfasından (oturum çerezleriyle) istek.
  Future<(int, String)> _sayfaIstegi(
    EmsalKaynak k,
    String yol,
    String? govde,
  ) async {
    await _siteyiAc(k);
    try {
      await _w!.runJavaScript(_kancaBetigi);
    } catch (_) {}
    if (yol == '/aramalist' && govde != null) {
      final istenen = jsonDecode(govde) as Map;
      final d = Map<String, dynamic>.from(istenen['data'] as Map);
      final q =
          '${d['arananKelime'] ?? d['aranan'] ?? (d['andKelimeler'] as List?)?.join(' ') ?? ''}';
      var kalip = _aramaKalibi;
      if (kalip == null) {
        // Arama kutusuna yazıp sitenin kendi aramasını tetikle ve yakala
        final bekle = _yakalanan.stream
            .where((j) => _listeMi('${j['metin']}'))
            .first
            .timeout(const Duration(seconds: 25));
        try {
          await _w!.callAsyncJavaScript(_arayuzBetigi, arguments: {'q': q});
        } catch (_) {}
        try {
          final j = await bekle;
          if ((d['pageNumber'] as num? ?? 1) <= 1) {
            _ayrinti = 'Site araması yakalandı: ${j['method']} ${j['url']}';
            return ((j['durum'] as num).toInt(), '${j['metin']}');
          }
        } catch (_) {}
        kalip = _aramaKalibi;
      }
      if (kalip != null) {
        String? yeniGovde;
        final b = kalip['body'];
        if (b is String && b.isNotEmpty) {
          try {
            yeniGovde = jsonEncode(
              _degistir(jsonDecode(b), {
                'aranan': q,
                'arananKelime': q,
                'pageSize': d['pageSize'] ?? 10,
                'pageNumber': d['pageNumber'] ?? 1,
                if (d['andKelimeler'] != null)
                  'andKelimeler': d['andKelimeler'] as Object,
              }),
            );
          } catch (_) {
            yeniGovde = govde;
          }
        }
        return _getir(
          '${kalip['url']}',
          '${kalip['method'] ?? 'POST'}'.toUpperCase(),
          yeniGovde,
        );
      }
      // Son çare: bilinen adresler (sayfaya göre ve köke göre)
      (int, String)? son;
      for (final a in ['aramalist', '/aramalist']) {
        son = await _getir(a, 'POST', govde);
        if (son.$1 == 200 && _listeMi(son.$2)) return son;
      }
      return son!;
    }
    // Karar metni
    final id = RegExp(r'id=(\d+)').firstMatch(yol)?.group(1) ?? '';
    final kalip = _belgeKalibi;
    if (kalip != null) {
      final url = '${kalip['url']}'.replaceAll(RegExp(r'id=\d+'), 'id=$id');
      var b = kalip['body'] as String?;
      if (b != null) b = b.replaceAll(RegExp(r'\d{5,}'), id);
      final r = await _getir(
        url,
        '${kalip['method'] ?? 'GET'}'.toUpperCase(),
        b,
      );
      if (r.$1 == 200) return r;
    }
    (int, String)? son;
    for (final a in [yol.substring(1), yol]) {
      son = await _getir(a, 'GET', null);
      if (son.$1 == 200 && son.$2.trim().length > 40) return son;
    }
    return son!;
  }

  final _q = TextEditingController();
  EmsalKaynak _kaynak = emsalKaynaklari.first;
  bool _hepsi = true;
  bool _yukleniyor = false;
  String? _hata;
  final _sonuc = <EmsalKarar>[];
  int? _toplam;
  int _sayfa = 1;
  String _sorgu = '';

  Future<void> _ara({bool devam = false}) async {
    final q = _q.text.trim();
    if (q.length < 3 || _yukleniyor) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _yukleniyor = true;
      _hata = null;
      if (!devam) {
        _sonuc.clear();
        _toplam = null;
        _sayfa = 1;
        _sorgu = q;
      }
    });
    try {
      final r = await _ist.ara(
        _kaynak,
        emsalSorgusu(_sorgu, hepsi: _hepsi),
        sayfa: _sayfa,
      );
      setState(() {
        _sonuc.addAll(r.kararlar);
        _toplam = r.toplam;
        _sayfa++;
      });
    } on DogrulamaGerekli catch (e) {
      setState(() {
        _hata = '$e';
        _siteGoster = _w != null;
      });
    } catch (e) {
      setState(() => _hata = '$e');
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dahaVar = _toplam != null && _sonuc.length < _toplam!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emsal karar ara'),
        actions: [
          if (_w != null)
            TextButton.icon(
              onPressed: () => setState(() => _siteGoster = !_siteGoster),
              icon: Icon(_siteGoster ? Icons.visibility_off : Icons.public),
              label: Text(_siteGoster ? 'Siteyi gizle' : 'Siteyi göster'),
            ),
        ],
      ),
      body: _w == null
          ? _liste(dahaVar)
          : Column(
              children: [
                if (_siteGoster) ...[
                  Container(
                    width: double.infinity,
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Sitede doğrulama ("robot değilim" vb.) çıkarsa '
                            'tamamlayın, sonra "Doğrulamayı geçtim, ara"ya basın.',
                          ),
                        ),
                        FilledButton(
                          onPressed: () {
                            setState(() => _siteGoster = false);
                            _ara();
                          },
                          child: const Text('Doğrulamayı geçtim, ara'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(flex: 3, child: WebViewWidget(controller: _w!)),
                ] else
                  SizedBox(height: 1, child: WebViewWidget(controller: _w!)),
                Expanded(flex: 2, child: _liste(dahaVar)),
              ],
            ),
    );
  }

  Widget _liste(bool dahaVar) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _ara(),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: 'Anahtar kelimeler',
                hintText: 'Örn. kira tespit "hakkaniyet indirimi"',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _ara,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final k in emsalKaynaklari)
                  ChoiceChip(
                    label: Text(k.ad),
                    selected: _kaynak == k,
                    onSelected: (_) => setState(() => _kaynak = k),
                  ),
                FilterChip(
                  label: const Text('Kelimelerin hepsi geçsin'),
                  selected: _hepsi,
                  onSelected: (v) => setState(() => _hepsi = v),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'İpucu: tam ifade için tırnak kullanın ("kesin süre"), '
                'bir kelimeyi dışlamak için başına - koyun (-ceza). Kararlar '
                'cihaza kaydedilmez; yalnız "Dosyaya kaydet" dediğiniz karar '
                'saklanır.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
            if (_toplam != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '$_toplam karar bulundu',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            if (_hata != null)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_hata!),
                      if (_ayrinti != null)
                        TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: _ayrinti!),
                            );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Hata ayrıntısı kopyalandı; bana '
                                    'yapıştırıp gönderebilirsiniz.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.bug_report_outlined),
                          label: const Text('Hata ayrıntısını kopyala'),
                        ),
                    ],
                  ),
                ),
              ),
            for (final k in _sonuc)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.gavel),
                  title: Text(
                    '${k.kaynak.onEk}${k.daire}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'E. ${k.esasNo}  K. ${k.kararNo}  ·  ${k.kararTarihi}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EmsalKararEkrani(
                        k,
                        istemci: _ist,
                        kelimeler: emsalKelimeleri(_sorgu),
                        dosyaId: widget.dosyaId,
                      ),
                    ),
                  ),
                ),
              ),
            if (_yukleniyor)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (dahaVar)
              Center(
                child: TextButton(
                  onPressed: () => _ara(devam: true),
                  child: const Text('Daha fazla göster'),
                ),
              ),
            if (!_yukleniyor && _toplam == 0)
              const BosMesaj('Bu kelimelerle karar bulunamadı.'),
          ],
        ),
      ),
    );
  }
}

class EmsalKararEkrani extends StatefulWidget {
  final EmsalKarar karar;
  final EmsalIstemci istemci;
  final List<String> kelimeler;
  final String? dosyaId;
  const EmsalKararEkrani(
    this.karar, {
    super.key,
    required this.istemci,
    required this.kelimeler,
    this.dosyaId,
  });
  @override
  State<EmsalKararEkrani> createState() => _EmsalKararEkraniState();
}

class _EmsalKararEkraniState extends State<EmsalKararEkrani> {
  String? _metin;
  String? _hata;

  @override
  void initState() {
    super.initState();
    widget.istemci
        .metin(widget.karar)
        .then((m) {
          if (mounted) setState(() => _metin = m);
        })
        .catchError((Object e) {
          if (mounted) setState(() => _hata = '$e');
        });
  }

  Future<void> _kaydet() async {
    final m = _metin;
    if (m == null) return;
    final depo = context.depo;
    String? secili = widget.dosyaId;
    final tamam = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hangi dosyaya kaydedilsin?'),
        content: SizedBox(
          width: 480,
          child: DosyaSecici(secili: secili, degisti: (v) => secili = v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (tamam != true || secili == null || !mounted) return;
    final k = widget.karar;
    final id = yeniId();
    final dosyaAdi = '$id.txt';
    final veri = utf8.encode('${k.baslik}\n\n$m');
    await BelgeDeposu.yaz(dosyaAdi, veri);
    depo.belgeKaydet(
      Belge(
        id: id,
        dosyaId: secili!,
        ad: '${k.kaynak.onEk}${k.daire} ${k.esasNo} E. ${k.kararNo} K.',
        tur: 'Emsal karar',
        tarih: DateTime.now(),
        dosyaAdi: dosyaAdi,
        boyut: veri.length,
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Karar ${depo.dosyaBasligi(secili)} dosyasının Belgeler '
            'sekmesine kaydedildi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _metin;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.karar.daire, overflow: TextOverflow.ellipsis),
        actions: [
          if (m != null) ...[
            IconButton(
              tooltip: 'Metni kopyala',
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: '${widget.karar.baslik}\n\n$m'),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Karar metni kopyalandı.')),
                  );
                }
              },
            ),
            TextButton.icon(
              onPressed: _kaydet,
              icon: const Icon(Icons.save_alt),
              label: const Text('Dosyaya kaydet'),
            ),
          ],
        ],
      ),
      body: _hata != null
          ? BosMesaj(_hata!)
          : m == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      widget.karar.baslik,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    SelectableText.rich(
                      TextSpan(
                        style: const TextStyle(height: 1.5, fontSize: 15),
                        children: vurgula(
                          m,
                          widget.kelimeler,
                          Colors.amber.shade200,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Metinde aranan kelimeleri (Türkçe büyük/küçük harf duyarsız) vurgular.
List<TextSpan> vurgula(String metin, List<String> kelimeler, Color renk) {
  final k = kelimeler.map(trKucuk).where((e) => e.length > 1).toList();
  if (k.isEmpty) return [TextSpan(text: metin)];
  final kucuk = trKucuk(metin);
  if (kucuk.length != metin.length) return [TextSpan(text: metin)];
  final l = <TextSpan>[];
  var i = 0;
  while (i < metin.length) {
    var enYakin = -1;
    var uzunluk = 0;
    for (final w in k) {
      final j = kucuk.indexOf(w, i);
      if (j >= 0 && (enYakin < 0 || j < enYakin)) {
        enYakin = j;
        uzunluk = w.length;
      }
    }
    if (enYakin < 0) {
      l.add(TextSpan(text: metin.substring(i)));
      break;
    }
    if (enYakin > i) l.add(TextSpan(text: metin.substring(i, enYakin)));
    l.add(
      TextSpan(
        text: metin.substring(enYakin, enYakin + uzunluk),
        style: TextStyle(backgroundColor: renk, fontWeight: FontWeight.w600),
      ),
    );
    i = enYakin + uzunluk;
  }
  return l;
}
