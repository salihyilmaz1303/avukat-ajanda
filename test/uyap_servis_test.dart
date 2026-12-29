import 'dart:convert';
import 'dart:typed_data';

import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/uyap.dart';
import 'package:avukat_takip/uyap_evrak.dart';
import 'package:avukat_takip/uyap_servis.dart';
import 'package:flutter_test/flutter_test.dart';

UyapYanit _j(Object? v) => UyapYanit(200, 'application/json', jsonEncode(v));

UyapServisi _servis(UyapIstek f, {bool Function()? iptal}) => UyapServisi(
  f,
  iptal: iptal ?? () => false,
  beklemeler: const [Duration.zero, Duration.zero],
  belgeArasi: Duration.zero,
);

Map _dosya(int n, {String tur = 'Esas'}) => {
  'dosyaId': 'id$n',
  'dosyaNo': '2026/$n',
  'birimAdi': 'İzmir 6. Asliye Ticaret Mahkemesi',
  'dosyaTur': tur,
};

void main() {
  test('sayfa kısa gelse de toplama ulaşana kadar okunur', () async {
    // Portal 500 istense de 100'er veriyor; 2. sayfa bir kez hata veriyor
    var hata = true;
    final eksik = <String>[];
    final l = await _servis((yol, g) async {
      if (yol.contains('yargiBirimleri')) {
        return _j(
          g!['yargiTuru'] == '1'
              ? [
                  {'tablo': '0902', 'kod': 'Asliye Ticaret Mahkemesi'},
                ]
              : [],
        );
      }
      if (g!['dosyaDurumKod'] == 1) return _j([[], 0]);
      final s = g['pageNumber'] as int;
      if (s == 2 && hata) {
        hata = false;
        return _j({'errorCode': 'PRTL', 'error': 'yoğun'});
      }
      return _j([
        [
          for (var i = (s - 1) * 100; i < s * 100 && i < 250; i++)
            _dosya(i + 1),
        ],
        250,
      ]);
    }).dosyalar(ilerleme: (_) {}, geldi: (_) {}, eksik: eksik);
    expect(l.length, 250);
    expect(eksik, isEmpty);
  });

  test('alınamayan bölüm eksik olarak bildirilir', () async {
    final eksik = <String>[];
    final l = await _servis((yol, g) async {
      if (yol.contains('yargiBirimleri')) {
        if (g!['yargiTuru'] == '0') return const UyapYanit(500, '', '');
        return _j(
          g['yargiTuru'] == '1'
              ? [
                  {'tablo': 'a', 'kod': 'Asliye'},
                ]
              : [],
        );
      }
      return g!['dosyaDurumKod'] == 0
          ? _j([
              [_dosya(1)],
              3,
            ])
          : _j([[], 0]);
    }).dosyalar(ilerleme: (_) {}, geldi: (_) {}, eksik: eksik);
    expect(l.length, 1);
    expect(eksik, ['Hukuk · Asliye açık', 'Ceza (tümü)']);
  });

  test('oturum kapalıysa ve doğrulama istenirse durur', () async {
    for (final y in const [
      UyapYanit(200, 'text/html', '<a href="/giris">Giriş</a>'),
      UyapYanit(403, 'text/html', '<div class="cf-turnstile">'),
    ]) {
      await expectLater(
        _servis((_, _) async => y).evraklar('x'),
        throwsA(isA<UyapHata>().having((e) => e.durdur, 'durdur', isTrue)),
      );
    }
  });

  test('evrak listesi: gruplar, ekler, sayfalar, son 20 tekrarı', () async {
    Map e(String id, String no) => {
      'evrakId': id,
      'tur': 'Dilekçe',
      'birimEvrakNo': no,
      'onaylandigiTarih': '05.03.2026 14:20',
    };
    final l = await _servis((yol, g) async {
      if (yol.contains('PageTotal')) return _j(2);
      return _j(
        g!['pageNumber'] == 1
            ? {
                'tumEvraklar': {
                  '2026/1(Esas)': [
                    {
                      ...e('a', '1'),
                      'ekEvrakListesi': [
                        {'evrakId': 'b'},
                        {'evrakId': 'c'},
                      ],
                    },
                  ],
                },
                'son20Evrak': [e('a-yeni', '1')],
              }
            : {
                'tumEvraklar': {
                  'x': [e('d', '2')],
                },
              },
      );
    }).evraklar('x');
    expect(l.map((x) => x.evrakId), ['a', 'b', 'c', 'd']);
    expect(l.first.tarih, DateTime(2026, 3, 5, 14, 20));
    expect(l.map((x) => x.kaynakNo).toSet().length, 4);
  });

  test('evrak bir kez kaydedilir, tanınmayan içerik eksik sayılır', () async {
    final depo = Depo();
    final t = EvrakToplayici(depo, yaz: (_, _) async {});
    final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4${' ' * 300}'));
    expect(await t.kaydet('d', pdf, ad: 'Karar', kaynakNo: 'k1'), 1);
    expect(t.varMi('d', 'k1'), isTrue);
    expect(await t.kaydet('d', pdf, ad: 'Karar', kaynakNo: 'k1'), 0);
    expect(depo.belgeler.length, 1);
    final bozuk = Uint8List.fromList(List.filled(300, 7));
    expect(await t.kaydet('d', bozuk, ad: 'x', kaynakNo: 'k2'), isNull);
    expect(t.varMi('d', 'k2'), isFalse);
  });

  test('aynı esas no, başka mahkeme ya da tür ayrı dosyadır', () {
    final depo = Depo();
    UyapKayit k(String m, String tur) => UyapKayit(
      dosyaId: 'x',
      no: '2025/77',
      mahkeme: m,
      dosyaTuru: tur,
      yargi: 1,
    );
    expect(uyapDosyasiKaydet(depo, k('Ankara 2. İş Mahkemesi', '')).yeni, true);
    expect(uyapDosyasiKaydet(depo, k('İzmir 4. İş Mahkemesi', '')).yeni, true);
    expect(
      uyapDosyasiKaydet(depo, k('İzmir 4. İş Mahkemesi', 'Değişik İş')).yeni,
      true,
    );
    expect(uyapDosyasiKaydet(depo, k('İzmir 4. İş Mahkemesi', '')).yeni, false);
    expect(depo.dosyalar.length, 3);
    // Elle, "Mahkemesi" yazılmadan girilmiş dosya eşleşir
    expect(
      dosyaEslestir('2025/77', 'İzmir 4. İş Mahkemesi', [
        Dosya(id: 'e', esasNo: '2025/77', mahkeme: 'İzmir 4. İş'),
      ])?.id,
      'e',
    );
  });

  test('duruşmalar 30 günlük dilimlerle okunur', () async {
    final araliklar = <String>[];
    final l = await _servis((_, g) async {
      araliklar.add('${g!['baslangicTarihi']}-${g['bitisTarihi']}');
      return _j(
        araliklar.length == 1
            ? [
                {
                  'tarihSaat': '12.01.2027 10:30',
                  'dosyaNo': '2026/12 - Esas',
                  'yerelBirimAd': 'İzmir 4. İş Mahkemesi',
                },
              ]
            : [],
      );
    }).durusmalar(gun: 60, simdi: DateTime(2026, 12, 29), eksik: []);
    expect(araliklar, ['29.12.2026-27.1.2027', '28.1.2027-26.2.2027']);
    expect(l.single.tarih, DateTime(2027, 1, 12, 10, 30));
    expect(l.single.no, '2026/12');
  });
}
