import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../belge_deposu.dart';
import '../metin_cikar.dart';
import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import '../zabit.dart' show trKucuk;
import 'formlar.dart';
import 'gorusmeler.dart';
import 'kisiler.dart';

// ------------------------------------------------------------ Takvim (.ics)

String _icsMetin(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\n', '\\n');

String _icsZaman(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}'
    '${d.day.toString().padLeft(2, '0')}T${d.hour.toString().padLeft(2, '0')}'
    '${d.minute.toString().padLeft(2, '0')}00';

String _icsGun(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}'
    '${d.day.toString().padLeft(2, '0')}';

/// Duruşmalar ve bekleyen süreler için iCalendar (.ics) metni.
String takvimDosyasi(Depo depo, {DateTime? simdi}) {
  final n = simdi ?? DateTime.now();
  final sinir = n.subtract(const Duration(days: 30));
  final b = StringBuffer()
    ..writeln('BEGIN:VCALENDAR')
    ..writeln('VERSION:2.0')
    ..writeln('PRODID:-//Avukat Ajanda//TR')
    ..writeln('CALSCALE:GREGORIAN')
    ..writeln('X-WR-CALNAME:Avukat Ajanda')
    ..writeln('X-WR-TIMEZONE:Europe/Istanbul');
  final damga = '${_icsZaman(n.toUtc())}Z';
  for (final d in depo.durusmalar) {
    if (d.tarih.isBefore(sinir)) continue;
    final baslik = depo.dosyaBasligi(d.dosyaId);
    b
      ..writeln('BEGIN:VEVENT')
      ..writeln('UID:durusma-${d.id}@avukatajanda')
      ..writeln('DTSTAMP:$damga')
      ..writeln('DTSTART:${_icsZaman(d.tarih)}')
      ..writeln('DTEND:${_icsZaman(d.tarih.add(const Duration(hours: 1)))}')
      ..writeln('SUMMARY:${_icsMetin('Duruşma: $baslik')}')
      ..writeln(
        'DESCRIPTION:${_icsMetin([if (d.tur.isNotEmpty) d.tur, if (d.salon.isNotEmpty) 'Salon: ${d.salon}', if (d.eDurusma) 'e-Duruşma'].join('\n'))}',
      )
      ..writeln('BEGIN:VALARM')
      ..writeln('ACTION:DISPLAY')
      ..writeln('DESCRIPTION:${_icsMetin('Duruşma: $baslik')}')
      ..writeln('TRIGGER:-P1D')
      ..writeln('END:VALARM')
      ..writeln('END:VEVENT');
  }
  for (final i in depo.isler) {
    if (i.tamamlandi || i.sonGun.isBefore(sinir)) continue;
    final ad = 'Son gün: ${i.baslik.isEmpty ? 'Süre' : i.baslik}';
    b
      ..writeln('BEGIN:VEVENT')
      ..writeln('UID:sure-${i.id}@avukatajanda')
      ..writeln('DTSTAMP:$damga')
      ..writeln('DTSTART;VALUE=DATE:${_icsGun(i.sonGun)}')
      ..writeln(
        'DTEND;VALUE=DATE:${_icsGun(i.sonGun.add(const Duration(days: 1)))}',
      )
      ..writeln('SUMMARY:${_icsMetin(ad)}')
      ..writeln(
        'DESCRIPTION:${_icsMetin(i.dosyaId == null ? '' : depo.dosyaBasligi(i.dosyaId))}',
      )
      ..writeln('BEGIN:VALARM')
      ..writeln('ACTION:DISPLAY')
      ..writeln('DESCRIPTION:${_icsMetin(ad)}')
      ..writeln('TRIGGER:-P3D')
      ..writeln('END:VALARM')
      ..writeln('END:VEVENT');
  }
  b.writeln('END:VCALENDAR');
  return b.toString().replaceAll('\n', '\r\n');
}

Future<void> takvimeAktar(BuildContext context) async {
  final depo = context.depo;
  final veri = utf8.encode(takvimDosyasi(depo));
  final ad =
      'avukat-ajanda-takvim-${DateTime.now().toIso8601String().substring(0, 10)}.ics';
  try {
    final yol = await FilePicker.saveFile(
      dialogTitle: 'Takvim dosyasını kaydet',
      fileName: ad,
      bytes: veri,
      mimeType: 'text/calendar',
    );
    if (yol == null || !context.mounted) return;
    // Açmak için geçici kopya (Android'de kaydedilen yer içerik adresidir)
    String? acilacak;
    if (!kIsWeb) {
      try {
        final f = File(
          '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}$ad',
        );
        await f.writeAsBytes(veri);
        acilacak = f.path;
      } catch (_) {}
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Takvim dosyası hazır'),
        content: const Text(
          'Outlook: dosyayı açın, "Takvime ekle"ye basın.\n\n'
          'Google Takvim: bilgisayarda calendar.google.com → Ayarlar → '
          'İçe ve dışa aktar → İçe aktar ile bu dosyayı seçin. Telefonunuzdaki '
          'Google Takvim de aynı hesapla eşitlenir.\n\n'
          'Aynı dosyayı tekrar aktarırsanız kayıtlar çoğalmaz, güncellenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Tamam'),
          ),
          if (acilacak != null)
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                OpenFilex.open(acilacak!, type: 'text/calendar');
              },
              child: const Text('Dosyayı aç'),
            ),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          content: Text('Takvim dosyası kaydedilemedi: $e'),
        ),
      );
    }
  }
}

