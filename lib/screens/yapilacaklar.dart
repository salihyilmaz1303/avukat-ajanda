import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ortak.dart';
import '../tarih.dart';
import 'formlar.dart';
import 'tebligatlarim.dart';
import 'uets_ekrani.dart';

class YapilacaklarEkrani extends StatefulWidget {
  const YapilacaklarEkrani({super.key});
  @override
  State<YapilacaklarEkrani> createState() => _YapilacaklarEkraniState();
}

class _YapilacaklarEkraniState extends State<YapilacaklarEkrani> {
  bool tamamlananlar = false;

  void _ac(Is i) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i)));

  Future<void> _ertele(Is i) async {
    final t = await tarihSec(context, i.sonGun);
    if (t == null || !mounted) return;
    i.sonGun = t;
    context.depo.degisti();
  }

  Widget _satir(Is i) => Row(
    children: [
      Expanded(child: IsSatiri(i, onTap: () => _ac(i))),
      PopupMenuButton<String>(
        onSelected: (v) {
          if (v == 'ertele') _ertele(i);
          if (v == 'dosya') dosyayiAc(context, i.dosyaId);
          if (v == 'duzenle') _ac(i);
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'ertele', child: Text('Ertele')),
          if (i.dosyaId != null)
            const PopupMenuItem(value: 'dosya', child: Text('Dosyaya git')),
          const PopupMenuItem(value: 'duzenle', child: Text('Düzenle')),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final bekleyen = depo.bekleyenIsler();
    final gecikmis = bekleyen.where((i) => kalanGun(i.sonGun) < 0).toList();
    final bugun = bekleyen.where((i) => kalanGun(i.sonGun) == 0).toList();
    final hafta = bekleyen.where((i) {
      final k = kalanGun(i.sonGun);
      return k > 0 && k <= 7;
    }).toList();
    final sonra = bekleyen.where((i) => kalanGun(i.sonGun) > 7).toList();
    final biten = depo.isler.where((i) => i.tamamlandi).toList()
      ..sort((a, b) => b.sonGun.compareTo(a.sonGun));

    List<Widget> grup(String b, List<Is> l, {Color? renk}) => l.isEmpty
        ? []
        : [BolumBasligi('$b (${l.length})', renk: renk), ...l.map(_satir)];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Yapılacaklar / Süreler'),
        actions: [
          IconButton(
            tooltip: 'UETS\'den tebligat al',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const UetsEkrani())),
          ),
          IconButton(
            tooltip: 'Tebligatlarım',
            icon: const Icon(Icons.folder_special_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TebligatlarimEkrani()),
            ),
          ),
          IconButton(
            tooltip: 'Tebligat geldi',
            icon: const Icon(Icons.mark_email_unread_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const IsFormu(tebligat: true)),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => tamamlananlar = !tamamlananlar),
            child: Text(tamamlananlar ? 'Bekleyenler' : 'Tamamlananlar'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const IsFormu())),
        icon: const Icon(Icons.add),
        label: const Text('Yeni iş'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: tamamlananlar
            ? [
                if (biten.isEmpty) const BosMesaj('Tamamlanan iş yok.'),
                ...biten.map(_satir),
              ]
            : [
                if (bekleyen.isEmpty) const BosMesaj('Bekleyen iş yok.'),
                ...grup('Gecikmiş', gecikmis, renk: sureRengi),
                ...grup('Bugün', bugun, renk: isRengi),
                ...grup('Bu hafta', hafta),
                ...grup('Daha sonra', sonra),
              ],
      ),
    );
  }
}
