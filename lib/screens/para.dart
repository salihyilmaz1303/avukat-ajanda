import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../belge_deposu.dart';
import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import 'formlar.dart';
import 'zabit_sonuc.dart';

void _mesaj(BuildContext context, String m) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(persist: false, content: Text(m)));

String boyutMetni(int b) {
  if (b <= 0) return '';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

// ----------------------------------------------------------- Belge işlemleri

/// Dosya seçtirir, uygulama klasörüne kopyalar ve kaydeder.
Future<Belge?> belgeYukle(
  BuildContext context,
  String dosyaId, {
  String? tur,
  bool zabitIsle = true,
}) async {
  if (!BelgeDeposu.destekleniyor) {
    _mesaj(context, 'Belge yükleme bu sürümde desteklenmiyor.');
    return null;
  }
  final depo = context.depo;
  final PlatformFile? f;
  try {
    f = await FilePicker.pickFile(
      dialogTitle: 'Belge seçin',
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'jpg',
        'jpeg',
        'png',
        'doc',
        'docx',
        'udf',
      ],
    );
  } catch (e) {
    if (context.mounted) _mesaj(context, 'Dosya seçilemedi: $e');
    return null;
  }
  if (f == null || !context.mounted) return null;
  final secilenAd = f.name;
  final noktaYeri = secilenAd.lastIndexOf('.');
  final uzanti = noktaYeri >= 0
      ? secilenAd.substring(noktaYeri).toLowerCase()
      : '';
  final yalinAd = noktaYeri >= 0
      ? secilenAd.substring(0, noktaYeri)
      : secilenAd;

  // Tür ve ad sor
  var secilenTur = tur ?? belgeTuruTahmin(yalinAd);
  final adCtrl = TextEditingController(text: yalinAd);
  final tamam = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Belgeyi kaydet'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: adCtrl, decoration: kutu('Belge adı')),
              bosluk,
              if (tur == null)
                SecimAlani(
                  etiket: 'Belge türü',
                  deger: secilenTur,
                  secenekler: belgeTurleri,
                  degisti: (v) => set(() => secilenTur = v),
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
  if (tamam != true || !context.mounted) return null;
  try {
    final veri = await f.readAsBytes();
    final id = yeniId();
    final dosyaAdi = '$id$uzanti';
    await BelgeDeposu.yaz(dosyaAdi, veri);
    final b = Belge(
      id: id,
      dosyaId: dosyaId,
      ad: adCtrl.text.trim().isEmpty ? yalinAd : adCtrl.text.trim(),
      tur: secilenTur,
      tarih: DateTime.now(),
      dosyaAdi: dosyaAdi,
      boyut: veri.length,
    );
    depo.belgeKaydet(b);
    if (zabitIsle && zabitMi(b) && context.mounted) {
      await zapttanIsCikar(context, b, veri: veri);
    }
    return b;
  } catch (e) {
    if (context.mounted) _mesaj(context, 'Belge kaydedilemedi: $e');
    return null;
  }
}

String belgeTuruTahmin(String ad) {
  final a = ad.toLowerCase();
  if (a.contains('dava') && a.contains('dilek')) return 'Dava dilekçesi';
  if (a.contains('cevab')) return 'Cevaba cevap / ikinci cevap';
  if (a.contains('cevap')) return 'Cevap dilekçesi';
  if (a.contains('tensip')) return 'Tensip zaptı';
  if (a.contains('ara karar')) return 'Ara karar';
  if (a.contains('zabıt') || a.contains('zapt') || a.contains('zabit')) {
    return 'Duruşma zaptı';
  }
  if (a.contains('bilirki')) return 'Bilirkişi raporu';
  if (a.contains('gerekçeli') || a.contains('gerekceli')) {
    return 'Gerekçeli karar';
  }
  if (a.contains('bam') || a.contains('istinaf')) return 'İstinaf (BAM) kararı';
  if (a.contains('yargıtay') || a.contains('yargitay')) {
    return 'Yargıtay kararı';
  }
  if (a.contains('tebli')) return 'Tebligat';
  if (a.contains('makbuz') || a.contains('dekont')) return 'Makbuz';
  return 'Diğer';
}

Future<void> belgeAc(BuildContext context, Belge b) async {
  final hata = await BelgeDeposu.ac(b.dosyaAdi);
  if (hata != null && context.mounted) _mesaj(context, hata);
}

Future<void> belgeIndir(BuildContext context, Belge b) async {
  final veri = await BelgeDeposu.oku(b.dosyaAdi);
  if (!context.mounted) return;
  if (veri == null) {
    _mesaj(context, 'Dosya bu cihazda bulunamadı.');
    return;
  }
  final nokta = b.dosyaAdi.lastIndexOf('.');
  final uzanti = nokta >= 0 ? b.dosyaAdi.substring(nokta) : '';
  final temizAd = b.ad.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  try {
    final r = await FilePicker.saveFile(
      dialogTitle: 'Belgeyi kaydet',
      fileName: '$temizAd$uzanti',
      bytes: veri,
      mimeType: uzanti == '.pdf'
          ? 'application/pdf'
          : 'application/octet-stream',
    );
    if (r != null && context.mounted) _mesaj(context, 'Belge kaydedildi.');
  } catch (e) {
    if (context.mounted) _mesaj(context, 'Kaydedilemedi: $e');
  }
}

IconData _belgeIkonu(Belge b) {
  final a = b.dosyaAdi.toLowerCase();
  if (a.endsWith('.pdf')) return Icons.picture_as_pdf;
  if (a.endsWith('.jpg') || a.endsWith('.jpeg') || a.endsWith('.png')) {
    return Icons.image_outlined;
  }
  return Icons.description_outlined;
}

class BelgeSatiri extends StatelessWidget {
  final Belge b;
  const BelgeSatiri(this.b, {super.key});
  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(_belgeIkonu(b), color: const Color(0xFFC62828)),
      title: Text(b.ad, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          b.tur,
          gunFmt(b.tarih),
          boyutMetni(b.boyut),
        ].where((e) => e.isNotEmpty).join(' · '),
      ),
      onTap: () => belgeAc(context, b),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Aç',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => belgeAc(context, b),
          ),
          IconButton(
            tooltip: 'İndir',
            icon: const Icon(Icons.download_outlined),
            onPressed: () => belgeIndir(context, b),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              final depo = context.depo;
              if (v == 'sil') {
                if (await onayla(context, '"${b.ad}" silinsin mi?') &&
                    context.mounted) {
                  depo.belgeSil(b.id);
                }
              } else if (v == 'duzenle') {
                await _belgeDuzenle(context, b);
              } else if (v == 'zabit') {
                await zapttanIsCikar(context, b);
              }
            },
            itemBuilder: (_) => [
              if (zabitMi(b))
                const PopupMenuItem(
                  value: 'zabit',
                  child: Text('Zapttan işleri çıkar'),
                ),
              const PopupMenuItem(
                value: 'duzenle',
                child: Text('Adını / türünü değiştir'),
              ),
              const PopupMenuItem(value: 'sil', child: Text('Sil')),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _belgeDuzenle(BuildContext context, Belge b) async {
  final ad = TextEditingController(text: b.ad);
  var tur = b.tur;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Belgeyi düzenle'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: ad, decoration: kutu('Belge adı')),
              bosluk,
              SecimAlani(
                etiket: 'Belge türü',
                deger: tur,
                secenekler: belgeTurleri,
                degisti: (v) => set(() => tur = v),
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
  if (ok != true || !context.mounted) return;
  b
    ..ad = ad.text.trim().isEmpty ? b.ad : ad.text.trim()
    ..tur = tur;
  context.depo.degisti();
}

class BelgelerSekmesi extends StatefulWidget {
  final Dosya d;
  const BelgelerSekmesi(this.d, {super.key});
  @override
  State<BelgelerSekmesi> createState() => _BelgelerSekmesiState();
}

class _BelgelerSekmesiState extends State<BelgelerSekmesi> {
  String? tur;
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final hepsi = depo.dosyaBelgeleri(widget.d.id);
    final turler = belgeTurleri
        .where((t) => hepsi.any((b) => b.tur == t))
        .toList();
    final liste = tur == null
        ? hepsi
        : hepsi.where((b) => b.tur == tur).toList();
    // Türe göre grupla (belge türü listesindeki sırayla)
    final gruplar = <String, List<Belge>>{};
    for (final t in belgeTurleri) {
      final l = liste.where((b) => b.tur == t).toList();
      if (l.isNotEmpty) gruplar[t] = l;
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => belgeYukle(context, widget.d.id),
                icon: const Icon(Icons.upload_file),
                label: const Text('Belge yükle'),
              ),
              FilledButton.icon(
                onPressed: () =>
                    belgeYukle(context, widget.d.id, tur: 'Duruşma zaptı'),
                icon: const Icon(Icons.playlist_add_check),
                label: const Text('Zabıt yükle → işleri çıkar'),
              ),
              OutlinedButton.icon(
                onPressed: () => zabitMetniIle(context, widget.d.id),
                icon: const Icon(Icons.content_paste),
                label: const Text('Zabıt metni yapıştır'),
              ),
            ],
          ),
        ),
        if (!BelgeDeposu.destekleniyor)
          const BosMesaj(
            'Belgeler yalnızca Windows ve Android uygulamasında saklanır.',
          ),
        if (turler.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final t in [null, ...turler])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(t ?? 'Tümü (${hepsi.length})'),
                      selected: tur == t,
                      onSelected: (_) => setState(() => tur = t),
                    ),
                  ),
              ],
            ),
          ),
        if (hepsi.isEmpty)
          const BosMesaj(
            'Henüz belge yok. Dava dilekçesi, ara karar, zabıt, bilirkişi raporu gibi '
            'belgeleri PDF olarak yükleyebilirsiniz.',
          ),
        for (final e in gruplar.entries) ...[
          BolumBasligi('${e.key} (${e.value.length})'),
          for (final b in e.value) BelgeSatiri(b),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ Masraflar

class MasraflarSekmesi extends StatelessWidget {
  final Dosya d;
  const MasraflarSekmesi(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final h = depo.hesap(d.id);
    final masraflar = depo.dosyaMasraflari(d.id);
    final tahsilatlar = depo.dosyaTahsilatlari(d.id);
    final taksitler = h.taksitDurumlari;

    void masrafAc([Masraf? m]) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MasrafFormu(dosyaId: d.id, masraf: m),
      ),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (depo.tamYetki) HesapOzeti(h),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => masrafAc(),
                icon: const Icon(Icons.add),
                label: const Text('Masraf ekle'),
              ),
              if (depo.tamYetki) ...[
                FilledButton.tonalIcon(
                  onPressed: () => tahsilatDuzenle(context, d.id),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Alınan ödeme ekle'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => UcretFormu(dosya: d)),
                  ),
                  icon: const Icon(Icons.handshake_outlined),
                  label: Text(
                    d.ucret == null
                        ? 'Ücret anlaşması gir'
                        : 'Ücret anlaşmasını düzenle',
                  ),
                ),
              ],
            ],
          ),
        ),
        BolumBasligi('Masraflar (${tl(h.toplamMasraf)})'),
        if (masraflar.isEmpty) const BosMesaj('Henüz masraf yok.'),
        for (final m in masraflar)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: sureRengi.withValues(alpha: 0.1),
              child: Icon(_masrafIkonu(m.tur), color: sureRengi, size: 20),
            ),
            title: Text(m.aciklama.isEmpty ? m.tur : m.aciklama),
            subtitle: Text(
              [
                m.tur,
                gunFmt(m.tarih),
                if (!m.muvekkileYansit) 'Müvekkile yansıtılmıyor',
              ].join(' · '),
            ),
            onTap: () => masrafAc(m),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (depo.belge(m.makbuzId) != null)
                  IconButton(
                    tooltip: 'Makbuzu aç',
                    icon: const Icon(Icons.receipt_long, color: durusmaRengi),
                    onPressed: () => belgeAc(context, depo.belge(m.makbuzId)!),
                  ),
                Text(
                  tl(m.tutar),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        if (depo.tamYetki) ...[
          BolumBasligi(
            'Müvekkilden alınanlar (${tl(h.alinanUcret + h.alinanAvans)})',
          ),
          if (tahsilatlar.isEmpty) const BosMesaj('Henüz ödeme alınmadı.'),
          for (final t in tahsilatlar)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.green.withValues(alpha: 0.12),
                child: const Icon(
                  Icons.south_west,
                  color: Colors.green,
                  size: 20,
                ),
              ),
              title: Text(t.tur),
              subtitle: Text(
                [
                  gunFmt(t.tarih),
                  if (t.aciklama.isNotEmpty) t.aciklama,
                ].join(' · '),
              ),
              trailing: Text(
                tl(t.tutar),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Colors.green,
                ),
              ),
              onTap: () => tahsilatDuzenle(context, d.id, t: t),
            ),
        ],
        if (taksitler.isNotEmpty) ...[
          const BolumBasligi('Ücret ödeme planı'),
          for (final s in taksitler)
            ListTile(
              dense: true,
              leading: Icon(
                _taksitIkonu(s.durum),
                color: _taksitRengi(s.durum),
              ),
              title: Text('${gunFmt(s.taksit.vade)} · ${tl(s.taksit.tutar)}'),
              subtitle: Text(_taksitMetni(s)),
            ),
        ],
      ],
    );
  }
}

