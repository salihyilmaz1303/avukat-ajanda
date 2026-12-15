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

/// Giriş gerektiren devlet portalı (UETS, UYAP) tanımı.
class Portal {
  final String ad;
  final String Function() adres;
  final String okuEtiketi;
  final String masaustuAciklama;
  final Future<void> Function(BuildContext, String) isle;
  const Portal({
    required this.ad,
    required this.adres,
    required this.okuEtiketi,
    required this.masaustuAciklama,
    required this.isle,
  });
}

String _uetsAdres() => Tercihler.ornek.uetsAdresi;

final uetsPortal = Portal(
  ad: 'UETS',
  adres: _uetsAdres,
  okuEtiketi: 'Tebligatları oku',
  masaustuAciklama:
      'Bilgisayarda UETS tarayıcınızda açılır. Giriş yapıp tebligat '
      'listesini açın, sayfada Ctrl+A ve Ctrl+C ile her şeyi kopyalayın, '
      'sonra buraya dönüp "Sayfa metnini yapıştır"a basın.',
  isle: uetsMetniniIsle,
);

/// Portala giriş ve sayfadaki bilgileri okuma ekranı.
/// Android'de uygulama içinde açılır; bilgisayarda tarayıcıda açılıp
/// sayfanın metni yapıştırılır.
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
  String? _hata;

  @override
  void initState() {
    super.initState();
    if (_gomuluTarayici) {
      _w = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) => setState(() {
              _yukleniyor = true;
              _hata = null;
            }),
            onPageFinished: (_) => setState(() => _yukleniyor = false),
            onWebResourceError: (e) {
              if (e.isForMainFrame ?? true) {
                setState(() {
                  _yukleniyor = false;
                  _hata = e.description;
                });
              }
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.p.adres()));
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
    if (mounted) await widget.p.isle(context, metin);
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    if (w == null) return _UetsMasaustu(widget.p);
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
          IconButton(
            tooltip: 'Tarayıcıda aç',
            icon: const Icon(Icons.open_in_browser),
            onPressed: () => launchUrl(
              Uri.parse(widget.p.adres()),
              mode: LaunchMode.externalApplication,
            ),
          ),
          IconButton(
            tooltip: 'Metin yapıştır',
            icon: const Icon(Icons.content_paste),
            onPressed: () => portalYapistir(context, widget.p),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: w),
          if (_yukleniyor)
            Center(child: TeraziBekleme('${widget.p.ad} açılıyor…')),
          if (_hata != null)
            _HataKutusu(_hata!, adres: widget.p.adres(), yenile: w.reload),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sayfayiOku,
        icon: const Icon(Icons.download_done),
        label: Text(widget.p.okuEtiketi),
      ),
    );
  }
}

class _UetsMasaustu extends StatelessWidget {
  final Portal p;
  const _UetsMasaustu(this.p);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(p.ad)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(p.masaustuAciklama, style: const TextStyle(height: 1.4)),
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
              'Henüz e-posta veya SMS\'ten yakalanan tebligat yok.',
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
        content: Text(
          'Sayfa metni kopyalandı; bana yapıştırıp gönderebilirsiniz.',
        ),
      ),
    );
  }
}
