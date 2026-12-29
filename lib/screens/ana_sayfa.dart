import 'package:material_ui/material_ui.dart';

import '../ofis/ofis.dart';
import '../ortak.dart';
import '../tarih.dart';
import '../tema.dart';
import '../tercihler.dart';
import 'formlar.dart';
import 'araclar.dart';
import 'emsal_ekrani.dart';
import 'gorusmeler.dart';
import 'uets_ekrani.dart';
import 'uyap_ekrani.dart';

class AnaSayfa extends StatelessWidget {
  const AnaSayfa({super.key});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final bugun = gunBasi(DateTime.now());
    final yarin = DateTime(bugun.year, bugun.month, bugun.day + 1);
    final bekleyen = depo
        .sonucBekleyenler()
        .where(
          (d) => !ayniGun(d.tarih, bugun) || d.tarih.isBefore(DateTime.now()),
        )
        .toList();
    final bugunku = depo
        .gunDurusmalari(bugun)
        .where((d) => !bekleyen.contains(d))
        .toList();
    final yarinki = depo.gunDurusmalari(yarin);
    final isler = depo.bekleyenIsler();
    final geciken = isler.where((i) => kalanGun(i.sonGun) < 0).toList();
    final ucretler = depo.vadesiYaklasanUcretler();
    final yaklasan = isler.where((i) {
      final k = kalanGun(i.sonGun);
      return k >= 0 && k <= Tercihler.ornek.yaklasanGun;
    }).toList();