// ------------------------------------------------------------ Genel arama

class AramaSonucu {
  final IconData ikon;
  final String baslik;
  final String alt;
  final void Function(BuildContext) ac;
  AramaSonucu(this.ikon, this.baslik, this.alt, this.ac);
}

bool _icerir(String metin, List<String> kelimeler) {
  final k = trKucuk(metin);
  return kelimeler.every(k.contains);
}

/// Kayıtlarda arar (belge içerikleri hariç).
List<AramaSonucu> genelArama(Depo depo, String q) {
  final kelimeler = trKucuk(q)
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .toList();
  if (kelimeler.isEmpty) return const [];
  final l = <AramaSonucu>[];
  for (final d in depo.dosyalar) {
    final m = [
      d.esasNo,
      d.mahkeme,
      d.konu,
      d.tur,
      d.icNo,
      d.etiketler.join(' '),
      depo.muvekkilAdlari(d),
      d.karsiTarafIds.map((i) => depo.kisi(i)?.ad ?? '').join(' '),
    ].join(' ');
    if (_icerir(m, kelimeler)) {
      l.add(
        AramaSonucu(
          Icons.folder_outlined,
          d.baslik,
          [
            depo.muvekkilAdlari(d),
            d.konu,
          ].where((e) => e.isNotEmpty).join(' · '),
          (c) => dosyayiAc(c, d.id),
        ),
      );
    }
  }
  for (final k in depo.kisiler) {
    if (_icerir(
      [k.ad, k.telefon, k.eposta, k.kimlikNo, k.not].join(' '),
      kelimeler,
    )) {
      l.add(
        AramaSonucu(
          Icons.person_outline,
          k.ad,
          [k.rol, k.telefon].where((e) => e.isNotEmpty).join(' · '),
          (c) => Navigator.of(c)
              .push(MaterialPageRoute(builder: (_) => KisiDetay(kisiId: k.id))),
        ),
      );
    }
  }
  for (final i in depo.isler) {
    if (_icerir('${i.baslik} ${i.kaynakMetni ?? ''}', kelimeler)) {
      l.add(
        AramaSonucu(
          Icons.timer_outlined,
          i.baslik.isEmpty ? 'Süre' : i.baslik,
          'Son gün ${gunFmt(i.sonGun)} · ${depo.dosyaBasligi(i.dosyaId)}',
          (c) =>
              Navigator.of(c)
                  .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
        ),
      );
    }
  }
  for (final n in depo.notlar) {
    if (_icerir(n.metin, kelimeler)) {
      l.add(
        AramaSonucu(
          Icons.sticky_note_2_outlined,
          n.metin.length > 80 ? '${n.metin.substring(0, 80)}…' : n.metin,
          'Not · ${depo.dosyaBasligi(n.dosyaId)}',
          (c) => dosyayiAc(c, n.dosyaId),
        ),
      );
    }
  }
  for (final b in depo.belgeler) {
    if (_icerir('${b.ad} ${b.tur}', kelimeler)) {
      l.add(_belgeSonucu(depo, b, 'Belge adı'));
    }
  }
  for (final g in depo.gorusmeler) {
    final m = [
      g.baslik,
      g.not,
      depo.kisi(g.kisiId)?.ad ?? '',
      for (final s in g.sorular) s.cevap,
    ].join(' ');
    if (_icerir(m, kelimeler)) {
      l.add(
        AramaSonucu(
          Icons.record_voice_over_outlined,
          gorusmeBasligi(depo, g),
          'Görüşme · ${gunFmt(g.tarih)}',
          (c) =>
              Navigator.of(c)
                  .push(MaterialPageRoute(builder: (_) => GorusmeDetay(g.id))),
        ),
      );
    }
  }
  return l;
}

