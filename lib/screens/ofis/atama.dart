import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../ofis/ofis.dart';
import '../../ofis/veri.dart';
import '../../ortak.dart';
import '../../store.dart';
import '../../tarih.dart';
import '../formlar.dart';
import '../para.dart';
import 'ofis_ekrani.dart';

/// Tebligata bağlı işte son gün tebligattan gelir: süre düzeltilirse iş de
/// düzelmiş olur.
DateTime? gorevSonGunu(Depo depo, Gorev g) {
  final i = depo.isler.where((i) => i.id == g.isId).firstOrNull;
  if (i == null) return g.sonGun;
  return i.tarihBilinmiyor ? null : i.sonGun;
}

List<Uye> _secenekler([String? haric]) => [
  for (final u in Ofis.ornek.veri.uyeler)
    if (u.aktif && u.id != haric) u,
];

Future<void> _calisanYok(BuildContext context) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    content: const Text(
      'Önce Yönetici Paneli → Ekip bölümünden çalışan ekleyin.',
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('Tamam'),
      ),
    ],
  ),
);

Future<String?> kisiSec(
  BuildContext context, {
  required String baslik,
  String? haric,
  String vazgec = 'Vazgeç',
}) async {
  final l = _secenekler(haric);
  if (l.isEmpty) return null;
  return showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(baslik),
      children: [
        for (final u in l)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, u.id),
            child: Text(u.ad),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c),
          child: Text(vazgec, style: const TextStyle(color: Colors.grey)),
        ),
      ],
    ),
  );
}

/// Dosyayı kimlerin göreceği.
Future<void> dosyaAta(BuildContext context, String dosyaId) async {
  final l = _secenekler();
  if (l.isEmpty) return _calisanYok(context);
  final once = {for (final u in Ofis.ornek.veri.dosyayaBakanlar(dosyaId)) u.id};
  final secili = {...once};
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, yenile) => AlertDialog(
        title: const Text('Bu dosyayı kimler görsün?'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final u in l)
                CheckboxListTile(
                  title: Text(u.ad),
                  value: secili.contains(u.id),
                  onChanged: (v) =>
                      yenile(() => v! ? secili.add(u.id) : secili.remove(u.id)),
                ),
              const Text(
                'Dosyanın duruşma, süre, belge, not, masraf ve kişileri de '
                'açılır. Ücret anlaşması ve müvekkilden alınanlar yalnız '
                'yöneticide görünür.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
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
    ),
  );
  if (ok != true) return;
  await Ofis.ornek.islem((k) {
    for (final u in secili.difference(once)) {
      k.ata(dosyaId, u);
    }
    for (final u in once.difference(secili)) {
      k.atamaKaldir(dosyaId, u);
    }
  });
}

/// Tebligatı bir kişiye atar; istenirse yapılacak işi de verir.
Future<void> tebligatAta(BuildContext context, Is i) =>
    gorevVer(context, dosyaId: i.dosyaId, tebligat: i);

/// Yeni iş verme ya da var olan işi düzenleme.
Future<void> gorevVer(
  BuildContext context, {
  Gorev? gorev,
  String? kisi,
  String? dosyaId,
  Is? tebligat,
}) async {
  if (_secenekler().isEmpty) return _calisanYok(context);
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _GorevFormu(
        gorev: gorev,
        kisi: kisi,
        dosyaId: dosyaId,
        tebligat: tebligat,
      ),
    ),
  );
}

const _hazirIsler = [
  'Dava dilekçesi yaz',
  'Cevap dilekçesi yaz',
  'İstinaf dilekçesi yaz',
  'Bilirkişi raporuna itiraz et',
  'Delil listesi hazırla',
  'Duruşmaya gir',
];

class _GorevFormu extends StatefulWidget {
  final Gorev? gorev;
  final String? kisi, dosyaId;
  final Is? tebligat;
  const _GorevFormu({this.gorev, this.kisi, this.dosyaId, this.tebligat});
  @override
  State<_GorevFormu> createState() => _GorevFormuState();
}