    final alacak = depo.dosyalar
        .where((d) => !d.arsiv)
        .fold(0.0, (t, d) => t + depo.hesap(d.id).toplamAlacak);
    final ozet = [
      OzetKutusu(
        baslik: 'Bugünkü duruşma',
        deger: '${depo.gunDurusmalari(bugun).length}',
        ikon: Icons.gavel,
        renk: Renkler.morMavi,
      ),
      OzetKutusu(
        baslik: 'Yaklaşan süre (${Tercihler.ornek.yaklasanGun} gün)',
        deger: '${yaklasan.length}',
        ikon: Icons.timer_outlined,
        renk: Renkler.turuncu,
      ),
      OzetKutusu(
        baslik: 'Geciken iş',
        deger: '${geciken.length}',
        ikon: Icons.warning_amber_rounded,
        renk: geciken.isEmpty ? Renkler.yesil : Renkler.kirmizi,
      ),
      if (depo.tamYetki)
        OzetKutusu(
          baslik: 'Müvekkillerden alacak',
          deger: tl(alacak),
          ikon: Icons.account_balance_wallet_outlined,
          renk: Renkler.turkuaz,
        ),
    ];
    final kontrol = isler.where((i) => i.tarihNotu != null).toList();
    final ana = <Widget>[
      if (depo.bos && !Ofis.ornek.kurumsal) _BosBaslangic(),
      if (kontrol.isNotEmpty) ...[
        BolumBasligi(
          'Tarihi kontrol edilecek tebligatlar (${kontrol.length})',
          renk: sureRengi,
        ),
        for (final i in kontrol)
          ListTile(
            leading: const Icon(Icons.event_busy, color: sureRengi),
            title: Text(i.baslik),
            subtitle: Text(i.tarihNotu!),
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
          ),
      ],
      if (!depo.bos)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: LayoutBuilder(
            builder: (context, c) {
              final sutun = c.maxWidth >= 700 ? 4 : 2;
              final en = (c.maxWidth - 10 * (sutun - 1)) / sutun;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final o in ozet) SizedBox(width: en, child: o)],
              );
            },
          ),
        ),
      if (bekleyen.isNotEmpty) ...[
        const BolumBasligi('Sonuç girilmedi', renk: sureRengi),
        for (final d in bekleyen)
          DurusmaSatiri(
            d,
            tarihGoster: true,
            trailing: FilledButton.tonal(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => SonucFormu(durusma: d))),
              child: const Text('Sonuç gir'),
            ),
          ),
      ],
      BolumBasligi('Bugün · ${uzunFmt(bugun)}', renk: durusmaRengi),
      if (bugunku.isEmpty) const BosMesaj('Bugün duruşma yok.'),
      for (final d in bugunku) DurusmaSatiri(d),
      const BolumBasligi('Yarın'),
      if (yarinki.isEmpty) const BosMesaj('Yarın duruşma yok.'),
      for (final d in yarinki) DurusmaSatiri(d),
      if (geciken.isNotEmpty) ...[
        const BolumBasligi('Geciken işler', renk: sureRengi),
        for (final i in geciken)
          IsSatiri(i, onTap: () => dosyayiAc(context, i.dosyaId)),
      ],
      BolumBasligi(
        'Son günü yaklaşan süreler (${Tercihler.ornek.yaklasanGun} gün)',
        renk: isRengi,
      ),
      if (yaklasan.isEmpty)
        BosMesaj('Önümüzdeki ${Tercihler.ornek.yaklasanGun} günde süre yok.'),
      for (final i in yaklasan)
        IsSatiri(i, onTap: () => dosyayiAc(context, i.dosyaId)),
      if (ucretler.isNotEmpty) ...[
        const BolumBasligi('Müvekkilden alınacak ödemeler', renk: durusmaRengi),
        for (final h in ucretler)
          ListTile(
            leading: Icon(
              Icons.payments_outlined,
              color: kalanGun(h.sonrakiTaksit!.vade) < 0
                  ? sureRengi
                  : durusmaRengi,
            ),
            title: Text(depo.dosyaBasligi(h.dosya!.id)),
            subtitle: Text(
              [
                depo.muvekkilAdlari(h.dosya!),
                'Vade ${gunFmt(h.sonrakiTaksit!.vade)}',
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  tl(h.sonrakiTaksitKalan),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  kalanGunMetni(h.sonrakiTaksit!.vade),
                  style: TextStyle(
                    fontSize: 12,
                    color: kalanGun(h.sonrakiTaksit!.vade) < 0
                        ? sureRengi
                        : null,
                  ),
                ),
              ],
            ),
            onTap: () => dosyayiAc(context, h.dosya!.id),
          ),
      ],
      const SizedBox(height: 88),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bugün'),
        actions: [
          IconButton(
            tooltip: 'Ara',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const GenelAramaEkrani())),
          ),
          IconButton(
            tooltip: 'Emsal karar ara',
            icon: const Icon(Icons.gavel),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const EmsalEkrani())),
          ),
          if (depo.tamYetki)
            IconButton(
              tooltip: 'Aylık özet',
              icon: const Icon(Icons.insights_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AylikOzetEkrani()),
              ),
            ),
          IconButton(
            tooltip: 'Google / Outlook takvimine aktar',
            icon: const Icon(Icons.ios_share),
            onPressed: () => takvimeAktar(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _hizliEkle(context),
        icon: const Icon(Icons.add),
        label: const Text('Ekle'),
      ),
      body: context.genis
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: ListView(children: ana)),
                const VerticalDivider(width: 1),
                const SizedBox(width: 360, child: _HaftalikOzet()),
              ],
            )
          : ListView(children: ana),
    );
  }

  void _hizliEkle(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.event),
              title: const Text('Duruşma'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const DurusmaFormu()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('UYAP\'tan dosya ve duruşma çek'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const UyapEkrani()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: const Text('UETS\'den tebligat al'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const UetsEkrani()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.mark_email_unread_outlined),
              title: const Text('Tebligat geldi (son gün hesapla)'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const IsFormu(tebligat: true),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Süre / yapılacak iş'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const IsFormu()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Dosya'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const DosyaFormu()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: const Text('Danışmanlık / sözleşme işi'),
              subtitle: const Text('Esas no ve mahkeme gerekmez'),
              onTap: () {
                Navigator.pop(c);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const DosyaFormu(tur: 'Danışmanlık'),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.record_voice_over_outlined),
              title: const Text('Müvekkil görüşmesi'),
              subtitle: const Text('Hazır sorulara cevapları yazın'),
              onTap: () {
                Navigator.pop(c);
                yeniGorusme(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BosBaslangic extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hoş geldiniz', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Henüz kayıt yok. Uygulamayı denemek için örnek dosyalar yükleyebilir '
              'ya da doğrudan kendi dosyanızı ekleyebilirsiniz. Örnek verileri '
              'daha sonra Ayarlar\'dan silebilirsiniz.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => context.depo.ornekVeriYukle(),
                  child: const Text('Örnek verilerle dene'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const DosyaFormu())),
                  child: const Text('İlk dosyamı ekle'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HaftalikOzet extends StatelessWidget {
  const _HaftalikOzet();
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final bugun = gunBasi(DateTime.now());
    return ListView(
      children: [
        const BolumBasligi('Bu hafta'),
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (context) {
              final g = DateTime(bugun.year, bugun.month, bugun.day + i);
              final du = depo.gunDurusmalari(g);
              final is_ = depo
                  .gunIsleri(g)
                  .where((x) => !x.tamamlandi)
                  .toList();
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${gunAdiFmt(g)}, ${gunFmt(g)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isGunuMu(g) ? null : Colors.grey,
                      ),
                    ),
                    if (du.isEmpty && is_.isEmpty)
                      const Text('—', style: TextStyle(color: Colors.grey)),
                    for (final d in du)
                      InkWell(
                        onTap: () => dosyayiAc(context, d.dosyaId),
                        child: Text(
                          '• ${saatFmt(d.tarih)} ${depo.dosyaBasligi(d.dosyaId)}',
                          style: const TextStyle(color: durusmaRengi),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    for (final x in is_)
                      Text(
                        '• Son gün: ${x.baslik}',
                        style: TextStyle(color: isRenk(x)),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
