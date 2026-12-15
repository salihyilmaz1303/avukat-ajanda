import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../animasyon.dart';
import '../ortak.dart';
import '../tarih.dart';
import '../tercihler.dart';
import '../uets.dart';
import 'formlar.dart';

bool get _gomuluTarayici =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// UETS'ye giriş ve tebligatları okuma ekranı.
/// Android'de uygulama içinde açılır; bilgisayarda tarayıcıda açılıp
/// liste sayfasının metni yapıştırılır.
class UetsEkrani extends StatefulWidget {
  const UetsEkrani({super.key});
  @override
  State<UetsEkrani> createState() => _UetsEkraniState();
}

class _UetsEkraniState extends State<UetsEkrani> {
  WebViewController? _w;
  bool _yukleniyor = true;

  @override
  void initState() {
    super.initState();
    if (_gomuluTarayici) {
      _w = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) => setState(() => _yukleniyor = true),
            onPageFinished: (_) => setState(() => _yukleniyor = false),
          ),
        )
        ..loadRequest(Uri.parse(Tercihler.ornek.uetsAdresi));
    }
  }

  Future<void> _sayfayiOku() async {
    final w = _w;
    if (w == null) return;
    String metin;
    try {
      final r = await w.runJavaScriptReturningResult(
        'document.body ? document.body.innerText : ""',
      );
      metin = r is String ? r : r.toString();
      // Android sonucu JSON dizesi olarak döndürebilir
      if (metin.startsWith('"') && metin.endsWith('"')) {
        metin = metin
            .substring(1, metin.length - 1)
            .replaceAll(r'\n', '\n')
            .replaceAll(r'\t', '\t')
            .replaceAll(r'\"', '"');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Sayfa okunamadı: $e')));
      }
      return;
    }
    if (mounted) await uetsMetniniIsle(context, metin);
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    if (w == null) return const _UetsMasaustu();
    return Scaffold(
      appBar: AppBar(
        title: const Text('UETS'),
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
          IconButton(
            tooltip: 'Metin yapıştır',
            icon: const Icon(Icons.content_paste),
            onPressed: () => uetsYapistir(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: w),
          if (_yukleniyor) const Center(child: TeraziBekleme('UETS açılıyor…')),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sayfayiOku,
        icon: const Icon(Icons.download_done),
        label: const Text('Tebligatları oku'),
      ),
    );
  }
}

class _UetsMasaustu extends StatelessWidget {
  const _UetsMasaustu();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('UETS\'den tebligat al')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bilgisayarda UETS tarayıcınızda açılır. Giriş yapıp tebligat '
            'listesini açın, sayfada Ctrl+A ve Ctrl+C ile her şeyi kopyalayın, '
            'sonra buraya dönüp "Sayfa metnini yapıştır"a basın.',
            style: TextStyle(height: 1.4),
          ),
          bosluk,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(Tercihler.ornek.uetsAdresi),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_browser),
                label: const Text('UETS\'yi tarayıcıda aç'),
              ),
              OutlinedButton.icon(
                onPressed: () => uetsYapistir(context),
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

Future<void> uetsYapistir(BuildContext context) async {
  final c = TextEditingController();
  final veri = await Clipboard.getData(Clipboard.kTextPlain);
  if (veri?.text != null) c.text = veri!.text!;
  if (!context.mounted) return;
  final metin = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('UETS sayfa metni'),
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
          child: const Text('Tebligatları bul'),
        ),
      ],
    ),
  );
  if (metin == null || metin.trim().isEmpty || !context.mounted) return;
  await uetsMetniniIsle(context, metin);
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
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.hamMetin));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Sayfa metni kopyalandı.')),
                );
              }
            },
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
                  final r = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => IsFormu(
                        tebligat: true,
                        dosyaId: t.dosyaId,
                        uetsTarihi: t.tarih,
                      ),
                    ),
                  );
                  if (r != null && mounted) setState(() => _eklenen.add(i));
                },
                child: const Text('Süre ekle'),
              ),
      ),
    );
  }
}