AramaSonucu _belgeSonucu(Depo depo, Belge b, String nerede) => AramaSonucu(
  Icons.description_outlined,
  b.ad,
  '$nerede · ${b.tur} · ${b.dosyaId.isEmpty ? 'Tebligatlarım' : depo.dosyaBasligi(b.dosyaId)}',
  (c) async {
    final h = await BelgeDeposu.ac(b.dosyaAdi);
    if (h != null && c.mounted) {
      ScaffoldMessenger.of(c)
          .showSnackBar(SnackBar(persist: false, content: Text(h)));
    }
  },
);

/// Belge metinleri (oturum boyunca bellekte tutulur, cihaza yazılmaz).
final _belgeMetinleri = <String, String>{};

class GenelAramaEkrani extends StatefulWidget {
  const GenelAramaEkrani({super.key});
  @override
  State<GenelAramaEkrani> createState() => _GenelAramaEkraniState();
}

class _GenelAramaEkraniState extends State<GenelAramaEkrani> {
  final _q = TextEditingController();
  List<AramaSonucu> _sonuc = const [];
  final _belgeSonuc = <AramaSonucu>[];
  bool _belgeIci = false;
  int? _taranan;
  int _nesil = 0;

  void _ara() {
    final depo = context.depo;
    setState(() {
      _sonuc = genelArama(depo, _q.text);
      _belgeSonuc.clear();
      _taranan = null;
    });
    if (_belgeIci && _q.text.trim().length > 2) _belgeIcindeAra();
  }