class _GorevFormuState extends State<_GorevFormu> {
  final _key = GlobalKey<FormState>();
  late final baslik = TextEditingController(text: widget.gorev?.baslik);
  late final aciklama = TextEditingController(text: widget.gorev?.aciklama);
  late String? kisi = widget.gorev?.atanan ?? widget.kisi;
  late String? dosyaId = widget.gorev?.dosyaId ?? widget.dosyaId;
  late DateTime? sonGun = widget.gorev?.sonGun;

  Future<void> _kaydet() async {
    if (!_key.currentState!.validate()) return;
    final t = widget.tebligat;
    final b = baslik.text.trim();
    final e = widget.gorev;
    await Ofis.ornek.islem((k) {
      if (t != null) k.tebligatKarari(t.id, kisi);
      if (b.isEmpty) return;
      k.gorevKaydet(
        Gorev(
          id: e?.id ?? yeniId(),
          baslik: b,
          aciklama: aciklama.text.trim(),
          atanan: kisi!,
          dosyaId: dosyaId,
          isId: t?.id ?? (dosyaId == e?.dosyaId ? e?.isId : null),
          sonGun: t == null
              ? sonGun
              : t.tarihBilinmiyor
              ? null
              : t.sonGun,
          durum: e?.durum ?? GorevDurumu.yeni,
          yanit: e?.yanit ?? '',
          olusturma: e?.olusturma,
        ),
      );
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tebligat;
    final bakanlar = {
      for (final u in Ofis.ornek.veri.dosyayaBakanlar(dosyaId)) u.id,
    };
    return FormSayfasi(
      formKey: _key,
      baslik: t != null
          ? 'Tebligatı ata'
          : widget.gorev == null
          ? 'İş ver'
          : 'İşi düzenle',
      kaydet: _kaydet,
      alanlar: [
        if (t != null)
          Text(
            '${t.baslik}\n${context.depo.dosyaBasligi(t.dosyaId)}\n'
            '${t.tarihBilinmiyor ? 'Tebliğ tarihi okunamadı, son gün belli değil' : 'Son gün: ${gunFmt(t.sonGun)} (${kalanGunMetni(t.sonGun)})'}',
          ),
        DropdownButtonFormField<String>(
          initialValue: kisi,
          isExpanded: true,
          decoration: kutu('Kime? *'),
          validator: (v) => v == null ? 'Kişi seçin' : null,
          items: [
            for (final u in _secenekler())
              DropdownMenuItem(
                value: u.id,
                child: Text(
                  bakanlar.contains(u.id) ? '${u.ad} (dosyaya bakıyor)' : u.ad,
                ),
              ),
          ],
          onChanged: (v) => setState(() => kisi = v),
        ),
        TextFormField(
          controller: baslik,
          decoration: kutu(
            t == null ? 'Yapılacak iş *' : 'Yapılacak iş',
            ipucu: t == null ? null : 'Boş bırakırsanız yalnız tebligat atanır',
          ),
          validator: t == null ? zorunlu : null,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final h in _hazirIsler)
              ActionChip(label: Text(h), onPressed: () => baslik.text = h),
          ],
        ),
        TextFormField(
          controller: aciklama,
          maxLines: 4,
          decoration: kutu('Açıklama'),
        ),
        if (t == null) ...[
          DosyaSecici(
            secili: dosyaId,
            bosOlabilir: true,
            degisti: (v) => setState(() => dosyaId = v),
          ),
          TarihAlani(
            etiket: 'Son gün',
            deger: sonGun,
            temizlenebilir: true,
            degisti: (v) => setState(() => sonGun = v),
          ),
        ],
        if (dosyaId != null && kisi != null && !bakanlar.contains(kisi))
          Text(
            'Bu dosya ${Ofis.ornek.veri.kisiAdi(kisi)} kişisine de açılacak. '
            '${bakanlar.isEmpty ? '' : 'Şu an bakanların erişimi sürer.'}',
            style: const TextStyle(color: isRengi),
          ),
      ],
    );
  }
}

