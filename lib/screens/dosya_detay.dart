import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ofis/ofis.dart';
import '../ortak.dart';
import '../tarih.dart';
import 'formlar.dart';
import 'gorusmeler.dart';
import 'kisiler.dart';
import 'ofis/atama.dart';
import 'para.dart';
import 'zabit_sonuc.dart';

class DosyaDetay extends StatelessWidget {
  final String dosyaId;
  const DosyaDetay({super.key, required this.dosyaId});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final d = depo.dosya(dosyaId);
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Dosya bulunamadı')),
      );
    }
    final durusmalar = depo.dosyaDurusmalari(d.id);
    final isler = depo.dosyaIsleri(d.id);
    final notlar = depo.dosyaNotlari(d.id);

    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d.ustBaslik),
              Text(
                d.altBaslik,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Düzenle',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => DosyaFormu(dosya: d))),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'arsiv') {
                  d.arsiv = !d.arsiv;
                  if (d.arsiv) d.durum = 'Kapandı / Arşiv';
                  if (!d.arsiv && d.durum == 'Kapandı / Arşiv') {
                    d.durum = 'Derdest';
                  }
                  depo.degisti();
                } else if (v == 'sil') {
                  if (await onayla(
                        context,
                        'Dosya ve ona bağlı tüm duruşma, süre ve notlar silinsin mi?',
                      ) &&
                      context.mounted) {
                    Navigator.pop(context);
                    depo.dosyaSil(d.id);
                  }
                } else {
                  d.durum = v;
                  depo.degisti();
                }
              },
              itemBuilder: (_) => [
                for (final s in dosyaDurumlari)
                  if (s != 'Kapandı / Arşiv')
                    PopupMenuItem(value: s, child: Text('Durum: $s')),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'arsiv',
                  child: Text(d.arsiv ? 'Arşivden çıkar' : 'Arşivle'),
                ),
                if (depo.tamYetki)
                  const PopupMenuItem(value: 'sil', child: Text('Dosyayı sil')),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: !context.genis,
            tabAlignment: context.genis
                ? TabAlignment.fill
                : TabAlignment.start,
            tabs: [
              const Tab(text: 'Genel'),
              Tab(text: 'Duruşmalar (${durusmalar.length})'),
              Tab(
                text: 'Süreler (${isler.where((i) => !i.tamamlandi).length})',
              ),
              Tab(text: 'Belgeler (${depo.dosyaBelgeleri(d.id).length})'),
              Tab(text: depo.tamYetki ? 'Masraf / Ücret' : 'Masraflar'),
              Tab(text: 'Notlar (${notlar.length})'),
              const Tab(text: 'Kişiler'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _Genel(d),
            _Durusmalar(d, durusmalar),
            _Sureler(d, isler),
            BelgelerSekmesi(d),
            MasraflarSekmesi(d),
            _Notlar(d, notlar),
            _Kisiler(d),
          ],
        ),
      ),
    );
  }
}

class _Satir extends StatelessWidget {
  final String etiket;
  final String deger;
  const _Satir(this.etiket, this.deger);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(etiket, style: const TextStyle(color: Colors.grey)),
        ),
        Expanded(child: Text(deger.isEmpty ? '—' : deger)),
      ],
    ),
  );
}

class _Genel extends StatelessWidget {
  final Dosya d;
  const _Genel(this.d);
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final sonraki = depo.sonrakiDurusma(d.id);
    final sabitNotlar = depo.dosyaNotlari(d.id).where((n) => n.sabit);
    final para = NumberFormat.decimalPattern('tr_TR');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            DurumEtiketi(d.durum),
            if (d.arsiv) const Chip(label: Text('Arşivde')),
            for (final e in d.etiketler) Chip(label: Text(e)),
          ],
        ),
        const SizedBox(height: 12),
        for (final n in sabitNotlar)
          Card(
            color: Colors.amber.shade50,
            child: ListTile(
              leading: const Icon(Icons.push_pin, color: Colors.amber),
              title: Text(n.metin),
              onTap: () => notDuzenle(context, d.id, not: n),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.event, color: durusmaRengi),
            title: Text(
              sonraki == null
                  ? 'Planlanmış duruşma yok'
                  : 'Sonraki duruşma: ${gunSaatFmt(sonraki.tarih)}',
            ),
            subtitle: sonraki == null
                ? null
                : Text(
                    '${kalanGunMetni(sonraki.tarih)} · ${sonraki.tur}'
                    '${sonraki.salon.isNotEmpty ? ' · ${sonraki.salon}' : ''}',
                  ),
            trailing: TextButton(
              child: const Text('Duruşma ekle'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => DurusmaFormu(dosyaId: d.id)),
              ),
            ),
          ),
        ),
        if (Ofis.ornek.kurumsal) _Bakanlar(d.id),
        const SizedBox(height: 8),
        _Satir('Esas no', d.esasNo),
        _Satir('Mahkeme', d.mahkeme),
        _Satir('Dosya türü', d.tur),
        _Satir(d.davasiz ? 'İşin konusu' : 'Dava konusu', d.konu),
        _Satir('Müvekkil', depo.muvekkilAdlari(d)),
        _Satir('Müvekkil sıfatı', d.muvekkilSifati),
        _Satir(
          'Karşı taraf',
          d.karsiTarafIds.map((i) => depo.kisi(i)?.ad ?? '').join(', '),
        ),
        _Satir('Karşı taraf vekili', depo.kisi(d.karsiVekilId)?.ad ?? ''),
        _Satir(
          'Açılış tarihi',
          d.acilisTarihi == null ? '' : gunFmt(d.acilisTarihi!),
        ),
        _Satir(
          'Dava değeri',
          d.davaDegeri == null ? '' : '${para.format(d.davaDegeri)} TL',
        ),
        _Satir('İç dosya no', d.icNo),
        const SizedBox(height: 8),
        Text(
          'Müvekkil görüşmeleri (${depo.dosyaGorusmeleri(d.id).length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final g in depo.dosyaGorusmeleri(d.id)) GorusmeSatiri(g),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => yeniGorusme(
              context,
              dosyaId: d.id,
              kisiId: d.muvekkilIds.firstOrNull,
            ),
            icon: const Icon(Icons.add),
            label: const Text('Görüşme kaydı ekle'),
          ),
        ),
      ],
    );
  }
}

