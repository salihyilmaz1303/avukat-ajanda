import 'package:material_ui/material_ui.dart';

import '../ortak.dart';
import '../tarih.dart';
import 'formlar.dart';

class TakvimEkrani extends StatefulWidget {
  const TakvimEkrani({super.key});
  @override
  State<TakvimEkrani> createState() => _TakvimEkraniState();
}

class _TakvimEkraniState extends State<TakvimEkrani> {
  DateTime secili = gunBasi(DateTime.now());
  late DateTime ay = DateTime(secili.year, secili.month);

  void _ayDegistir(int fark) =>
      setState(() => ay = DateTime(ay.year, ay.month + fark));

  @override
  Widget build(BuildContext context) {
    final takvim = _AyIzgarasi(
      ay: ay,
      secili: secili,
      sec: (g) => setState(() {
        secili = g;
        if (g.month != ay.month) ay = DateTime(g.year, g.month);
      }),
    );
    final ust = Row(
      children: [
        IconButton(
          onPressed: () => _ayDegistir(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            ayYilFmt(ay),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          onPressed: () => _ayDegistir(1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
    final gunListesi = _GunListesi(gun: secili);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Takvim'),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              secili = gunBasi(DateTime.now());
              ay = DateTime(secili.year, secili.month);
            }),
            child: const Text('Bugün'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => DurusmaFormu(gun: secili))),
        icon: const Icon(Icons.add),
        label: Text('${gunFmt(secili)} duruşma ekle'),
      ),
      body: context.genis
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        ust,
                        Expanded(child: takvim),
                      ],
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                SizedBox(width: 380, child: gunListesi),
              ],
            )
          : Column(
              children: [
                ust,
                SizedBox(height: 330, child: takvim),
                const Divider(height: 1),
                Expanded(child: gunListesi),
              ],
            ),
    );
  }
}

class _AyIzgarasi extends StatelessWidget {
  final DateTime ay;
  final DateTime secili;
  final ValueChanged<DateTime> sec;
  const _AyIzgarasi({
    required this.ay,
    required this.secili,
    required this.sec,
  });

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final ilk = DateTime(ay.year, ay.month, 1);
    final bas = DateTime(ilk.year, ilk.month, 1 - (ilk.weekday - 1));
    const gunler = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    final bugun = gunBasi(DateTime.now());
    final renkler = Theme.of(context).colorScheme;

    return Column(
      children: [
        Row(
          children: [
            for (final g in gunler)
              Expanded(
                child: Center(
                  child: Text(
                    g,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(
            children: [
              for (var h = 0; h < 6; h++)
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Builder(
                          builder: (context) {
                            final g = DateTime(
                              bas.year,
                              bas.month,
                              bas.day + h * 7 + i,
                            );
                            final buAy = g.month == ay.month;
                            final du = depo.gunDurusmalari(g);
                            final is_ = depo
                                .gunIsleri(g)
                                .where((x) => !x.tamamlandi)
                                .toList();
                            final seciliMi = ayniGun(g, secili);
                            final bugunMu = ayniGun(g, bugun);
                            return Expanded(
                              child: InkWell(
                                onTap: () => sec(g),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  margin: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: seciliMi
                                        ? renkler.primaryContainer
                                        : (!isGunuMu(g) && buAy)
                                        ? Colors.grey.withValues(alpha: 0.08)
                                        : null,
                                    borderRadius: BorderRadius.circular(8),
                                    border: bugunMu
                                        ? Border.all(
                                            color: renkler.primary,
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                  child: Column(
                                    children: [
                                      const SizedBox(height: 4),
                                      Text(
                                        '${g.day}',
                                        style: TextStyle(
                                          color: buAy
                                              ? (resmiTatilMi(g)
                                                    ? sureRengi
                                                    : null)
                                              : Colors.grey.shade400,
                                          fontWeight: bugunMu
                                              ? FontWeight.bold
                                              : null,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (context.genis) ...[
                                        for (final d in du.take(2))
                                          _Etiket(
                                            '${saatFmt(d.tarih)} ${depo.dosya(d.dosyaId)?.esasNo ?? ''}',
                                            durusmaRengi,
                                          ),
                                        for (final x in is_.take(1))
                                          _Etiket(x.baslik, isRenk(x)),
                                        if (du.length + is_.length > 3)
                                          Text(
                                            '+${du.length + is_.length - 3}',
                                            style: const TextStyle(
                                              fontSize: 10,
                                            ),
                                          ),
                                      ] else
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (du.isNotEmpty)
                                              _Nokta(durusmaRengi, du.length),
                                            if (is_.isNotEmpty)
                                              _Nokta(
                                                isRenk(is_.first),
                                                is_.length,
                                              ),
                                          ],
                                        ),
                                      const SizedBox(height: 4),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Nokta extends StatelessWidget {
  final Color renk;
  final int sayi;
  const _Nokta(this.renk, this.sayi);
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 1),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      color: renk,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      '$sayi',
      style: const TextStyle(color: Colors.white, fontSize: 9),
    ),
  );
}

class _Etiket extends StatelessWidget {
  final String metin;
  final Color renk;
  const _Etiket(this.metin, this.renk);
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
    padding: const EdgeInsets.symmetric(horizontal: 3),
    decoration: BoxDecoration(
      color: renk.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      metin,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 10, color: renk),
    ),
  );
}

class _GunListesi extends StatelessWidget {
  final DateTime gun;
  const _GunListesi({required this.gun});
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final du = depo.gunDurusmalari(gun);
    final is_ = depo.gunIsleri(gun);
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        BolumBasligi(uzunFmt(gun)),
        if (resmiTatilMi(gun)) const BosMesaj('Resmi tatil'),
        if (adliTatilMi(gun)) const BosMesaj('Adli tatil dönemi'),
        if (du.isEmpty && is_.isEmpty) const BosMesaj('Bu gün kayıt yok.'),
        for (final d in du) DurusmaSatiri(d),
        if (is_.isNotEmpty)
          const BolumBasligi('Son günü olan işler', renk: isRengi),
        for (final i in is_)
          IsSatiri(
            i,
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
          ),
      ],
    );
  }
}
