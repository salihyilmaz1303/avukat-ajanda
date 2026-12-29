import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../ofis/ofis.dart';
import '../../ofis/veri.dart';
import '../../ortak.dart';
import '../../store.dart';
import '../../tarih.dart';
import '../formlar.dart';
import '../para.dart';
import '../uets_ekrani.dart';
import 'atama.dart';

void _git(BuildContext c, Widget w) =>
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

Color gorevRengi(GorevDurumu d) => switch (d) {
  GorevDurumu.yeni => durusmaRengi,
  GorevDurumu.yapiliyor => const Color(0xFF6A1B9A),
  GorevDurumu.kontrolde => isRengi,
  GorevDurumu.iade => sureRengi,
  GorevDurumu.tamamlandi => const Color(0xFF2E7D32),
};

/// Yöneticide "Yönetici Paneli", çalışanda "İşlerim".
class OfisEkrani extends StatelessWidget {
  final int sekme;
  const OfisEkrani({super.key, this.sekme = 0});

  @override
  Widget build(BuildContext context) {
    context.depo; // kayıtlar değişince yenilen
    return Builder(
      builder: (context) {
        final o = context.ofis;
        final kontrol = o.veri.gorevler
            .where((g) => g.durum == GorevDurumu.kontrolde)
            .length;
        String say(String ad, int n) => n == 0 ? ad : '$ad ($n)';
        final sekmeler = o.yonetici
            ? <(String, Widget)>[
                (say('Tebligatlar', o.bekleyenTebligat), const _Tebligatlar()),
                (say('İşler', kontrol), const _Gorevler()),
                ('Dosyalar', const _Dosyalar()),
                ('Ekip', const _Ekip()),
                (say('Bildirimler', o.okunmamis), const _Bildirimler()),
                ('Hareketler', const _Hareketler()),
              ]
            : [
                (
                  say('İşlerim', o.veri.gorevler.where((g) => !g.bitti).length),
                  const _Gorevler(),
                ),
                (say('Bildirimler', o.okunmamis), const _Bildirimler()),
              ];
        return DefaultTabController(
          length: sekmeler.length,
          initialIndex: sekme.clamp(0, sekmeler.length - 1),
          child: Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.yonetici ? 'Yönetici Paneli' : 'İşlerim'),
                  Text(
                    [
                      if (o.veri.ad.isNotEmpty) o.veri.ad,
                      if (!o.yonetici) o.benimAdim,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: o.sonEsitleme == null
                      ? 'Şimdi eşitle'
                      : 'Şimdi eşitle (son: ${saatFmt(o.sonEsitleme!)})',
                  icon: o.calisiyor
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  onPressed: o.calisiyor ? null : o.esitle,
                ),
              ],
              bottom: TabBar(
                isScrollable: o.yonetici,
                tabAlignment: o.yonetici ? TabAlignment.start : null,
                tabs: [for (final s in sekmeler) Tab(text: s.$1)],
              ),
            ),
            body: Column(
              children: [
                const OfisDurumu(),
                Expanded(
                  child: TabBarView(children: [for (final s in sekmeler) s.$2]),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bağlantı sorunu, bekleyen değişiklik ve reddedilenler için şerit.
class OfisDurumu extends StatelessWidget {
  const OfisDurumu({super.key});

  @override
  Widget build(BuildContext context) {
    final o = context.ofis;
    final n = o.calisan?.bekleyen ?? 0;
    final (String, String?, VoidCallback?)? m = o.erisimKapali
        ? (
            'Yönetici erişiminizi kapattı. Ofis kayıtları bu cihazdan silindi.',
            'Bireysele dön',
            o.ofistenCik,
          )
        : o.baglanmaGerekli
        ? (
            o.hata ?? 'Google bağlantısı kurulamadı; son hâli görüyorsunuz.',
            'Bağlan',
            o.yenidenBaglan,
          )
        : o.hata != null
        ? (o.hata!, 'Tekrar dene', o.esitle)
        : o.redler.isNotEmpty
        ? (
            o.redler.join('\n'),
            'Anladım',
            () {
              o.redler.clear();
              o.esitle();
            },
          )
        : n > 0
        ? (
            '$n değişiklik yöneticinin uygulamasında işlenmeyi bekliyor.',
            null,
            null,
          )
        : null;
    if (m == null) return const SizedBox.shrink();
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(m.$1, maxLines: 5, overflow: TextOverflow.ellipsis),
            ),
            if (m.$2 != null) TextButton(onPressed: m.$3, child: Text(m.$2!)),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------- Tebligatlar

class _Tebligatlar extends StatefulWidget {
  const _Tebligatlar();
  @override
  State<_Tebligatlar> createState() => _TebligatlarState();
}

class _TebligatlarState extends State<_Tebligatlar> {
  bool hepsi = false;

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final v = context.ofis.veri;
    final l =
        depo.isler
            .where((i) => i.uetsTarihi != null || i.kaynak != null)
            .where((i) => hepsi || (!i.tamamlandi && v.karar(i.id) == null))
            .toList()
          ..sort((a, b) => a.sonGun.compareTo(b.sonGun));
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Karar bekleyen'),
                selected: !hepsi,
                onSelected: (_) => setState(() => hepsi = false),
              ),
              ChoiceChip(
                label: const Text('Tümü'),
                selected: hepsi,
                onSelected: (_) => setState(() => hepsi = true),
              ),
              ActionChip(
                avatar: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('UETS\'den çek'),
                onPressed: () => _git(context, const UetsEkrani()),
              ),
            ],
          ),
        ),
        if (l.isEmpty)
          BosMesaj(
            hepsi
                ? 'Henüz tebligat yok.'
                : 'Karar bekleyen tebligat yok. Çalışanların çektiği '
                      'tebligatlar buraya düşer.',
          ),
        for (final i in l) _TebligatKarti(i),
      ],
    );
  }
}