IconData _masrafIkonu(String tur) => switch (tur) {
  'Harç' => Icons.account_balance,
  'Gider avansı' => Icons.savings_outlined,
  'Bilirkişi ücreti' => Icons.engineering_outlined,
  'Tebligat / posta' => Icons.local_post_office_outlined,
  'Yol / konaklama' => Icons.directions_car_outlined,
  _ => Icons.receipt_outlined,
};

IconData _taksitIkonu(TaksitDurumu d) => switch (d) {
  TaksitDurumu.odendi => Icons.check_circle,
  TaksitDurumu.gecikti => Icons.error_outline,
  TaksitDurumu.kismen => Icons.timelapse,
  TaksitDurumu.bekliyor => Icons.schedule,
};

Color _taksitRengi(TaksitDurumu d) => switch (d) {
  TaksitDurumu.odendi => Colors.green,
  TaksitDurumu.gecikti => sureRengi,
  TaksitDurumu.kismen => isRengi,
  TaksitDurumu.bekliyor => Colors.grey,
};

String _taksitMetni(TaksitSatiri s) => switch (s.durum) {
  TaksitDurumu.odendi => 'Alındı',
  TaksitDurumu.gecikti =>
    'Gecikti · ${tl(s.kalan)} alınmadı${s.odenen > 0 ? ' (${tl(s.odenen)} alındı)' : ''}',
  TaksitDurumu.kismen => '${tl(s.odenen)} alındı · ${tl(s.kalan)} kaldı',
  TaksitDurumu.bekliyor => '${kalanGunMetni(s.taksit.vade)} · bekleniyor',
};

