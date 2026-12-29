import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/tarih.dart';
import 'package:avukat_takip/tebligat/uets_belge.dart';
import 'package:avukat_takip/tebligat/uets_tarih.dart';
import 'package:avukat_takip/uets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _simdi = DateTime(2026, 12, 29, 10);

Uint8List _pdf(String metin) =>
    Uint8List.fromList(utf8.encode('%PDF-1.4\n$metin\n${' ' * 300}'));

Uint8List _eyp(Map<String, Uint8List> dosyalar) {
  final a = Archive();
  dosyalar.forEach((ad, v) => a.addFile(ArchiveFile(ad, v.length, v)));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

Future<String> _oku(Uint8List v, String _) async => utf8.decode(v);
Future<void> _yazma(String _, Uint8List _) async {}

const _kapak =
    'ELEKTRONİK TEBLİGAT\nBarkod No: 123\nAlıcı: Av. X\n'
    'Gönderilme Tarihi: 10.12.2026 09:00\nOkunma Tarihi: 28.12.2026 14:00\n';
const _karar =
    'Esas No: 2026/123\nTebliğinden itibaren 2 hafta içinde cevap '
    'dilekçesi sunması ihtar olunur.';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('kaydetme ve okunma tarihi değil, ulaşma tarihi alınır', () {
    for (final m in [
      'Kaydetme Tarihi: 28.12.2026 10:00 · Gönderim Tarihi: 10.12.2026 09:00',
      'Okunma Tarihi: 28.12.2026 · Ulaşma Tarihi: 10.12.2026',
      'Tebliğ Edilmiş Sayılma Tarihi: 15.12.2026 · İndirme: 28.12.2026',
      'İş Mahkemesi 05.11.2026 tarihli karar 10.12.2026 09:00',
      'Bilirkişi raporu 10.12.2026 09:00 Okundu 28.12.2026 10:00',
      'Gerekçeli karar 10.12.2026',
    ]) {
      final t = uetsTarihiBul(m, simdi: _simdi)!;
      expect(t.ulasma, DateTime(2026, 12, 10), reason: m);
      expect(t.belirsiz, isFalse, reason: m);
    }
  });

  test('etiketsiz birden çok tarih belirsiz sayılır, ilki alınır', () {
    final t = uetsTarihiBul(
      'X Mahkemesi 28.12.2026 11:00 10.12.2026 09:00',
      simdi: _simdi,
    )!;
    expect(t.ulasma, DateTime(2026, 12, 10));
    expect(t.belirsiz, isTrue);
  });

  test('yalnız okunma tarihi varsa tarih uydurulmaz', () {
    expect(uetsTarihiBul('Okunma Tarihi: 28.12.2026', simdi: _simdi), isNull);
  });

  test('mahkeme evrakındaki eski tebliğ tarihi kullanılmaz', () {
    final a = tebligatAnaliz(
      'Gerekçeli kararın tebliğ tarihi: 01.02.2026 $_karar',
      const [],
    );
    expect(a.ulasma, isNull);
  });

  test('servis kaydı: gönderim günü Türkiye saatiyle, okundu bilgisi', () {
    final gece = DateTime.utc(2026, 12, 9, 22).millisecondsSinceEpoch;
    final l = uetsMesajlari({
      'data': [
        {
          'id': 'm1',
          'subject': 'İstanbul 5. Asliye Hukuk Mahkemesi 2026/123',
          'sentAt': gece,
          'readAt': DateTime.utc(2026, 12, 28).millisecondsSinceEpoch,
        },
        {
          'id': 'm2',
          'subject': 'Ankara 2. İş Mahkemesi 2025/77',
          'sentAt': gece,
          'readAt': null,
        },
      ],
    }, simdi: _simdi);
    expect(l.map((m) => m.ulasma).toSet(), {DateTime(2026, 12, 10)});
    expect(l.map((m) => m.okundu), [true, false]);
    expect(
      satirinMesaji('Ankara 2. İş Mahkemesi 2025/77 10.12.2026 01:00', l)?.id,
      'm2',
    );
    // Aynı görünen iki tebligat varsa hiçbiri seçilmez
    expect(
      satirinMesaji('Ankara 2. İş Mahkemesi 2025/77', [
        l[1],
        UetsMesaj('m3', l[1].metin, DateTime(2026, 12, 20), false),
      ]),
      isNull,
    );
  });

  test('UETS paketi açılır; tarih kapaktan, süre ekten okunur', () async {
    final depo = Depo();
    final t = TebligatToplayici(depo, yaz: _yazma, metinOku: _oku);
    await t.belgeGeldi(
      _eyp({'Ekler/karar.pdf': _pdf(_karar), 'UstYazi/ust.pdf': _pdf(_kapak)}),
      'paket.eyp',
    );
    expect(depo.belgeler.length, 2);
    final i = depo.isler.single;
    expect(i.uetsTarihi, DateTime(2026, 12, 10));
    expect(i.tebligTarihi, DateTime(2026, 12, 15));
    expect(i.sonGun, DateTime(2026, 12, 29));
    expect(i.tarihNotu, isNull);
  });

  test('tarih bulunamazsa bugün yazılmaz, sonradan düzelir', () async {
    final depo = Depo();
    final t = TebligatToplayici(depo, yaz: _yazma, metinOku: _oku);
    await t.belgeGeldi(_pdf(_karar), 'karar.pdf');
    final i = depo.isler.single;
    expect(i.uetsTarihi, isNull);
    expect(i.tebligTarihi, isNull);
    expect(i.tarihNotu, isNotNull);

    // Aynı belge, bu kez UETS'nin verdiği tarihle yeniden çekilir
    final t2 = TebligatToplayici(depo, yaz: _yazma, metinOku: _oku)
      ..yeniGrup()
      ..servisTarihi = DateTime(2026, 12, 10);
    await t2.belgeGeldi(_pdf(_karar), 'karar.pdf');
    expect(depo.isler.single.sonGun, DateTime(2026, 12, 29));
    expect(depo.isler.single.tarihNotu, isNull);
    expect(depo.belgeler.length, 1);
  });

  group('eski kayıtlar', () {
    (Depo, Is) kur(Uint8List _, {DateTime? son}) {
      final depo = Depo();
      final gun = DateTime(2026, 12, 28);
      final i = Is(
        id: 'i1',
        baslik: 'Cevap dilekçesi',
        uetsTarihi: gun,
        tebligTarihi: uetsTeblig(gun),
        sureMiktar: 2,
        sureBirim: 'hafta',
        sonGun: son ?? sureHesapla(uetsTeblig(gun), 2, 'hafta').sonGun,
        kaynak: 'uets',
      );
      depo.isler.add(i);
      depo.belgeler.add(
        Belge(
          id: 'b1',
          dosyaId: '',
          ad: 'x',
          tur: 'Tebligat',
          tarih: gun,
          dosyaAdi: 'b1.udf',
          tebligatGrubu: 'g',
          isId: 'i1',
        ),
      );
      return (depo, i);
    }

    Future<int> onar(Depo d, Uint8List v) => eskiTebligatlariOnar(
      d,
      oku: (_) async => v,
      metin: _oku,
      yaz: _yazma,
      sil: (_) async {},
    );

    test('saklanan paketten düzeltilir ve avukata bildirilir', () async {
      final v = _eyp({
        'UstYazi/u.pdf': _pdf(_kapak),
        'Ekler/k.pdf': _pdf(_karar),
      });
      final (d, i) = kur(v);
      expect(await onar(d, v), 1);
      expect(i.uetsTarihi, DateTime(2026, 12, 10));
      expect(i.sonGun, DateTime(2026, 12, 29));
      expect(i.tarihNotu, contains('düzeltildi'));
      expect(d.belgeler.map((b) => b.id), isNot(contains('b1')));
      expect(d.belgeler.length, 2);
      expect(await onar(d, v), 0); // ikinci kez işlenmez
    });

    test('avukatın değiştirdiği son gün korunur', () async {
      final v = _pdf(_kapak);
      final (d, i) = kur(v, son: DateTime(2026, 12, 25));
      await onar(d, v);
      expect(i.sonGun, DateTime(2026, 12, 25));
      expect(i.tarihNotu, isNotNull);
    });

    test('doğrulanamayan kayıt işaretlenir, tarihi değişmez', () async {
      final v = _pdf(_karar);
      final (d, i) = kur(v);
      expect(await onar(d, v), 1);
      expect(i.uetsTarihi, DateTime(2026, 12, 28));
      expect(i.tarihNotu, isNotNull);
      final k = Is.fromJson(i.toJson());
      expect(k.tarihNotu, i.tarihNotu);
    });
  });

  test('liste satırındaki belirsizlik taşınır', () {
    final l = uetsCozumle('İş Mahkemesi 2025/7 01.12.2026 03.12.2026', []);
    expect(l.single.belirsiz, isTrue);
  });
}