class _TebligatKarti extends StatelessWidget {
  final Is i;
  const _TebligatKarti(this.i);

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final v = context.ofis.veri;
    final k = v.karar(i.id);
    final bakan = v.dosyayaBakanlar(i.dosyaId).map((u) => u.ad).join(', ');
    final belgeler = depo.belgeler.where((b) => b.isId == i.id).toList();
    final tarihsiz = i.tarihBilinmiyor;
    final sureli = i.sureMiktar != null && !tarihsiz;
    final ekleyen = v.ekleyenler[i.id];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    i.baslik,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  tarihsiz
                      ? 'Tarih yok'
                      : sureli
                      ? kalanGunMetni(i.sonGun)
                      : 'Süre yok',
                  style: TextStyle(
                    color: sureli ? isRenk(i) : sureRengi,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                i.dosyaId == null
                    ? 'Dosyaya bağlanmadı'
                    : depo.dosyaBasligi(i.dosyaId),
                if (i.tebligTarihi != null && !tarihsiz)
                  'Tebliğ: ${gunFmt(i.tebligTarihi!)}',
                sureli
                    ? 'Süre: ${i.sureMiktar} ${i.sureBirim}'
                          '${i.kesin ? ' (kesin)' : ''} · son gün ${gunFmt(i.sonGun)}'
                    : tarihsiz
                    ? 'Tebliğ tarihi okunamadı; belgeyi açıp tarihi girin.'
                    : 'Tebligatın içinde süre bulunamadı; belgeyi açıp '
                          'son günü girin.',
                if (i.tarihNotu != null) 'Dikkat: ${i.tarihNotu}',
                if (ekleyen != null) 'Çeken: ${v.kisiAdi(ekleyen)}',
                if (i.dosyaId != null)
                  'Dosyaya bakan: ${bakan.isEmpty ? 'kimse' : bakan}',
                if (k != null)
                  k.atanan == null
                      ? 'Karar: dosyaya bakan devam ediyor'
                      : 'Karar: ${v.kisiAdi(k.atanan)} kişisine atandı',
              ].join('\n'),
              style: const TextStyle(height: 1.4),
            ),
            for (final b in belgeler) BelgeSatiri(b),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _git(context, IsFormu(is_: i)),
                  child: Text(
                    tarihsiz
                        ? 'Tarihi gir'
                        : sureli
                        ? 'Düzenle'
                        : 'Son günü gir',
                  ),
                ),
                if (i.dosyaId == null)
                  FilledButton.tonal(
                    onPressed: () => _bagla(context, depo, i),
                    child: const Text('Dosyaya bağla'),
                  )
                else ...[
                  if (bakan.isNotEmpty && k == null)
                    TextButton(
                      onPressed: () =>
                          Ofis.ornek.islem((x) => x.tebligatKarari(i.id, null)),
                      child: const Text('Bakan devam etsin'),
                    ),
                  FilledButton.tonal(
                    onPressed: () => tebligatAta(context, i),
                    child: const Text('Kişiye ata'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _bagla(BuildContext context, Depo depo, Is i) async {
    String? secili;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hangi dosyaya ait?'),
        content: SizedBox(
          width: 480,
          child: DosyaSecici(secili: null, degisti: (x) => secili = x),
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
    if (ok != true || secili == null) return;
    for (final b in depo.belgeler.where((b) => b.isId == i.id)) {
      b.dosyaId = secili!;
    }
    i.dosyaId = secili;
    depo.isKaydet(i);
  }
}

// ------------------------------------------------------------- İşler

class _Gorevler extends StatefulWidget {
  const _Gorevler();
  @override
  State<_Gorevler> createState() => _GorevlerState();
}

class _GorevlerState extends State<_Gorevler> {
  String? kisi;

  @override
  Widget build(BuildContext context) {
    final o = context.ofis;
    final l = o.veri.gorevler
        .where((g) => kisi == null || g.atanan == kisi)
        .toList();
    int sira(Gorev g) => switch (g.durum) {
      GorevDurumu.kontrolde => o.yonetici ? 0 : 3,
      GorevDurumu.iade => 1,
      _ => 2,
    };
    final uzak = DateTime(2999);
    l.sort((a, b) {
      final s = sira(a).compareTo(sira(b));
      return s != 0 ? s : (a.sonGun ?? uzak).compareTo(b.sonGun ?? uzak);
    });
    final acik = l.where((g) => !g.bitti).toList();
    final biten = l.where((g) => g.bitti).toList();
    return Scaffold(
      floatingActionButton: o.yonetici
          ? FloatingActionButton.extended(
              onPressed: () => gorevVer(context),
              icon: const Icon(Icons.add_task),
              label: const Text('İş ver'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          if (o.yonetici && o.veri.uyeler.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Herkes'),
                    selected: kisi == null,
                    onSelected: (_) => setState(() => kisi = null),
                  ),
                  for (final u in o.veri.uyeler.where((u) => u.aktif))
                    ChoiceChip(
                      label: Text(u.ad),
                      selected: kisi == u.id,
                      onSelected: (_) => setState(() => kisi = u.id),
                    ),
                ],
              ),
            ),
          if (acik.isEmpty)
            BosMesaj(
              o.yonetici
                  ? 'Bekleyen iş yok. "İş ver" ile çalışanlara iş atayın.'
                  : 'Size atanmış bekleyen iş yok.',
            ),
          for (final g in acik) GorevSatiri(g),
          if (biten.isNotEmpty)
            ExpansionTile(
              title: Text('Tamamlananlar (${biten.length})'),
              children: [for (final g in biten) GorevSatiri(g)],
            ),
        ],
      ),
    );
  }
}

