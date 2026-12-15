import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../belge_deposu.dart';
import '../metin_cikar.dart';
import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import '../zabit.dart';
import '../zabit_isle.dart';
import 'formlar.dart';
import 'para.dart';

/// Zabıt / ara karar sayılan belge türleri.
const zabitTurleri = {'Duruşma zaptı', 'Ara karar', 'Tensip zaptı'};

bool zabitMi(Belge b) => zabitTurleri.contains(b.tur);

/// Yüklenen zabıt belgesinden işleri çıkarır ve sonuç ekranını açar.
Future<void> zapttanIsCikar(
  BuildContext context,
  Belge b, {
  Uint8List? veri,
  Durusma? durusma,
}) async {
  final depo = context.depo;
  final dosya = depo.dosya(b.dosyaId);
  if (dosya == null) return;
  var metin = '';
  final nokta = b.dosyaAdi.lastIndexOf('.');
  final uzanti = nokta >= 0 ? b.dosyaAdi.substring(nokta) : '';
  veri ??= await BelgeDeposu.oku(b.dosyaAdi);
  if (veri != null) {
    if (!context.mounted) return;
    metin = await _bekleyerek(context, metinCikar(veri, uzanti));
  }
  if (!context.mounted) return;
  if (!_okunabilir(metin)) {
    final yapistirilan = await zabitMetniSor(
      context,
      aciklama:
          'Bu belgeden metin okunamadı (taranmış PDF veya resim olabilir). '
          'UYAP\'ta zaptı açıp "GEREĞİ DÜŞÜNÜLDÜ" kısmını kopyalayıp buraya '
          'yapıştırırsanız işleri yine otomatik çıkarırım.',
    );
    if (yapistirilan == null || !context.mounted) return;
    metin = yapistirilan;
  }
  final kayit = zabitIsle(depo, dosya, metin, durusma: durusma);
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ZabitSonucSayfasi(kayit, dosya: dosya)),
  );
}

/// Belge yüklemeden yalnızca yapıştırılan metinle çalışır.
Future<void> zabitMetniIle(
  BuildContext context,
  String dosyaId, {
  Durusma? durusma,
}) async {
  final depo = context.depo;
  final dosya = depo.dosya(dosyaId);
  if (dosya == null) return;
  final metin = await zabitMetniSor(context);
  if (metin == null || !context.mounted) return;
  final kayit = zabitIsle(depo, dosya, metin, durusma: durusma);
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ZabitSonucSayfasi(kayit, dosya: dosya)),
  );
}

bool _okunabilir(String m) {
  final k = trKucuk(m);
  return m.trim().length >= 60 &&
      (k.contains('gereği') ||
          k.contains('karar verildi') ||
          k.contains('süre'));
}

Future<String> _bekleyerek(BuildContext context, Future<String> is_) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          SizedBox(width: 16),
          Expanded(child: Text('Zabıt okunuyor…')),
        ],
      ),
    ),
  );
  try {
    return await is_;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

Future<String?> zabitMetniSor(BuildContext context, {String? aciklama}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Zabıt metnini yapıştırın'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              aciklama ??
                  'Duruşma zaptının veya ara kararın metnini (özellikle '
                      '"GEREĞİ DÜŞÜNÜLDÜ" kısmını) yapıştırın. Size düşen işleri '
                      've sonraki duruşmayı takvime eklerim.',
            ),
            bosluk,
            TextField(
              controller: c,
              maxLines: 10,
              minLines: 6,
              decoration: kutu(
                'Zabıt metni',
                ipucu: 'GEREĞİ DÜŞÜNÜLDÜ: 1- Davacı vekiline …',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(d, c.text.trim().isEmpty ? null : c.text),
          child: const Text('İşleri çıkar'),
        ),
      ],
    ),
  );
}

String _sureMetni(ZabitMaddesi m) {
  if (m.miktar == null) return 'Süre belirtilmemiş';
  return '${m.miktar} ${m.birim}${m.kesin ? ' (kesin)' : ''}';
}

