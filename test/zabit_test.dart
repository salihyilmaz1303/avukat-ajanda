import 'package:flutter_test/flutter_test.dart';
import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/zabit.dart';
import 'package:avukat_takip/zabit_isle.dart';
import 'package:shared_preferences/shared_preferences.dart';

const zabit1 = '''
T.C.
İSTANBUL ANADOLU 5. ASLİYE HUKUK MAHKEMESİ
DURUŞMA TUTANAĞI
ESAS NO : 2026/123 Esas
CELSE NO : 2
DURUŞMA TARİHİ : 15/12/2026
Belli gün ve saatte 2. celse açıldı. Davacı vekili Av. A. geldi. Davalı vekili Av. B. geldi.
Açık yargılamaya devam olundu.
GEREĞİ DÜŞÜNÜLDÜ:
1-Davacı vekiline tanık listesi sunmak üzere 2 haftalık kesin süre verilmesine, aksi halde tanık deliline dayanmaktan vazgeçmiş sayılacağının ihtarına,
2-Davalı vekiline bilirkişi raporuna karşı beyanda bulunmak için iki haftalık süre verilmesine,
3-Davacı tarafa gider avansı olarak 1.500,00 TL'yi bir haftalık kesin süre içerisinde yatırması için süre verilmesine,
4-Tapu Müdürlüğüne müzekkere yazılmasına,
5-Duruşmanın 12/03/2027 günü saat 10:30'a bırakılmasına dair taraf vekillerinin yüzüne karşı okunup anlatıldı. 15/12/2026
Katip 123456 Hakim 654321
''';

const zabit2 = '''
GEREĞİ GÖRÜŞÜLÜP DÜŞÜNÜLDÜ:
1- Taraf vekillerine delillerini bildirmeleri için 2 hafta süre verilmesine,
2- Davacı vekiline ara kararın tebliğinden itibaren 1 haftalık kesin süre içinde keşif avansını yatırması için süre verilmesine,
3- Duruşmanın 02.02.2027 günü saat 09.40'a ertelenmesine
''';

void main() {
  test('zabıt 1: davacı vekili için işler', () {
    final s = zabitCozumle(zabit1, muvekkilSifati: 'Davacı');
    expect(s.maddeler.length, 5);
    expect(s.sonrakiDurusma, DateTime(2027, 3, 12, 10, 30));
    final isler = s.bizeIsler;
    expect(isler.length, 2);
    expect(isler[0].baslik, 'Tanık listesi sunmak');
    expect(isler[0].miktar, 2);
    expect(isler[0].birim, 'hafta');
    expect(isler[0].kesin, true);
    expect(isler[1].miktar, 1);
    expect(isler[1].birim, 'hafta');
    expect(isler[1].baslik.toLowerCase(), contains('avans'));
    expect(s.karsiyaSureler.length, 1);
    expect(
      s.karsiyaSureler.first.baslik,
      'Bilirkişi raporuna karşı beyanda bulunmak',
    );
    expect(s.digerleri.map((m) => m.no), [4]);
  });

  test('zabıt 1: davalı tarafındaysak', () {
    final s = zabitCozumle(zabit1, muvekkilSifati: 'Davalı');
    expect(s.bizeIsler.map((m) => m.no), [2]);
    expect(s.karsiyaSureler.map((m) => m.no), [1, 3]);
  });

  test('zabıt 2: her iki taraf, tebliğden itibaren, nokta saat', () {
    final s = zabitCozumle(zabit2, muvekkilSifati: 'Davacı');
    expect(s.sonrakiDurusma, DateTime(2027, 2, 2, 9, 40));
    final isler = s.bizeIsler;
    expect(isler.length, 2);
    expect(isler[0].taraf, Taraf.herIki);
    expect(isler[0].baslik, 'Delillerini bildirmeleri');
    expect(isler[1].tebligden, true);
    expect(isler[1].kesin, true);
    expect(isler[1].baslik.toLowerCase(), contains('keşif avansını yatırması'));
  });

  test('numarasız ara karar', () {
    final s = zabitCozumle(
      'Gereği düşünüldü: Davacı vekiline dava dilekçesindeki eksikleri tamamlaması için bir haftalık kesin süre verilmesine, duruşmanın 10/01/2027 saat 11:00\'e bırakılmasına',
    );
    expect(s.bizeIsler.length, 1);
    expect(s.sonrakiDurusma, DateTime(2027, 1, 10, 11));
  });

  test('zabıt işleme: işler ve sonraki duruşma takvime kaydedilir', () async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo();
    await depo.yukle();
    final dosya = Dosya(
      id: 'd1',
      mahkeme: 'Anadolu 5. Asliye Hukuk',
      esasNo: '2026/123',
    );
    depo.dosyalar.add(dosya);
    final dur = Durusma(
      id: 'u1',
      dosyaId: 'd1',
      tarih: DateTime(2026, 12, 15, 10),
    );
    depo.durusmalar.add(dur);

    final k = zabitIsle(depo, dosya, zabit1);
    expect(k.durusma?.id, 'u1');
    expect(dur.tamamlandi, true);
    expect(dur.sonuc, contains('tanık listesi'));
    expect(k.eklenenIsler.length, 2);
    final tanik = k.eklenenIsler.first.$2;
    // 15.12.2026 + 2 hafta = 29.12.2026 (Salı)
    expect(tanik.sonGun, DateTime(2026, 12, 29));
    expect(tanik.kesin, true);
    expect(depo.isler.length, 2);
    expect(k.eklenenDurusma?.tarih, DateTime(2027, 3, 12, 10, 30));
    expect(depo.dosyaDurusmalari('d1').length, 2);

    // Aynı zabıt ikinci kez işlenirse çift kayıt olmaz
    final k2 = zabitIsle(depo, dosya, zabit1);
    expect(k2.eklenenIsler, isEmpty);
    expect(k2.eklenenDurusma, isNull);
    expect(depo.isler.length, 2);
    expect(depo.dosyaDurusmalari('d1').length, 2);
  });
}
