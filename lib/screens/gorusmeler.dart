import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import 'formlar.dart';

/// Müvekkil görüşme kayıtları listesi.
class GorusmelerEkrani extends StatelessWidget {
  final String? kisiId;
  final String? dosyaId;
  const GorusmelerEkrani({super.key, this.kisiId, this.dosyaId});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final l =
        depo.gorusmeler
            .where(
              (g) =>
                  (kisiId == null || g.kisiId == kisiId) &&
                  (dosyaId == null || g.dosyaId == dosyaId),
            )
            .toList()
          ..sort((a, b) => b.tarih.compareTo(a.tarih));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Müvekkil görüşmeleri'),
        actions: [
          IconButton(
            tooltip: 'Soru şablonları',
            icon: const Icon(Icons.edit_note),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SablonlarEkrani())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => yeniGorusme(context, kisiId: kisiId, dosyaId: dosyaId),
        icon: const Icon(Icons.record_voice_over_outlined),
        label: const Text('Yeni görüşme'),
      ),
      body: l.isEmpty
          ? const BosMesaj(
              'Henüz görüşme kaydı yok.\n\n"Yeni görüşme"ye basın; hazır '
              'sorular gelir, siz yalnızca cevapları yazarsınız. Soruları '
              'sağ üstteki "Soru şablonları"ndan değiştirebilirsiniz.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [for (final g in l) GorusmeSatiri(g)],
            ),
    );
  }
}

class GorusmeSatiri extends StatelessWidget {
  final Gorusme g;
  const GorusmeSatiri(this.g, {super.key});
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final cevapli = g.sorular.where((s) => s.cevap.trim().isNotEmpty).length;
    return ListTile(
      leading: const CircleAvatar(
        child: Icon(Icons.record_voice_over_outlined),
      ),
      title: Text(gorusmeBasligi(depo, g)),
      subtitle: Text(
        [
          gunSaatFmt(g.tarih),
          '$cevapli/${g.sorular.length} soru cevaplandı',
          if (g.dosyaId != null) depo.dosyaBasligi(g.dosyaId),
        ].join(' · '),
      ),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => GorusmeDetay(g.id))),
    );
  }
}

String gorusmeBasligi(Depo depo, Gorusme g) {
  final kisi = depo.kisi(g.kisiId)?.ad;
  if (g.baslik.trim().isNotEmpty) {
    return kisi == null ? g.baslik : '$kisi · ${g.baslik}';
  }
  return kisi ?? 'Görüşme';
}

/// Şablon seçtirip yeni görüşme formunu açar.
Future<void> yeniGorusme(
  BuildContext context, {
  String? kisiId,
  String? dosyaId,
}) async {
  final depo = context.depo;
  final sablonlar = depo.sablonlar;
  GorusmeSablonu? s = sablonlar.first;
  if (sablonlar.length > 1) {
    s = await showDialog<GorusmeSablonu>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Hangi soru şablonu?'),
        children: [
          for (final x in sablonlar)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, x),
              child: Text('${x.ad} (${x.sorular.length} soru)'),
            ),
        ],
      ),
    );
    if (s == null) return;
  }
  if (!context.mounted) return;
  final g = Gorusme(
    id: yeniId(),
    tarih: DateTime.now(),
    kisiId: kisiId,
    dosyaId: dosyaId,
    baslik: s.ad == 'İlk görüşme' ? '' : s.ad,
    sorular: [for (final q in s.sorular) SoruCevap(soru: q)],
  );
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => GorusmeFormu(g, yeni: true)));
}

/// Görüşme sırasında cevapları hızlıca yazma formu.
class GorusmeFormu extends StatefulWidget {
  final Gorusme gorusme;
  final bool yeni;
  const GorusmeFormu(this.gorusme, {super.key, this.yeni = false});
  @override
  State<GorusmeFormu> createState() => _GorusmeFormuState();
}

class _GorusmeFormuState extends State<GorusmeFormu> {
  final _key = GlobalKey<FormState>();
  late final Gorusme g;
  late final TextEditingController baslik, not;
  late final List<TextEditingController> cevaplar;
  late final List<TextEditingController> sorular;

  @override
  void initState() {
    super.initState();
    g = Gorusme.fromJson(widget.gorusme.toJson());
    baslik = TextEditingController(text: g.baslik);
    not = TextEditingController(text: g.not);
    sorular = [for (final s in g.sorular) TextEditingController(text: s.soru)];
    cevaplar = [
      for (final s in g.sorular) TextEditingController(text: s.cevap),
    ];
  }

  void _kaydet() {
    final depo = context.depo;
    final hedef = widget.yeni
        ? g
        : depo.gorusmeler.where((x) => x.id == g.id).firstOrNull ?? g;
    hedef
      ..tarih = g.tarih
      ..kisiId = g.kisiId
      ..dosyaId = g.dosyaId
      ..baslik = baslik.text.trim()
      ..not = not.text.trim()
      ..sorular = [
        for (var i = 0; i < sorular.length; i++)
          if (sorular[i].text.trim().isNotEmpty ||
              cevaplar[i].text.trim().isNotEmpty)
            SoruCevap(
              soru: sorular[i].text.trim(),
              cevap: cevaplar[i].text.trim(),
            ),
      ];
    depo.gorusmeKaydet(hedef);
    Navigator.pop(context, hedef);
  }