/// Dosya ya da müvekkil için para özeti kartı.
class HesapOzeti extends StatelessWidget {
  final DosyaHesabi? h;
  final List<DosyaHesabi>? coklu;
  const HesapOzeti(this.h, {super.key}) : coklu = null;
  const HesapOzeti.toplam(this.coklu, {super.key}) : h = null;

  @override
  Widget build(BuildContext context) {
    final l = coklu ?? [h!];
    double top(double Function(DosyaHesabi) f) =>
        l.fold(0.0, (a, x) => a + f(x));
    final ucret = top((x) => x.ucret);
    final alinan = top((x) => x.alinanUcret);
    final kalan = top((x) => x.kalanUcret);
    final masraf = top((x) => x.yansitilanMasraf);
    final avans = top((x) => x.alinanAvans);
    final istenecek = top((x) => x.istenecekMasraf);
    final fazla = top((x) => x.avansFazlasi);
    final toplam = top((x) => x.toplamAlacak);
    final sonraki = coklu == null ? h!.sonrakiTaksit : null;

    Widget satir(String a, String b, {Color? renk, bool kalin = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(a)),
              Text(
                b,
                style: TextStyle(
                  color: renk,
                  fontWeight: kalin ? FontWeight.bold : null,
                ),
              ),
            ],
          ),
        );

    final renkler = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Müvekkilden alınacak toplam',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  tl(toplam),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: toplam > 0 ? sureRengi : Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Text(
              'Vekalet ücreti',
              style: TextStyle(
                color: renkler.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            satir('Anlaşılan', ucret == 0 ? 'Girilmedi' : tl(ucret)),
            satir('Alınan', tl(alinan), renk: Colors.green),
            satir('Kalan', tl(kalan), kalin: true),
            if (sonraki != null)
              satir(
                'Sıradaki ödeme',
                '${gunFmt(sonraki.vade)} · ${tl(h!.sonrakiTaksitKalan)}',
                renk: kalanGun(sonraki.vade) < 0 ? sureRengi : null,
              ),
            const SizedBox(height: 10),
            Text(
              'Masraflar',
              style: TextStyle(
                color: renkler.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            satir('Yapılan masraf', tl(masraf)),
            satir('Alınan masraf avansı', tl(avans), renk: Colors.green),
            if (fazla > 0)
              satir('Avanstan artan', tl(fazla), renk: Colors.green)
            else
              satir('Müvekkilden istenecek masraf', tl(istenecek), kalin: true),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- Masraf formu

class MasrafFormu extends StatefulWidget {
  final String dosyaId;
  final Masraf? masraf;
  const MasrafFormu({super.key, required this.dosyaId, this.masraf});
  @override
  State<MasrafFormu> createState() => _MasrafFormuState();
}

class _MasrafFormuState extends State<MasrafFormu> {
  final _key = GlobalKey<FormState>();
  late final Masraf m;
  late final TextEditingController aciklama, tutar;

  @override
  void initState() {
    super.initState();
    m = widget.masraf != null
        ? Masraf.fromJson(widget.masraf!.toJson())
        : Masraf(
            id: yeniId(),
            dosyaId: widget.dosyaId,
            tutar: 0,
            tarih: gunBasi(DateTime.now()),
          );
    aciklama = TextEditingController(text: m.aciklama);
    tutar = TextEditingController(
      text: widget.masraf == null
          ? ''
          : m.tutar.toStringAsFixed(2).replaceAll('.', ','),
    );
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final hedef = widget.masraf ?? m;
    hedef
      ..tur = m.tur
      ..aciklama = aciklama.text.trim()
      ..tutar = tutarOku(tutar.text)!
      ..tarih = m.tarih
      ..makbuzId = m.makbuzId
      ..muvekkileYansit = m.muvekkileYansit;
    context.depo.masrafKaydet(hedef);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final makbuz = depo.belge(m.makbuzId);
    return FormSayfasi(
      formKey: _key,
      baslik: widget.masraf == null ? 'Yeni masraf' : 'Masrafı düzenle',
      kaydet: _kaydet,
      eylemler: [
        if (widget.masraf != null)
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await onayla(context, 'Bu masraf silinsin mi?') &&
                  context.mounted) {
                context.depo.masrafSil(widget.masraf!.id);
                Navigator.pop(context);
              }
            },
          ),
      ],
      alanlar: [
        SecimAlani(
          etiket: 'Masraf türü',
          deger: m.tur,
          secenekler: masrafTurleri,
          degisti: (v) => setState(() => m.tur = v),
        ),
        TextFormField(
          controller: aciklama,
          decoration: kutu('Ne için?', ipucu: 'Örn. Bilirkişi ücreti avansı'),
        ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: tutar,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: kutu('Tutar (TL) *', ipucu: 'Örn. 1.250,50'),
                validator: (v) =>
                    (tutarOku(v ?? '') ?? 0) <= 0 ? 'Tutar girin' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TarihAlani(
                etiket: 'Tarih',
                deger: m.tarih,
                degisti: (v) => setState(() => m.tarih = v ?? m.tarih),
              ),
            ),
          ],
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Müvekkilden istenecek'),
          subtitle: const Text(
            'İşaretli masraflar müvekkilden istenecek toplama eklenir',
          ),
          value: m.muvekkileYansit,
          onChanged: (v) => setState(() => m.muvekkileYansit = v ?? true),
        ),
        InputDecorator(
          decoration: kutu('Makbuz / dekont'),
          child: makbuz == null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Makbuz ekle (PDF veya fotoğraf)'),
                    onPressed: () async {
                      final b = await belgeYukle(
                        context,
                        widget.dosyaId,
                        tur: 'Makbuz',
                      );
                      if (b != null) setState(() => m.makbuzId = b.id);
                    },
                  ),
                )
              : Row(
                  children: [
                    const Icon(Icons.receipt_long, color: durusmaRengi),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(makbuz.ad, overflow: TextOverflow.ellipsis),
                    ),
                    IconButton(
                      tooltip: 'Aç',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => belgeAc(context, makbuz),
                    ),
                    IconButton(
                      tooltip: 'Makbuzu kaldır',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => m.makbuzId = null),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------- Alınan ödeme

Future<void> tahsilatDuzenle(
  BuildContext context,
  String dosyaId, {
  Tahsilat? t,
}) async {
  var tur = t?.tur ?? 'Vekalet ücreti';
  var tarih = t?.tarih ?? gunBasi(DateTime.now());
  final tutar = TextEditingController(
    text: t == null ? '' : t.tutar.toStringAsFixed(2).replaceAll('.', ','),
  );
  final aciklama = TextEditingController(text: t?.aciklama ?? '');
  final key = GlobalKey<FormState>();
  final sonuc = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(t == null ? 'Müvekkilden alınan ödeme' : 'Ödemeyi düzenle'),
        content: SizedBox(
          width: 460,
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: [
                    for (final x in tahsilatTurleri)
                      ButtonSegment(value: x, label: Text(x)),
                  ],
                  selected: {tur},
                  onSelectionChanged: (s) => set(() => tur = s.first),
                ),
                bosluk,
                TextFormField(
                  controller: tutar,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: kutu('Tutar (TL)'),
                  validator: (v) =>
                      (tutarOku(v ?? '') ?? 0) <= 0 ? 'Tutar girin' : null,
                ),
                bosluk,
                TarihAlani(
                  etiket: 'Tarih',
                  deger: tarih,
                  degisti: (v) => set(() => tarih = v ?? tarih),
                ),
                bosluk,
                TextField(controller: aciklama, decoration: kutu('Not')),
              ],
            ),
          ),
        ),
        actions: [
          if (t != null)
            TextButton(
              onPressed: () => Navigator.pop(c, 'sil'),
              child: const Text('Sil'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(c, 'kaydet');
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || sonuc == null) return;
  final depo = context.depo;
  if (sonuc == 'sil') {
    depo.tahsilatSil(t!.id);
    return;
  }
  final h =
      t ?? Tahsilat(id: yeniId(), dosyaId: dosyaId, tutar: 0, tarih: tarih);
  h
    ..tur = tur
    ..tutar = tutarOku(tutar.text)!
    ..tarih = tarih
    ..aciklama = aciklama.text.trim();
  depo.tahsilatKaydet(h);
}

// ------------------------------------------------------- Ücret anlaşması

class UcretFormu extends StatefulWidget {
  final Dosya dosya;
  const UcretFormu({super.key, required this.dosya});
  @override
  State<UcretFormu> createState() => _UcretFormuState();
}

class _UcretFormuState extends State<UcretFormu> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController ucret;
  late List<Taksit> taksitler;
  final sayi = TextEditingController(text: '3');
  DateTime ilkVade = gunBasi(DateTime.now());
  String aralik = 'Aylık';

  @override
  void initState() {
    super.initState();
    final d = widget.dosya;
    ucret = TextEditingController(
      text: d.ucret == null
          ? ''
          : d.ucret!.toStringAsFixed(2).replaceAll('.', ','),
    );
    taksitler =
        d.taksitler.map((t) => Taksit(tutar: t.tutar, vade: t.vade)).toList()
          ..sort((a, b) => a.vade.compareTo(b.vade));
  }

  double get _toplam => tutarOku(ucret.text) ?? 0;
  double get _planToplam => taksitler.fold(0.0, (a, t) => a + t.tutar);

  void _planOlustur() {
    final n = int.tryParse(sayi.text) ?? 0;
    if (n <= 0 || _toplam <= 0) return;
    final parca = (_toplam / n * 100).floorToDouble() / 100;
    final l = <Taksit>[];
    for (var i = 0; i < n; i++) {
      final vade = switch (aralik) {
        'Haftalık' => DateTime(
          ilkVade.year,
          ilkVade.month,
          ilkVade.day + 7 * i,
        ),
        'Günlük' => DateTime(ilkVade.year, ilkVade.month, ilkVade.day + i),
        _ => DateTime(ilkVade.year, ilkVade.month + i, ilkVade.day),
      };
      final tutar = i == n - 1 ? _toplam - parca * (n - 1) : parca;
      l.add(Taksit(tutar: double.parse(tutar.toStringAsFixed(2)), vade: vade));
    }
    setState(() => taksitler = l);
  }

  Future<void> _taksitDuzenle(int i) async {
    final t = taksitler[i];
    final ctrl = TextEditingController(
      text: t.tutar.toStringAsFixed(2).replaceAll('.', ','),
    );
    var vade = t.vade;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('${i + 1}. ödeme'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: ctrl, decoration: kutu('Tutar (TL)')),
                bosluk,
                TarihAlani(
                  etiket: 'Vade',
                  deger: vade,
                  degisti: (v) => set(() => vade = v ?? vade),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, 'sil'),
              child: const Text('Sil'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, 'ok'),
              child: const Text('Tamam'),
            ),
          ],
        ),
      ),
    );
    if (r == 'sil') setState(() => taksitler.removeAt(i));
    if (r == 'ok') {
      setState(() {
        t
          ..tutar = tutarOku(ctrl.text) ?? t.tutar
          ..vade = vade;
        taksitler.sort((a, b) => a.vade.compareTo(b.vade));
      });
    }
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    widget.dosya
      ..ucret = ucret.text.trim().isEmpty ? null : _toplam
      ..taksitler = taksitler;
    context.depo.degisti();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final fark = _toplam - _planToplam;
    return FormSayfasi(
      formKey: _key,
      baslik: 'Ücret anlaşması',
      kaydet: _kaydet,
      alanlar: [
        Text(context.depo.dosyaBasligi(widget.dosya.id)),
        TextFormField(
          controller: ucret,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: kutu('Müvekkille anlaşılan vekalet ücreti (TL)'),
          onChanged: (_) => setState(() {}),
        ),
        const Text(
          'Ödeme planı',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const Text(
          'Ücret tek seferde alınacaksa tek bir ödeme ekleyin. Taksitliyse aşağıdan '
          'planı otomatik oluşturup tek tek düzeltebilirsiniz.',
          style: TextStyle(color: Colors.grey),
        ),
        Row(
          children: [
            SizedBox(
              width: 90,
              child: TextField(
                controller: sayi,
                keyboardType: TextInputType.number,
                decoration: kutu('Taksit'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SecimAlani(
                etiket: 'Aralık',
                deger: aralik,
                secenekler: const ['Aylık', 'Haftalık', 'Günlük'],
                degisti: (v) => setState(() => aralik = v),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: TarihAlani(
                etiket: 'İlk ödeme tarihi',
                deger: ilkVade,
                degisti: (v) => setState(() => ilkVade = v ?? ilkVade),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: _planOlustur,
              child: const Text('Plan oluştur'),
            ),
          ],
        ),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < taksitler.length; i++)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                  title: Text(tl(taksitler[i].tutar)),
                  subtitle: Text('Vade: ${gunFmt(taksitler[i].vade)}'),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () => _taksitDuzenle(i),
                ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.add),
                title: const Text('Ödeme ekle'),
                onTap: () => setState(() {
                  final son = taksitler.isEmpty ? ilkVade : taksitler.last.vade;
                  taksitler.add(
                    Taksit(
                      tutar: fark > 0
                          ? double.parse(fark.toStringAsFixed(2))
                          : 0,
                      vade: taksitler.isEmpty
                          ? son
                          : DateTime(son.year, son.month + 1, son.day),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        if (taksitler.isNotEmpty && fark.abs() > 0.009)
          Text(
            fark > 0
                ? 'Plan toplamı anlaşılan ücretten ${tl(fark)} eksik.'
                : 'Plan toplamı anlaşılan ücretten ${tl(-fark)} fazla.',
            style: const TextStyle(color: sureRengi),
          ),
      ],
    );
  }
}
