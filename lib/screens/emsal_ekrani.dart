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

  @override
  void initState() {
    super.initState();
    if (gomuluTarayiciVar) {
      try {
        _w = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setNavigationDelegate(
            NavigationDelegate(
              onPageFinished: (_) {
                final c = _yuklendi;
                if (c != null && !c.isCompleted) c.complete();
              },
            ),
          );
      } catch (_) {
        _w = null;
      }
    }
    _ist = EmsalIstemci(sayfa: _w == null ? null : _sayfaIstegi);
  }

  /// Sitenin kendi sayfasından (oturum çerezleri ve doğrulamayla) istek.
  Future<(int, String)> _sayfaIstegi(
    EmsalKaynak k,
    String yol,
    String? govde,
  ) async {
    final w = _w!;
    final simdi = await w.currentUrl() ?? '';
    if (!simdi.startsWith(k.adres)) {
      _yuklendi = Completer<void>();
      await w.loadRequest(Uri.parse('${k.adres}/'));
      await _yuklendi!.future.timeout(
        const Duration(seconds: 25),
        onTimeout: () {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
    final r = await w.callAsyncJavaScript(
      '''
var ayar = {credentials: 'include', headers: {'Accept': 'application/json, text/plain, */*', 'X-Requested-With': 'XMLHttpRequest'}};
if (govde !== null) {
  ayar.method = 'POST';
  ayar.headers['Content-Type'] = 'application/json; charset=UTF-8';
  ayar.body = govde;
}
var y = await fetch(yol, ayar);
return JSON.stringify({durum: y.status, metin: await y.text()});
''',
      arguments: {'yol': yol, 'govde': govde},
      timeout: const Duration(seconds: 40),
    );
    final j = jsonDecode('$r') as Map;
    return ((j['durum'] as num).toInt(), '${j['metin']}');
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
                  child: Text(_hata!),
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