  Future<void> _belgeIcindeAra() async {
    final nesil = ++_nesil;
    final depo = context.depo;
    final kelimeler = trKucuk(_q.text)
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    final adaGore = _sonuc.map((s) => s.baslik).toSet();
    var n = 0;
    for (final b in List.of(depo.belgeler)) {
      if (nesil != _nesil || !mounted) return;
      var m = _belgeMetinleri[b.id];
      if (m == null) {
        final veri = await BelgeDeposu.oku(b.dosyaAdi);
        final uz = b.dosyaAdi.contains('.')
            ? b.dosyaAdi.substring(b.dosyaAdi.lastIndexOf('.'))
            : '';
        m = veri == null ? '' : await metinCikar(veri, uz);
        _belgeMetinleri[b.id] = m;
      }
      n++;
      if (_icerir(m, kelimeler) && !adaGore.contains(b.ad)) {
        _belgeSonuc.add(_belgeSonucu(depo, b, 'Belge içinde'));
      }
      if (mounted && nesil == _nesil) setState(() => _taranan = n);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tum = [..._sonuc, ..._belgeSonuc];
    final toplamBelge = context.depo.belgeler.length;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => _ara(),
          decoration: const InputDecoration(
            hintText: 'Müvekkil, esas no, mahkeme, not, belge…',
            border: InputBorder.none,
          ),
        ),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            dense: true,
            title: const Text('Belgelerin içinde de ara (PDF, UDF, Word)'),
            subtitle: _belgeIci && _taranan != null
                ? Text('$_taranan / $toplamBelge belge tarandı')
                : null,
            value: _belgeIci,
            onChanged: (v) {
              setState(() => _belgeIci = v);
              _ara();
            },
          ),
          if (_q.text.trim().isNotEmpty && tum.isEmpty)
            const BosMesaj('Sonuç bulunamadı.'),
          for (final s in tum)
            ListTile(
              leading: Icon(s.ikon),
              title: Text(
                s.baslik,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                s.alt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => s.ac(context),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Aylık özet

class AylikOzetEkrani extends StatefulWidget {
  const AylikOzetEkrani({super.key});
  @override
  State<AylikOzetEkrani> createState() => _AylikOzetEkraniState();
}

class _AylikOzetEkraniState extends State<AylikOzetEkrani> {
  DateTime _ay = DateTime(DateTime.now().year, DateTime.now().month);

  bool _ayda(DateTime d) => d.year == _ay.year && d.month == _ay.month;

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final durusmalar = depo.durusmalar.where((d) => _ayda(d.tarih)).toList()
      ..sort((a, b) => a.tarih.compareTo(b.tarih));
    final sureler = depo.isler.where((i) => _ayda(i.sonGun)).toList()
      ..sort((a, b) => a.sonGun.compareTo(b.sonGun));
    final taksitler = <(Dosya, TaksitSatiri)>[];
    for (final d in depo.dosyalar) {
      for (final t in depo.hesap(d.id).taksitDurumlari) {
        if (_ayda(t.taksit.vade)) taksitler.add((d, t));
      }
    }
    taksitler.sort((a, b) => a.$2.taksit.vade.compareTo(b.$2.taksit.vade));
    final masraflar = depo.masraflar.where((m) => _ayda(m.tarih)).toList();
    final tahsilatlar = depo.tahsilatlar.where((t) => _ayda(t.tarih)).toList();
    double top(Iterable<double> l) => l.fold(0.0, (a, b) => a + b);
    final beklenen = top(taksitler.map((t) => t.$2.kalan));
    final ucretGelen = top(
      tahsilatlar.where((t) => t.tur == 'Vekalet ücreti').map((t) => t.tutar),
    );
    final avansGelen = top(
      tahsilatlar.where((t) => t.tur == 'Masraf avansı').map((t) => t.tutar),
    );
    final masrafTop = top(masraflar.map((m) => m.tutar));
    final alacak = top(depo.dosyalar.map((d) => depo.hesap(d.id).toplamAlacak));

    Widget kutu(String e, String d, IconData i, Color r) => SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(i, color: r),
              const SizedBox(height: 6),
              Text(
                d,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(e, style: const TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aylık özet'),
        actions: [
          IconButton(
            tooltip: 'Önceki ay',
            icon: const Icon(Icons.chevron_left),
            onPressed: () =>
                setState(() => _ay = DateTime(_ay.year, _ay.month - 1)),
          ),
          Center(child: Text(ayYilFmt(_ay))),
          IconButton(
            tooltip: 'Sonraki ay',
            icon: const Icon(Icons.chevron_right),
            onPressed: () =>
                setState(() => _ay = DateTime(_ay.year, _ay.month + 1)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  kutu(
                    'Duruşma',
                    '${durusmalar.length}',
                    Icons.event,
                    durusmaRengi,
                  ),
                  kutu(
                    'Süre / son gün',
                    '${sureler.length}',
                    Icons.timer_outlined,
                    sureRengi,
                  ),
                  kutu(
                    'Beklenen taksit',
                    tl(beklenen),
                    Icons.payments_outlined,
                    Colors.teal,
                  ),
                  kutu(
                    'Alınan ücret',
                    tl(ucretGelen),
                    Icons.savings_outlined,
                    Colors.green,
                  ),
                  kutu(
                    'Alınan avans',
                    tl(avansGelen),
                    Icons.account_balance_wallet_outlined,
                    Colors.indigo,
                  ),
                  kutu(
                    'Yapılan masraf',
                    tl(masrafTop),
                    Icons.receipt_long_outlined,
                    Colors.deepOrange,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Tüm dosyalarda müvekkillerden alınacak toplam: ${tl(alacak)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              BolumBasligi('Duruşmalar (${durusmalar.length})'),
              if (durusmalar.isEmpty) const BosMesaj('Bu ay duruşma yok.'),
              for (final d in durusmalar)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.event),
                  title: Text(depo.dosyaBasligi(d.dosyaId)),
                  subtitle: Text(gunSaatFmt(d.tarih)),
                  onTap: () => dosyayiAc(context, d.dosyaId),
                ),
              BolumBasligi('Süreler (${sureler.length})'),
              if (sureler.isEmpty)
                const BosMesaj('Bu ay son günü olan süre yok.'),
              for (final i in sureler)
                ListTile(
                  dense: true,
                  leading: Icon(
                    i.tamamlandi ? Icons.check_circle : Icons.timer_outlined,
                    color: i.tamamlandi ? Colors.green : sureRengi,
                  ),
                  title: Text(i.baslik.isEmpty ? 'Süre' : i.baslik),
                  subtitle: Text(
                    '${gunFmt(i.sonGun)} · ${depo.dosyaBasligi(i.dosyaId)}',
                  ),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
                ),
              BolumBasligi('Taksitler (${taksitler.length})'),
              if (taksitler.isEmpty)
                const BosMesaj('Bu ay vadesi gelen taksit yok.'),
              for (final (d, t) in taksitler)
                ListTile(
                  dense: true,
                  leading: Icon(
                    t.durum == TaksitDurumu.odendi
                        ? Icons.check_circle
                        : Icons.payments_outlined,
                    color: t.durum == TaksitDurumu.odendi
                        ? Colors.green
                        : (t.durum == TaksitDurumu.gecikti ? Colors.red : null),
                  ),
                  title: Text(
                    '${depo.muvekkilAdlari(d)} · ${tl(t.taksit.tutar)}',
                  ),
                  subtitle: Text(
                    '${gunFmt(t.taksit.vade)} · ${d.baslik}'
                    '${t.kalan > 0 ? ' · kalan ${tl(t.kalan)}' : ''}',
                  ),
                  onTap: () => dosyayiAc(context, d.id),
                ),
              BolumBasligi('Masraflar (${masraflar.length})'),
              for (final m in masraflar)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text('${m.tur} · ${tl(m.tutar)}'),
                  subtitle: Text(
                    '${gunFmt(m.tarih)} · ${depo.dosyaBasligi(m.dosyaId)}',
                  ),
                  onTap: () => dosyayiAc(context, m.dosyaId),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