class GorevDetay extends StatefulWidget {
  final String id;
  const GorevDetay(this.id, {super.key});
  @override
  State<GorevDetay> createState() => _GorevDetayState();
}

class _GorevDetayState extends State<GorevDetay> {
  final yanit = TextEditingController();

  Future<void> _durum(GorevDurumu d) async {
    final y = yanit.text.trim();
    await Ofis.ornek.gorevDurumu(widget.id, d, yanit: y.isEmpty ? null : y);
    yanit.clear();
  }

  @override
  Widget build(BuildContext context) {
    final o = Ofis.ornek;
    final depo = context.depo;
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) {
        final g = o.veri.gorevler.where((g) => g.id == widget.id).firstOrNull;
        if (g == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('İş bulunamadı')),
          );
        }
        final son = gorevSonGunu(depo, g);
        final d = depo.dosya(g.dosyaId);
        return Scaffold(
          appBar: AppBar(
            title: const Text('İş'),
            actions: [
              if (o.yonetici) ...[
                IconButton(
                  tooltip: 'Düzenle',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => gorevVer(context, gorev: g),
                ),
                IconButton(
                  tooltip: 'Sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await onayla(context, 'Bu iş silinsin mi?')) return;
                    await o.islem((k) {
                      k.ofis.gorevler.removeWhere((x) => x.id == g.id);
                      k.hareket(yoneticiKimligi, '"${g.baslik}" işi silindi');
                    });
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ],
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(g.baslik, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: Text(
                      g.durum.ad,
                      style: TextStyle(color: gorevRengi(g.durum)),
                    ),
                  ),
                  if (o.yonetici) Chip(label: Text(o.veri.kisiAdi(g.atanan))),
                  if (son != null)
                    Text(
                      'Son gün ${gunFmt(son)} (${kalanGunMetni(son)})',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                ],
              ),
              if (g.aciklama.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(g.aciklama),
              ],
              if (g.yanit.isNotEmpty)
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: ListTile(
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: Text(g.yanit),
                    subtitle: const Text('Son not'),
                  ),
                ),
              if (d != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(d.baslik),
                    subtitle: Text(depo.muvekkilAdlari(d)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => dosyayiAc(context, d.id),
                  ),
                ),
                for (final b in depo.belgeler.where((b) => b.isId == g.isId))
                  if (g.isId != null) BelgeSatiri(b),
                if (!g.bitti)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Dosyaya belge ekle'),
                      onPressed: () => belgeYukle(context, d.id),
                    ),
                  ),
              ],
              if (!g.bitti || o.yonetici) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: yanit,
                  minLines: 2,
                  maxLines: 5,
                  decoration: kutu(
                    o.yonetici ? 'Çalışana not' : 'Yöneticiye not',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (o.yonetici && !g.bitti) ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.check),
                        label: const Text('Onayla ve tamamla'),
                        onPressed: () => _durum(GorevDurumu.tamamlandi),
                      ),
                      OutlinedButton(
                        onPressed: () => _durum(GorevDurumu.iade),
                        child: const Text('Düzeltme iste'),
                      ),
                    ],
                    if (o.yonetici && g.bitti)
                      OutlinedButton(
                        onPressed: () => _durum(GorevDurumu.yeni),
                        child: const Text('Yeniden aç'),
                      ),
                    if (!o.yonetici) ...[
                      if (g.durum == GorevDurumu.yeni ||
                          g.durum == GorevDurumu.iade)
                        OutlinedButton(
                          onPressed: () => _durum(GorevDurumu.yapiliyor),
                          child: const Text('Başladım'),
                        ),
                      if (g.durum != GorevDurumu.kontrolde)
                        FilledButton.icon(
                          icon: const Icon(Icons.send),
                          label: const Text('Kontrole gönder'),
                          onPressed: () => _durum(GorevDurumu.kontrolde),
                        ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