  void _soruEkle() => setState(() {
    sorular.add(TextEditingController());
    cevaplar.add(TextEditingController());
  });

  @override
  Widget build(BuildContext context) {
    return FormSayfasi(
      formKey: _key,
      baslik: widget.yeni ? 'Yeni görüşme' : 'Görüşmeyi düzenle',
      kaydet: _kaydet,
      alanlar: [
        KisiSecici(
          etiket: 'Müvekkil',
          secili: [?g.kisiId],
          tekli: true,
          varsayilanRol: 'Müvekkil',
          degisti: (l) => setState(() => g.kisiId = l.firstOrNull),
        ),
        Row(
          children: [
            Expanded(
              child: TarihAlani(
                etiket: 'Tarih',
                deger: g.tarih,
                saatli: true,
                degisti: (v) => setState(() => g.tarih = v ?? g.tarih),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: baslik,
                decoration: kutu('Konu', ipucu: 'Örn. kira uyuşmazlığı'),
              ),
            ),
          ],
        ),
        DosyaSecici(
          secili: g.dosyaId,
          bosOlabilir: true,
          degisti: (v) => setState(() => g.dosyaId = v),
        ),
        const BolumBasligi('Sorular ve cevaplar'),
        for (var i = 0; i < sorular.length; i++)
          _SoruKutusu(
            key: ObjectKey(sorular[i]),
            sira: i + 1,
            soru: sorular[i],
            cevap: cevaplar[i],
            sil: () => setState(() {
              sorular.removeAt(i);
              cevaplar.removeAt(i);
            }),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _soruEkle,
            icon: const Icon(Icons.add),
            label: const Text('Soru ekle'),
          ),
        ),
        TextFormField(
          controller: not,
          minLines: 2,
          maxLines: 6,
          decoration: kutu('Genel not / yapılacaklar'),
        ),
      ],
    );
  }
}