class GorevSatiri extends StatelessWidget {
  final Gorev g;
  const GorevSatiri(this.g, {super.key});
  @override
  Widget build(BuildContext context) {
    final o = context.ofis;
    final son = gorevSonGunu(context.depo, g);
    return ListTile(
      leading: Icon(Icons.assignment_outlined, color: gorevRengi(g.durum)),
      title: Text(g.baslik),
      subtitle: Text(
        [
          g.durum.ad,
          if (o.yonetici) o.veri.kisiAdi(g.atanan),
          if (g.dosyaId != null) context.depo.dosyaBasligi(g.dosyaId),
        ].join(' · '),
      ),
      trailing: son == null || g.bitti
          ? null
          : Text(
              kalanGunMetni(son),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: kalanGun(son) <= 2 ? sureRengi : isRengi,
              ),
            ),
      onTap: () => _git(context, GorevDetay(g.id)),
    );
  }
}

// --------------------------------------------------- Dosya atamaları

class _Dosyalar extends StatefulWidget {
  const _Dosyalar();
  @override
  State<_Dosyalar> createState() => _DosyalarState();
}

class _DosyalarState extends State<_Dosyalar> {
  String ara = '';
  bool atanmayan = false;

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final v = context.ofis.veri;
    final q = ara.toLowerCase();
    final l =
        depo.dosyalar
            .where((d) => !d.arsiv)
            .where((d) => !atanmayan || v.dosyayaBakanlar(d.id).isEmpty)
            .where(
              (d) =>
                  q.isEmpty ||
                  '${d.baslik} ${d.konu} ${depo.muvekkilAdlari(d)}'
                      .toLowerCase()
                      .contains(q),
            )
            .toList()
          ..sort((a, b) => a.baslik.compareTo(b.baslik));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Dosya ara',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (s) => setState(() => ara = s),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Atanmayan'),
                selected: atanmayan,
                onSelected: (s) => setState(() => atanmayan = s),
              ),
            ],
          ),
        ),
        Expanded(
          child: l.isEmpty
              ? const BosMesaj('Dosya bulunamadı.')
              : ListView.builder(
                  itemCount: l.length,
                  itemBuilder: (context, i) {
                    final d = l[i];
                    final b = v.dosyayaBakanlar(d.id);
                    return ListTile(
                      title: Text(d.baslik),
                      subtitle: Text(
                        b.isEmpty
                            ? 'Kimseye atanmadı'
                            : b.map((u) => u.ad).join(', '),
                      ),
                      onTap: () => dosyayiAc(context, d.id),
                      trailing: IconButton(
                        tooltip: 'Kimler görsün?',
                        icon: const Icon(Icons.group_add_outlined),
                        onPressed: () => dosyaAta(context, d.id),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------- Ekip

class _Ekip extends StatelessWidget {
  const _Ekip();

  void _mesaj(BuildContext c, String m) =>
      ScaffoldMessenger.of(c)
          .showSnackBar(SnackBar(persist: false, content: Text(m)));

  Future<void> _davetGoster(BuildContext context, Uye u) => showDialog<void>(
    context: context,
    builder: (c) {
      final m = Ofis.ornek.davetMetni(u);
      return AlertDialog(
        title: Text('${u.ad} için davet'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bu mesajı ${u.ad} kişisine gönderin. Kod yalnız '
                  '${u.eposta} hesabıyla çalışır.',
                ),
                const SizedBox(height: 12),
                SelectableText(m, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Kapat'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Kopyala'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: m));
              Navigator.pop(c);
              _mesaj(context, 'Davet mesajı kopyalandı.');
            },
          ),
        ],
      );
    },
  );

  Future<void> _ekle(BuildContext context) async {
    final ad = TextEditingController(), eposta = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Çalışan ekle'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: ad,
                  decoration: kutu('Adı soyadı *'),
                  validator: zorunlu,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: eposta,
                  keyboardType: TextInputType.emailAddress,
                  decoration: kutu('Google hesabı (Gmail) *'),
                  validator: (v) {
                    final e = (v ?? '').trim().toLowerCase();
                    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(e)) {
                      return 'E-posta adresini yazın';
                    }
                    return Ofis.ornek.veri.uyeler.any((u) => u.eposta == e)
                        ? 'Bu hesap zaten ekli'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    _mesaj(context, 'Drive\'da kutusu hazırlanıyor…');
    try {
      final u = await Ofis.ornek.uyeEkle(ad.text.trim(), eposta.text);
      if (context.mounted) await _davetGoster(context, u);
    } catch (e) {
      if (context.mounted) {
        _mesaj(
          context,
          'Eklenemedi. Adresin bir Google hesabı olduğundan emin olun. ($e)',
        );
      }
    }
  }

  Future<void> _kapat(BuildContext context, Uye u) async {
    if (!await onayla(
      context,
      '${u.ad} ofis kayıtlarını artık göremeyecek. Cihazındaki ofis '
      'kayıtları, uygulamayı ilk açtığında silinir. Devam edilsin mi?',
      evet: 'Erişimi kapat',
    )) {
      return;
    }
    try {
      await Ofis.ornek.uyeAktif(u, false);
    } catch (_) {
      if (context.mounted) {
        _mesaj(context, 'İnternet gelince Drive erişimi de kapatılacak.');
      }
    }
    if (context.mounted) await _devret(context, u);
  }

  Future<void> _devret(BuildContext context, Uye u) async {
    final n = Ofis.ornek.veri.atamalar.where((a) => a.uyeId == u.id).length;
    final yeni = await kisiSec(
      context,
      baslik: '${u.ad} kişisinin $n dosyası kime devredilsin?',
      haric: u.id,
      vazgec: 'Şimdi değil',
    );
    if (yeni != null) await Ofis.ornek.islem((k) => k.devret(u.id, yeni));
  }

  @override
  Widget build(BuildContext context) {
    final o = context.ofis;
    final v = o.veri;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: o.merkez?.anaId == null ? null : () => _ekle(context),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Çalışan ekle'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          if (v.uyeler.isEmpty)
            const BosMesaj(
              'Henüz çalışan yok. Eklediğiniz kişiye uygulama bir davet '
              'mesajı hazırlar.',
            ),
          for (final u in v.uyeler)
            ListTile(
              enabled: u.aktif,
              leading: CircleAvatar(
                child: Text(u.ad.isEmpty ? '?' : u.ad.characters.first),
              ),
              title: Text(u.ad),
              subtitle: Text(
                [
                  u.eposta,
                  if (!u.aktif)
                    'Erişimi kapalı'
                  else if (!v.islenenler.any((i) => i.id.startsWith(u.id)))
                    'Henüz bir şey göndermedi',
                  '${v.atamalar.where((a) => a.uyeId == u.id).length} dosya',
                  '${v.gorevler.where((g) => g.atanan == u.id && !g.bitti).length} açık iş',
                ].join(' · '),
              ),
              trailing: PopupMenuButton<String>(
                enabled: true,
                onSelected: (s) => switch (s) {
                  'davet' => _davetGoster(context, u),
                  'is' => gorevVer(context, kisi: u.id),
                  'devret' => _devret(context, u),
                  'kapat' => _kapat(context, u),
                  _ => o.uyeAktif(u, true),
                },
                itemBuilder: (_) => [
                  if (u.aktif) ...[
                    const PopupMenuItem(value: 'is', child: Text('İş ver')),
                    const PopupMenuItem(
                      value: 'davet',
                      child: Text('Davet mesajı'),
                    ),
                  ],
                  const PopupMenuItem(
                    value: 'devret',
                    child: Text('Dosyalarını devret'),
                  ),
                  PopupMenuItem(
                    value: u.aktif ? 'kapat' : 'ac',
                    child: Text(u.aktif ? 'Erişimi kapat' : 'Erişimi aç'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------- Bildirimler

class _Bildirimler extends StatelessWidget {
  const _Bildirimler();

  void _ac(BuildContext context, OfisBildirimi b) {
    final o = Ofis.ornek;
    o.okunduYap([b]);
    final depo = context.depo;
    final i = depo.isler.where((x) => x.id == b.isId).firstOrNull;
    if (b.gorevId != null && o.veri.gorevler.any((g) => g.id == b.gorevId)) {
      _git(context, GorevDetay(b.gorevId!));
    } else if (o.yonetici && b.tur == 'tebligat') {
      DefaultTabController.of(context).animateTo(0);
    } else if (i != null) {
      _git(context, IsFormu(is_: i));
    } else {
      dosyayiAc(context, b.dosyaId);
    }
  }

  static IconData _ikon(String tur) => switch (tur) {
    'tebligat' => Icons.mark_email_unread_outlined,
    'gorev' => Icons.assignment_outlined,
    'son_gun' => Icons.edit_calendar_outlined,
    _ => Icons.folder_shared_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final o = context.ofis;
    final l = o.bildirimler;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (l.isEmpty) const BosMesaj('Bildirim yok.'),
        if (o.okunmamis > 0)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => o.okunduYap(l),
              child: const Text('Hepsini okundu yap'),
            ),
          ),
        for (final b in l)
          ListTile(
            leading: Icon(
              _ikon(b.tur),
              color: o.okundu(b) ? Colors.grey : durusmaRengi,
            ),
            title: Text(
              b.metin,
              style: TextStyle(
                fontWeight: o.okundu(b) ? null : FontWeight.w600,
              ),
            ),
            subtitle: Text(gunSaatFmt(b.zaman)),
            onTap: () => _ac(context, b),
          ),
      ],
    );
  }
}

class _Hareketler extends StatelessWidget {
  const _Hareketler();
  @override
  Widget build(BuildContext context) {
    final l = context.ofis.veri.hareketler;
    if (l.isEmpty) return const BosMesaj('Henüz hareket yok.');
    return ListView.builder(
      itemCount: l.length,
      itemBuilder: (_, i) => ListTile(
        dense: true,
        title: Text(l[i].metin),
        subtitle: Text(gunSaatFmt(l[i].zaman)),
      ),
    );
  }
}
