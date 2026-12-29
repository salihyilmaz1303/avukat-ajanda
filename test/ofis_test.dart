import 'dart:convert';
import 'dart:typed_data';

import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/ofis/alan.dart';
import 'package:avukat_takip/ofis/calisan.dart';
import 'package:avukat_takip/ofis/merkez.dart';
import 'package:avukat_takip/ofis/veri.dart';
import 'package:avukat_takip/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Kutu implements BelgeKutusu {
  final m = <String, Uint8List>{};
  @override
  Future<Uint8List?> oku(String ad) async => m[ad];
  @override
  Future<void> yaz(String ad, Uint8List v) async => m[ad] = v;
}

const patron = 'patron@x', bora = 'bora@x', can = 'can@x';

Dosya dosya(String id, {String esas = '2026/1', List<String>? kisi}) => Dosya(
  id: id,
  esasNo: esas,
  mahkeme: 'İstanbul 1. İş Mahkemesi',
  muvekkilIds: kisi,
);
Is tebligat(String id, String? d) => Is(
  id: id,
  baslik: 'Karar tebliği $id',
  dosyaId: d,
  uetsTarihi: DateTime(2026, 12, 20),
  tebligTarihi: DateTime(2026, 12, 25),
  sureMiktar: 2,
  sureBirim: 'hafta',
  sonGun: DateTime(2027, 1, 8),
);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  late BellekDrive d;
  late Merkez m;
  late Uye ub, uc;
  late Calisan b, c;
  late _Kutu mk, bk;

  Future<Calisan> calisan(
    Uye u, {
    String anahtar = '',
    BelgeKutusu? kutu,
  }) async {
    final x = Calisan(
      depo: Depo(),
      alan: d.hesap(u.eposta),
      anahtar: 'c$anahtar${u.id}',
      kutu: Davet.oku('Merhaba ${Davet.kod('Ofis', u)} kodu')!,
      belgeler: kutu ?? _Kutu(),
    );
    await x.yukle();
    await x.dongu();
    return x;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    d = BellekDrive(patron);
    mk = _Kutu();
    bk = _Kutu();
    m = Merkez(depo: Depo(), alan: d.hesap(patron), anahtar: 'm', belgeler: mk);
    await m.yukle();
    await m.kur('Ofis');
    ub = await m.uyeEkle('Bora', bora);
    uc = await m.uyeEkle('Can', can);
    m.depo.kisiKaydet(Kisi(id: 'k1', ad: 'Gizli Müvekkil'));
    m.depo.dosyaKaydet(
      dosya('d1', kisi: ['k1'])
        ..ucret = 50000
        ..taksitler = [Taksit(tutar: 1, vade: DateTime(2027))],
    );
    m.depo.notKaydet(
      Not(id: 'n1', dosyaId: 'd1', tarih: DateTime(2026), metin: 'gizli not'),
    );
    m.depo.tahsilatKaydet(
      Tahsilat(id: 't1', dosyaId: 'd1', tutar: 5, tarih: DateTime(2026)),
    );
    await m.dongu();
    b = await calisan(ub, kutu: bk);
    c = await calisan(uc);
  });

  /// Çalışan gönderir, merkez işler, çalışan sonucu alır.
  Future<void> tur(Calisan x) async {
    await x.dongu();
    await m.dongu();
    await x.dongu();
  }

  test('atanmayan dosya çalışanın kutusuna hiç yazılmaz', () async {
    expect(b.depo.dosyalar, isEmpty);
    final ham = utf8.decode(await d.hesap(bora).oku(ub.gelen));
    expect(ham, isNot(contains('Gizli')));
    expect(ham, isNot(contains('gizli')));
    expect(ham, isNot(contains('"d1"')));
  });

  test('çalışan ana veriyi ve başkasının kutusunu okuyamaz', () async {
    for (final id in [m.anaId!, uc.gelen, uc.giden, uc.paket]) {
      await expectLater(d.hesap(bora).oku(id), throwsA(isA<ErisimYok>()));
    }
    await expectLater(
      d.hesap(bora).yaz(ub.gelen, Uint8List(0)),
      throwsA(isA<ErisimYok>()),
    );
  });

  test('atanan dosya bağlı kayıtlarıyla görünür, ücret görünmez', () async {
    await m.islem((k) => k.ata('d1', ub.id));
    await m.dongu();
    await b.dongu();
    expect(b.depo.dosyalar.single.ucret, isNull);
    expect(b.depo.dosyalar.single.taksitler, isEmpty);
    expect(b.depo.tahsilatlar, isEmpty);
    expect(b.depo.kisiler.single.ad, 'Gizli Müvekkil');
    expect(b.depo.notlar.single.metin, 'gizli not');
    expect(b.bekleyen, 0, reason: 'açmak değişiklik üretmemeli');
    final ham = utf8.decode(await d.hesap(bora).oku(ub.gelen));
    expect(ham, isNot(contains('50000')));
    // Çalışan dosyayı düzenleyince yöneticideki ücret korunur
    b.depo.dosyalar.single.konu = 'İşe iade';
    b.depo.degisti();
    await tur(b);
    expect(m.depo.dosya('d1')!.konu, 'İşe iade');
    expect(m.depo.dosya('d1')!.ucret, 50000);
  });

  test('çalışanın tebligatı yöneticiye düşer; yeni kişiye atanınca ikisi de '
      'görür', () async {
    b.depo.dosyaKaydet(dosya('d2', esas: '2026/2'));
    b.depo.isKaydet(tebligat('i1', 'd2'));
    bk.m['p1.pdf'] = Uint8List.fromList([1, 2, 3]);
    b.depo.belgeKaydet(
      Belge(
        id: 'b1',
        dosyaId: 'd2',
        ad: 'Tebligat',
        tur: 'Tebligat',
        tarih: DateTime(2026),
        dosyaAdi: 'p1.pdf',
        tebligatGrubu: 'g',
        isId: 'i1',
      ),
    );
    await tur(b);
    expect(b.bekleyen, 0);
    expect(m.depo.isler.single.sonGun, DateTime(2027, 1, 8));
    expect(
      m.ofis.bildirimler.where(
        (x) => x.alici == yoneticiKimligi && x.tur == 'tebligat',
      ),
      hasLength(1),
    );
    expect(mk.m['p1.pdf'], [1, 2, 3]);
    final uzak = m.depo.belgeler.single.uzakId!;
    expect(b.depo.belgeler.single.uzakId, uzak);
    expect(await d.hesap(bora).oku(uzak), [1, 2, 3]);
    await c.dongu();
    expect(c.depo.dosyalar, isEmpty);
    await expectLater(d.hesap(can).oku(uzak), throwsA(isA<ErisimYok>()));

    await m.islem((k) => k.tebligatKarari('i1', uc.id));
    await m.dongu();
    await b.dongu();
    await c.dongu();
    for (final x in [b, c]) {
      expect(x.depo.dosyalar.single.id, 'd2');
      expect(x.depo.isler.single.id, 'i1');
    }
    expect(await d.hesap(can).oku(uzak), [1, 2, 3]);
    expect(c.ofis.bildirimler.single.metin, contains('tebligat atandı'));

    // Atama kalkınca hem kutudan hem belge klasöründen erişim biter
    await m.islem((k) => k.atamaKaldir('d2', ub.id));
    await m.dongu();
    await b.dongu();
    expect(b.depo.dosyalar, isEmpty);
    expect(b.depo.isler, isEmpty);
    await expectLater(d.hesap(bora).oku(uzak), throwsA(isA<ErisimYok>()));
  });

  test('dosyasız tebligat atanamaz', () async {
    b.depo.isKaydet(tebligat('i2', null));
    await tur(b);
    expect(
      () => m.islem((k) => k.tebligatKarari('i2', uc.id)),
      throwsStateError,
    );
  });

  group('kurcalanmış istemci', () {
    Future<List<Harita>> gonder(List<Degisiklik> l) async {
      await d
          .hesap(bora)
          .yaz(
            ub.giden,
            jsonBayt({
              'cihazlar': {
                'x': [for (final e in l) e.toJson()],
              },
            }),
          );
      await m.dongu();
      return m.ofis.islenenler.single.redler;
    }

    test('atanmayan dosyaya yazamaz, kaydı ezemez, silemez', () async {
      final r = await gonder([
        Degisiklik(
          1,
          'notlar',
          'n9',
          'ekle',
          alanlar: {'dosyaId': 'd1', 'tarih': '2026-01-01', 'metin': 'x'},
        ),
        Degisiklik(2, 'notlar', 'n1', 'degistir', alanlar: {'dosyaId': ''}),
        Degisiklik(3, 'dosyalar', 'd1', 'sil'),
        Degisiklik(4, 'tahsilatlar', 't1', 'sil'),
        Degisiklik(5, 'uyeler', ub.id, 'ekle'),
        Degisiklik(
          6,
          'dosyalar',
          'd9',
          'ekle',
          alanlar: {
            'muvekkilIds': ['k1'],
          },
        ),
        Degisiklik(7, 'isler', 'i9', 'ekle', alanlar: {'sonGun': 'bozuk'}),
        Degisiklik(
          8,
          'belgeler',
          'b9',
          'ekle',
          alanlar: {
            'dosyaId': '',
            'tarih': '2026-01-01',
            'dosyaAdi': '../../kotu.exe',
          },
        ),
      ]);
      expect(r, hasLength(8));
      expect(m.depo.notlar.single.metin, 'gizli not');
      expect(m.depo.dosyalar.single.id, 'd1');
      expect(m.depo.tahsilatlar, hasLength(1));
      expect(m.depo.isler, isEmpty);
      expect(m.depo.belgeler, isEmpty);
    });

    test('ücret yazamaz, atanan işi onaylayamaz', () async {
      await m.islem(
        (k) => k.gorevKaydet(
          Gorev(id: 'g1', baslik: 'Dilekçe', atanan: ub.id, dosyaId: 'd1'),
        ),
      );
      final r = await gonder([
        Degisiklik(1, 'dosyalar', 'd1', 'degistir', alanlar: {'ucret': 1}),
        Degisiklik(
          2,
          'gorev',
          'g1',
          'degistir',
          alanlar: {'durum': 'tamamlandi'},
        ),
      ]);
      expect(m.depo.dosyalar.single.ucret, 50000);
      expect(m.ofis.gorevler.single.durum, GorevDurumu.yeni);
      expect(r.single['mesaj'], contains('yalnız yönetici'));
    });

    test('bozuk kutu eşitlemeyi durdurmaz', () async {
      await d.hesap(bora).yaz(ub.giden, Uint8List.fromList([1, 2, 3]));
      await d.hesap(bora).yaz(ub.paket, Uint8List.fromList([1, 2, 3]));
      await m.dongu();
      expect(m.depo.dosyalar, hasLength(1));
    });
  });

  test('iş atama, kontrole gönderme ve onay', () async {
    await m.islem(
      (k) => k.gorevKaydet(
        Gorev(
          id: 'g1',
          baslik: 'Dava dilekçesi yaz',
          atanan: ub.id,
          dosyaId: 'd1',
        ),
      ),
    );
    await m.dongu();
    await b.dongu();
    await c.dongu();
    expect(c.ofis.gorevler, isEmpty);
    expect(b.depo.dosyalar.single.id, 'd1');
    await b.gorevDurumu(
      b.ofis.gorevler.single,
      GorevDurumu.kontrolde,
      'Taslak hazır',
    );
    await tur(b);
    expect(m.ofis.gorevler.single.durum, GorevDurumu.kontrolde);
    expect(m.ofis.gorevler.single.yanit, 'Taslak hazır');
    await m.islem(
      (k) => k.gorevDurumu(m.ofis.gorevler.single, GorevDurumu.tamamlandi),
    );
    await m.dongu();
    await b.dongu();
    expect(b.ofis.gorevler.single.bitti, isTrue);
  });

  test('ikisi aynı kaydın farklı alanını değiştirirse ikisi de kalır; aynı '
      'alanda yönetici kazanır', () async {
    b.depo.dosyaKaydet(dosya('d2', esas: '2026/2'));
    b.depo.isKaydet(tebligat('i1', 'd2'));
    await tur(b);
    final redler = <String>[];
    b.red = redler.add;
    m.depo.isler.single
      ..kesin = true
      ..sonGun = DateTime(2027, 1, 5);
    m.depo.degisti();
    b.depo.isler.single
      ..baslik = 'İstinaf'
      ..sonGun = DateTime(2027, 1, 20);
    b.depo.degisti();
    await tur(b);
    for (final x in [m.depo, b.depo]) {
      expect(x.isler.single.kesin, isTrue);
      expect(x.isler.single.baslik, 'İstinaf');
      expect(x.isler.single.sonGun, DateTime(2027, 1, 5));
    }
    expect(redler.single, contains('korundu'));
  });

  test('yönetici kapalıyken yapılanlar kaybolmaz', () async {
    b.depo.dosyaKaydet(dosya('d2'));
    await b.dongu();
    b.depo.isKaydet(tebligat('i1', 'd2'));
    await b.dongu();
    expect(b.bekleyen, 2);
    // Uygulama kapanıp açılsa da
    final b2 = Calisan(
      depo: Depo()..jsondanYukle(b.depo.jsonMetni(), kaydet: false),
      alan: d.hesap(bora),
      anahtar: b.anahtar,
      kutu: b.kutu,
    );
    await b2.yukle();
    expect(b2.bekleyen, 2);
    await tur(b2);
    expect(b2.bekleyen, 0);
    expect(m.depo.isler, hasLength(1));
    expect(b2.depo.isler, hasLength(1));
  });

  test('erişimi kapatılan çalışan', () async {
    await m.islem((k) => k.ata('d1', ub.id));
    await m.dongu();
    await b.dongu();
    b.depo.dosyalar.single.konu = 'son anda';
    b.depo.degisti();
    await m.uyeKapat(ub);
    await expectLater(b.dongu(), throwsA(isA<ErisimKapatildi>()));
    expect(utf8.decode(await d.hesap(bora).oku(ub.gelen)), '{"kapali":true}');
    await expectLater(d.hesap(bora).oku(ub.giden), throwsA(isA<ErisimYok>()));
    final n = await m.islem((k) => k.devret(ub.id, uc.id));
    expect(n, 1);
    await m.dongu();
    await c.dongu();
    expect(c.depo.dosyalar.single.id, 'd1');
  });

  test('yöneticinin ikinci cihazı aynı ofise bağlanır; ezilen yazma '
      'kaybolmaz', () async {
    final m2 = Merkez(
      depo: Depo(),
      alan: d.hesap(patron),
      anahtar: 'm2',
      belgeler: _Kutu(),
    );
    await m2.yukle();
    await m2.kur('Başka ad');
    expect(m2.ofis.ad, 'Ofis');
    expect(m2.depo.dosyalar.single.id, 'd1');
    // m yazar, ama aynı anda yazan eski içerik onu ezer
    final eski = await d.hesap(patron).oku(m.anaId!);
    m.depo.dosyaKaydet(dosya('d5', esas: '2026/5'));
    await m.dongu();
    await d.hesap(patron).yaz(m.anaId!, eski);
    await m.dongu();
    await m2.dongu();
    expect(m.depo.dosya('d5'), isNotNull);
    expect(m2.depo.dosya('d5'), isNotNull);
    // İkinci cihazda silinen, birincide de silinir
    m2.depo.dosyaSil('d5');
    await m2.dongu();
    await m.dongu();
    expect(m.depo.dosya('d5'), isNull);
  });

  test('çalışanın iki cihazı', () async {
    final b2 = await calisan(ub, anahtar: 'tel');
    b.depo.dosyaKaydet(dosya('d2'));
    b2.depo.dosyaKaydet(dosya('d3', esas: '2026/3'));
    await b.dongu();
    await b2.dongu();
    await m.dongu();
    await b.dongu();
    await b2.dongu();
    for (final x in [b, b2]) {
      expect(x.depo.dosyalar.map((e) => e.id).toSet(), {'d2', 'd3'});
      expect(x.bekleyen, 0);
    }
  });
}