class _SoruKutusu extends StatelessWidget {
  final int sira;
  final TextEditingController soru, cevap;
  final VoidCallback sil;
  const _SoruKutusu({
    super.key,
    required this.sira,
    required this.soru,
    required this.cevap,
    required this.sil,
  });
  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: renk.primaryContainer,
                  child: Text('$sira', style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: soru,
                    maxLines: null,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Soru',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bu soruyu kaldır',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: sil,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextField(
                controller: cevap,
                minLines: 1,
                maxLines: 8,
                textInputAction: TextInputAction.newline,
                decoration: kutu('Cevap'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Görüşmenin okunaklı soru-cevap görünümü.
class GorusmeDetay extends StatelessWidget {
  final String id;
  const GorusmeDetay(this.id, {super.key});

  static String metin(Depo depo, Gorusme g) {
    final b = StringBuffer()
      ..writeln('MÜVEKKİL GÖRÜŞME KAYDI')
      ..writeln('Müvekkil: ${depo.kisi(g.kisiId)?.ad ?? '-'}')
      ..writeln('Tarih: ${gunSaatFmt(g.tarih)}');
    if (g.baslik.isNotEmpty) b.writeln('Konu: ${g.baslik}');
    if (g.dosyaId != null) b.writeln('Dosya: ${depo.dosyaBasligi(g.dosyaId)}');
    b.writeln();
    for (var i = 0; i < g.sorular.length; i++) {
      final s = g.sorular[i];
      b
        ..writeln('${i + 1}. ${s.soru}')
        ..writeln(
          '   ${s.cevap.isEmpty ? '-' : s.cevap.replaceAll('\n', '\n   ')}',
        )
        ..writeln();
    }
    if (g.not.isNotEmpty) b.writeln('Not: ${g.not}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final g = depo.gorusmeler.where((x) => x.id == id).firstOrNull;
    if (g == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const BosMesaj('Görüşme bulunamadı.'),
      );
    }
    final renk = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(gorusmeBasligi(depo, g)),
        actions: [
          IconButton(
            tooltip: 'Metni kopyala',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: metin(depo, g)));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    persist: false,
                    content: Text('Görüşme metni kopyalandı.'),
                  ),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Düzenle',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => GorusmeFormu(g))),
          ),
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await onayla(context, 'Bu görüşme kaydı silinsin mi?') &&
                  context.mounted) {
                depo.gorusmeSil(g.id);
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Bilgi('Müvekkil', depo.kisi(g.kisiId)?.ad ?? '—'),
                      _Bilgi('Tarih', gunSaatFmt(g.tarih)),
                      if (g.baslik.isNotEmpty) _Bilgi('Konu', g.baslik),
                      if (g.dosyaId != null)
                        _Bilgi('Dosya', depo.dosyaBasligi(g.dosyaId)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < g.sorular.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: renk.primaryContainer,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              g.sorular[i].soru,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: renk.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: SelectableText(
                                g.sorular[i].cevap.isEmpty
                                    ? 'Cevap yazılmadı'
                                    : g.sorular[i].cevap,
                                style: TextStyle(
                                  height: 1.4,
                                  color: g.sorular[i].cevap.isEmpty
                                      ? Colors.black45
                                      : null,
                                  fontStyle: g.sorular[i].cevap.isEmpty
                                      ? FontStyle.italic
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (g.not.isNotEmpty) ...[
                const BolumBasligi('Not'),
                SelectableText(g.not, style: const TextStyle(height: 1.4)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Bilgi extends StatelessWidget {
  final String e, d;
  const _Bilgi(this.e, this.d);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(e, style: const TextStyle(color: Colors.grey)),
        ),
        Expanded(child: Text(d)),
      ],
    ),
  );
}

/// Soru şablonları (avukat düzenler).
class SablonlarEkrani extends StatelessWidget {
  const SablonlarEkrani({super.key});
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final l = depo.sablonlar;
    return Scaffold(
      appBar: AppBar(title: const Text('Görüşme soru şablonları')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SablonFormu(
              GorusmeSablonu(id: yeniId(), ad: '', sorular: []),
              yeni: true,
            ),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Yeni şablon'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Yeni görüşmede seçtiğiniz şablonun soruları gelir. Örneğin '
              '"Boşanma", "İşçi alacağı" gibi ayrı şablonlar açabilirsiniz.',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          for (final s in l)
            ListTile(
              leading: const Icon(Icons.list_alt),
              title: Text(s.ad.isEmpty ? 'Adsız şablon' : s.ad),
              subtitle: Text('${s.sorular.length} soru'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => SablonFormu(s))),
            ),
        ],
      ),
    );
  }
}

class SablonFormu extends StatefulWidget {
  final GorusmeSablonu sablon;
  final bool yeni;
  const SablonFormu(this.sablon, {super.key, this.yeni = false});
  @override
  State<SablonFormu> createState() => _SablonFormuState();
}

class _SablonFormuState extends State<SablonFormu> {
  late final TextEditingController ad;
  late List<TextEditingController> sorular;
  final _kaydirma = ScrollController();
  FocusNode? _yeniOdak;

  @override
  void initState() {
    super.initState();
    ad = TextEditingController(text: widget.sablon.ad);
    sorular = [
      for (final q in widget.sablon.sorular) TextEditingController(text: q),
    ];
    if (sorular.isEmpty) sorular.add(TextEditingController());
  }

  void _kaydet() {
    final depo = context.depo;
    widget.sablon
      ..ad = ad.text.trim().isEmpty ? 'Şablon' : ad.text.trim()
      ..sorular = [
        for (final c in sorular)
          if (c.text.trim().isNotEmpty) c.text.trim(),
      ];
    depo.sablonKaydet(widget.sablon);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.yeni ? 'Yeni şablon' : 'Şablonu düzenle'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'varsayilan') {
                setState(() {
                  sorular = [
                    for (final q in varsayilanGorusmeSorulari)
                      TextEditingController(text: q),
                  ];
                });
              } else if (v == 'sil') {
                if (await onayla(context, 'Bu şablon silinsin mi?') &&
                    context.mounted) {
                  depo.sablonSil(widget.sablon.id);
                  Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'varsayilan',
                child: Text('Hazır sorularla doldur'),
              ),
              if (!widget.yeni && depo.gorusmeSablonlari.length > 1)
                const PopupMenuItem(value: 'sil', child: Text('Şablonu sil')),
            ],
          ),
          TextButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: ad,
              decoration: kutu('Şablon adı', ipucu: 'Örn. Boşanma görüşmesi'),
            ),
          ),
          Expanded(
            child: ReorderableListView(
              scrollController: _kaydirma,
              padding: const EdgeInsets.only(bottom: 88),
              onReorderItem: (a, b) =>
                  setState(() => sorular.insert(b, sorular.removeAt(a))),
              children: [
                for (var i = 0; i < sorular.length; i++)
                  ListTile(
                    key: ObjectKey(sorular[i]),
                    leading: Text('${i + 1}.'),
                    title: TextField(
                      controller: sorular[i],
                      focusNode: i == sorular.length - 1 ? _yeniOdak : null,
                      maxLines: null,
                      decoration: const InputDecoration(
                        hintText: 'Soru',
                        border: InputBorder.none,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Sil',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => sorular.removeAt(i)),
                        ),
                        const SizedBox(width: 24),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          setState(() {
            sorular.add(TextEditingController());
            _yeniOdak = FocusNode();
          });
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!_kaydirma.hasClients) return;
            await _kaydirma.animateTo(
              _kaydirma.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
            _yeniOdak?.requestFocus();
          });
        },
        icon: const Icon(Icons.add),
        label: const Text('Soru ekle'),
      ),
    );
  }
}