class ZabitSonucSayfasi extends StatelessWidget {
  final ZabitKaydi kayit;
  final Dosya dosya;
  const ZabitSonucSayfasi(this.kayit, {super.key, required this.dosya});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final s = kayit.cozum;
    // Silinenleri göstermemek için depodan güncel hâli al
    final isler = kayit.eklenenIsler
        .where((e) => depo.isler.any((i) => i.id == e.$2.id))
        .toList();
    final yeniDurusma = kayit.eklenenDurusma == null
        ? null
        : depo.durusmalar
              .where((d) => d.id == kayit.eklenenDurusma!.id)
              .firstOrNull;
    final hicYok =
        s.bizeIsler.isEmpty && s.sonrakiDurusma == null && s.maddeler.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Duruşmada yapılacaklar')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_available, color: Color(0xFF2E7D32)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hicYok
                        ? 'Zapta bir karar maddesi bulamadım. İşleri elle ekleyebilirsiniz.'
                        : '${isler.length} iş${yeniDurusma != null ? ' ve sonraki duruşma' : ''} '
                              'takviminize kaydedildi. '
                              'Süreler ${gunFmt(kayit.baslangic)} tarihinden başlatıldı.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '${depo.dosyaBasligi(dosya.id)} · müvekkil ${dosya.muvekkilSifati.toLowerCase()}',
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          BolumBasligi('Size düşen işler (${isler.length})', renk: isRengi),
          if (isler.isEmpty)
            const BosMesaj('Size süre verilen bir madde bulunamadı.'),
          for (final (m, i) in isler)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IsSatiri(
                    depo.isler.firstWhere((x) => x.id == i.id),
                    dosyaGoster: false,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => IsFormu(
                          is_: depo.isler.firstWhere((x) => x.id == i.id),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${m.no}. madde: ${m.metin}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Takvimden kaldır',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => depo.isSil(i.id),
                        ),
                      ],
                    ),
                  ),
                  if (m.tebligden)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(
                        'Bu süre ara kararın tebliğinden başlıyor. Tebliğ '
                        'tarihi belli olunca işi açıp tarihi düzeltin.',
                        style: TextStyle(color: Color(0xFFE65100)),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => IsFormu(dosyaId: dosya.id)),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Eksik iş varsa elle ekle'),
            ),
          ),
          if (s.sonrakiDurusma != null) ...[
            BolumBasligi('Sonraki duruşma', renk: durusmaRengi),
            ListTile(
              leading: const Icon(Icons.gavel, color: durusmaRengi),
              title: Text(gunSaatFmt(s.sonrakiDurusma!)),
              subtitle: Text(
                yeniDurusma != null
                    ? 'Takvime eklendi'
                    : kayit.mevcutSonraki != null
                    ? 'Zaten takvimde kayıtlı'
                    : 'Takvimden kaldırıldı',
              ),
              trailing: yeniDurusma == null
                  ? null
                  : IconButton(
                      tooltip: 'Takvimden kaldır',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => depo.durusmaSil(yeniDurusma.id),
                    ),
              onTap: yeniDurusma == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DurusmaFormu(durusma: yeniDurusma),
                      ),
                    ),
            ),
          ],
          if (s.karsiyaSureler.isNotEmpty) ...[
            const BolumBasligi(
              'Karşı tarafa verilen süreler (takvime eklenmedi)',
              renk: Colors.grey,
            ),
            for (final m in s.karsiyaSureler)
              ListTile(
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(m.baslik),
                subtitle: Text(_sureMetni(m)),
                trailing: TextButton(
                  onPressed: () => _karsiyiEkle(context, m),
                  child: const Text('Bana da ekle'),
                ),
              ),
          ],
          if (s.digerleri.isNotEmpty) ...[
            const BolumBasligi('Diğer kararlar', renk: Colors.blueGrey),
            for (final m in s.digerleri)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 12, child: Text('${m.no}')),
                title: Text(m.metin),
              ),
          ],
          if (kayit.durusma != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${gunFmt(kayit.durusma!.tarih)} duruşması tamamlandı olarak '
                'işaretlendi; ara karar duruşmanın sonucuna yazıldı.',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }

  void _karsiyiEkle(BuildContext context, ZabitMaddesi m) {
    final depo = context.depo;
    final sonGun = m.miktar == null
        ? kayit.baslangic.add(const Duration(days: 7))
        : sureHesapla(kayit.baslangic, m.miktar!, m.birim).sonGun;
    final yeni = Is(
      id: yeniId(),
      baslik: 'Karşı taraf: ${m.baslik}',
      dosyaId: dosya.id,
      tebligTarihi: kayit.baslangic,
      sureMiktar: m.miktar,
      sureBirim: m.birim,
      sonGun: sonGun,
      kesin: m.kesin,
    );
    depo.isKaydet(yeni);
    kayit.eklenenIsler.add((m, yeni));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Takip için takvime eklendi.')),
    );
  }
}

/// Zabıt dosyası yükleyip işleri çıkarır (belge "Duruşma zaptı" olarak kaydedilir).
Future<void> zabitYukle(
  BuildContext context,
  String dosyaId, {
  Durusma? durusma,
}) async {
  final b = await belgeYukle(
    context,
    dosyaId,
    tur: 'Duruşma zaptı',
    zabitIsle: false,
  );
  if (b == null || !context.mounted) return;
  await zapttanIsCikar(context, b, durusma: durusma);
}

/// Duruşma sonrası belirgin "zaptı ekle" kutusu.
class ZabitKutusu extends StatelessWidget {
  final String dosyaId;
  final Durusma? durusma;
  final VoidCallback? bitti;
  const ZabitKutusu({
    super.key,
    required this.dosyaId,
    this.durusma,
    this.bitti,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFE8EAF6),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.playlist_add_check, color: Color(0xFF3F51B5)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Duruşma zaptını ekleyin, yapılacakları otomatik çıkarayım',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Size verilen süreler ve sonraki duruşma takviminize kaydedilir.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    await zabitYukle(context, dosyaId, durusma: durusma);
                    bitti?.call();
                  },
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Zabıt dosyası seç'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await zabitMetniIle(context, dosyaId, durusma: durusma);
                    bitti?.call();
                  },
                  icon: const Icon(Icons.content_paste),
                  label: const Text('Metni yapıştır'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
