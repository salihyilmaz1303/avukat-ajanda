import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import '../tercihler.dart';
import '../uyap.dart';
import 'uets_ekrani.dart';

final uyapPortal = Portal(
  ad: 'UYAP',
  adres: () => Tercihler.ornek.uyapAdresi,
  adresKaydet: (v) => Tercihler.ornek.uyapAdresiAyarla = v,
  okuEtiketi: 'Dosyaları çek',
  masaustuAciklama:
      'Bu bilgisayarda uygulama içi tarayıcı açılamadı (Microsoft Edge '
      'WebView2 bileşeni eksik olabilir). UYAP Avukat Portalı\'nı '
      'tarayıcınızda açıp "Dosya Sorgulama" ya da "Duruşma Sorgulama" '
      'listesinde Ctrl+A ve Ctrl+C ile kopyalayın, buraya dönüp "Sayfa '
      'metnini yapıştır"a basın.',
  isle: uyapMetniniIsle,
  evrakYakala: true,
);

class UyapEkrani extends StatelessWidget {
  const UyapEkrani({super.key});
  @override
  Widget build(BuildContext context) => UetsEkrani(portal: uyapPortal);
}

Future<void> uyapMetniniIsle(BuildContext context, String metin) async {
  final l = uyapCozumle(metin, context.depo.dosyalar);
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => UyapSonucEkrani(l, hamMetin: metin)),
  );
}

class UyapSonucEkrani extends StatefulWidget {
  final List<UyapDosya> liste;
  final String hamMetin;
  const UyapSonucEkrani(this.liste, {super.key, required this.hamMetin});
  @override
  State<UyapSonucEkrani> createState() => _UyapSonucEkraniState();
}

class _UyapSonucEkraniState extends State<UyapSonucEkrani> {
  final _islenen = <int>{};

  /// Dosyanın kayıtlı olmayan duruşmaları.
  List<DateTime> _yeniDurusmalar(Depo depo, UyapDosya u, String? dosyaId) {
    if (dosyaId == null) return u.durusmalar;
    final mevcut = depo.dosyaDurusmalari(dosyaId);
    return u.durusmalar.where((t) => !mevcut.any((d) => d.tarih == t)).toList();
  }

  void _isle(int i) {
    final depo = context.depo;
    final u = widget.liste[i];
    var dosyaId = u.dosyaId;
    if (dosyaId == null) {
      final d = Dosya(id: yeniId(), esasNo: u.esasNo, mahkeme: u.mahkeme);
      depo.dosyalar.add(d);
      dosyaId = d.id;
    }
    for (final t in _yeniDurusmalar(depo, u, dosyaId)) {
      depo.durusmalar.add(Durusma(id: yeniId(), dosyaId: dosyaId, tarih: t));
    }
    depo.degisti();
    setState(() => _islenen.add(i));
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final bekleyen = [
      for (var i = 0; i < widget.liste.length; i++)
        if (!_islenen.contains(i) &&
            (widget.liste[i].dosyaId == null ||
                _yeniDurusmalar(
                  depo,
                  widget.liste[i],
                  widget.liste[i].dosyaId,
                ).isNotEmpty))
          i,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('UYAP\'tan bulunanlar'),
        actions: [
          IconButton(
            tooltip: 'Sayfa metnini kopyala (sorun bildirmek için)',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => metniKopyala(context, widget.hamMetin),
          ),
        ],
      ),
      floatingActionButton: bekleyen.length < 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                for (final i in bekleyen) {
                  _isle(i);
                }
              },
              icon: const Icon(Icons.done_all),
              label: Text('Hepsini ekle (${bekleyen.length})'),
            ),
      body: widget.liste.isEmpty
          ? const BosMesaj(
              'Bu sayfada dosya bulunamadı. Dosya veya duruşma listesinin '
              'açık olduğu sayfada tekrar deneyin.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 80),
              children: [
                for (var i = 0; i < widget.liste.length; i++)
                  _satir(depo, i, widget.liste[i]),
              ],
            ),
    );
  }

  Widget _satir(Depo depo, int i, UyapDosya u) {
    final yeniDur = _yeniDurusmalar(depo, u, u.dosyaId);
    final islendi = _islenen.contains(i);
    final yapilacakYok = u.dosyaId != null && yeniDur.isEmpty;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: Icon(
          islendi || yapilacakYok ? Icons.check_circle : Icons.folder_outlined,
          color: islendi || yapilacakYok ? Colors.green : durusmaRengi,
        ),
        title: Text('${u.mahkeme} ${u.esasNo}'.trim()),
        subtitle: Text(
          [
            u.dosyaId != null ? 'Uygulamada kayıtlı' : 'Yeni dosya',
            if (u.durusmalar.isNotEmpty)
              'Duruşma: ${u.durusmalar.map(gunSaatFmt).join(', ')}',
            if (u.dosyaId != null && yeniDur.isNotEmpty)
              '${yeniDur.length} yeni duruşma eklenecek',
          ].join('\n'),
        ),
        isThreeLine: u.durusmalar.isNotEmpty,
        trailing: islendi || yapilacakYok
            ? null
            : FilledButton.tonal(
                onPressed: () => _isle(i),
                child: Text(u.dosyaId == null ? 'Dosya ekle' : 'Ekle'),
              ),
        onTap: u.dosyaId == null ? null : () => dosyayiAc(context, u.dosyaId!),
      ),
    );
  }
}