/// Ofiste: dosyaya kimler bakıyor.
class _Bakanlar extends StatelessWidget {
  final String dosyaId;
  const _Bakanlar(this.dosyaId);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Ofis.ornek,
    builder: (context, _) {
      final o = Ofis.ornek;
      final l = o.veri.dosyayaBakanlar(dosyaId);
      return Card(
        child: ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: Text(
            l.isEmpty ? 'Kimseye atanmadı' : l.map((u) => u.ad).join(', '),
          ),
          subtitle: const Text('Dosyaya bakanlar'),
          trailing: !o.yonetici
              ? null
              : Wrap(
                  children: [
                    TextButton(
                      onPressed: () => dosyaAta(context, dosyaId),
                      child: const Text('Ata'),
                    ),
                    TextButton(
                      onPressed: () => gorevVer(context, dosyaId: dosyaId),
                      child: const Text('İş ver'),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}

class _EkleButonu extends StatelessWidget {
  final String metin;
  final VoidCallback onTap;
  const _EkleButonu(this.metin, this.onTap);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonalIcon(
        onPressed: onTap,
        icon: const Icon(Icons.add),
        label: Text(metin),
      ),
    ),
  );
}

class _Durusmalar extends StatelessWidget {
  final Dosya d;
  final List<Durusma> liste;
  const _Durusmalar(this.d, this.liste);
  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    return ListView(
      children: [
        _EkleButonu('Duruşma ekle', () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DurusmaFormu(dosyaId: d.id)),
          );
        }),
        ZabitKutusu(dosyaId: d.id),
        if (liste.isEmpty) const BosMesaj('Henüz duruşma yok.'),
        for (final du in liste.reversed)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  title: Text('${gunSaatFmt(du.tarih)} · ${du.tur}'),
                  subtitle: Text(
                    [
                      gunAdiFmt(du.tarih),
                      if (du.eDurusma) 'E-duruşma',
                      if (du.salon.isNotEmpty) du.salon,
                    ].join(' · '),
                  ),
                  trailing: du.tamamlandi
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : du.tarih.isBefore(simdi)
                      ? FilledButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => SonucFormu(durusma: du),
                            ),
                          ),
                          child: const Text('Sonuç gir'),
                        )
                      : Text(
                          kalanGunMetni(du.tarih),
                          style: const TextStyle(color: durusmaRengi),
                        ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DurusmaFormu(durusma: du),
                    ),
                  ),
                ),
                if (du.sonuc.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text('Sonuç: ${du.sonuc}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Sureler extends StatelessWidget {
  final Dosya d;
  final List<Is> liste;
  const _Sureler(this.d, this.liste);
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        _EkleButonu('Süre / iş ekle', () {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => IsFormu(dosyaId: d.id)));
        }),
        if (liste.isEmpty) const BosMesaj('Bu dosyada süre veya iş yok.'),
        for (final i in liste)
          IsSatiri(
            i,
            dosyaGoster: false,
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
          ),
      ],
    );
  }
}

class _Notlar extends StatelessWidget {
  final Dosya d;
  final List<Not> liste;
  const _Notlar(this.d, this.liste);
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        _EkleButonu('Not ekle', () => notDuzenle(context, d.id)),
        if (liste.isEmpty) const BosMesaj('Henüz not yok.'),
        for (final n in liste)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: n.sabit
                  ? const Icon(Icons.push_pin, color: Colors.amber)
                  : null,
              title: Text(n.metin),
              subtitle: Text(gunSaatFmt(n.tarih)),
              onTap: () => notDuzenle(context, d.id, not: n),
            ),
          ),
      ],
    );
  }
}

class _Kisiler extends StatelessWidget {
  final Dosya d;
  const _Kisiler(this.d);
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    Widget grup(String baslik, List<String> idler) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BolumBasligi(baslik),
        if (idler.isEmpty) const BosMesaj('—'),
        for (final id in idler)
          if (depo.kisi(id) != null) KisiSatiri(depo.kisi(id)!),
      ],
    );
    return ListView(
      children: [
        grup('Müvekkil (${d.muvekkilSifati})', d.muvekkilIds),
        grup('Karşı taraf', d.karsiTarafIds),
        grup('Karşı taraf vekili', [?d.karsiVekilId]),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Kişileri değiştirmek için sağ üstteki düzenle düğmesini kullanın.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
