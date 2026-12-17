import 'dart:convert';

import 'package:avukat_takip/emsal.dart';
import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/screens/araclar.dart';
import 'package:avukat_takip/screens/emsal_ekrani.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/tarih.dart';
import 'package:avukat_takip/tercihler.dart';
import 'package:avukat_takip/uyap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'tr_TR';
    await initializeDateFormatting('tr_TR');
    Tercihler.ornek.animasyonlar = false;
  });

  group('adli tatil', () {
    test('hukukta 7 Eylül\'e uzar', () {
      final h = sureHesapla(DateTime(2026, 7, 20), 2, 'hafta');
      expect(h.sonGun, DateTime(2026, 9, 7));
      expect(h.uzatma, contains('HMK'));
    });
    test('cezada 3 Eylül\'e uzar', () {
      final h = sureHesapla(DateTime(2026, 7, 20), 2, 'hafta', ceza: true);
      expect(h.sonGun, DateTime(2026, 9, 3));
    });
    test('kapatılınca uzamaz', () {
      final h = sureHesapla(
        DateTime(2026, 7, 20),
        2,
        'hafta',
        adliTatilUzat: false,
      );
      expect(h.sonGun, DateTime(2026, 8, 3));
      expect(h.uzatma, isNull);
    });
  });

  test('emsal sorgusu ve kelimeler', () {
    expect(
      emsalSorgusu('kira "hakkaniyet indirimi" -ceza', hepsi: true),
      '+kira +"hakkaniyet indirimi" -ceza',
    );
    expect(emsalKelimeleri('kira "hakkaniyet indirimi" -ceza'), [
      'kira',
      'hakkaniyet indirimi',
    ]);
    expect(
      htmlMetin('<html><b>T.C.</b><br>YARGITAY<p>Karar &amp; metin</p></html>'),
      'T.C.\nYARGITAY\nKarar & metin',
    );
  });

  test('emsal arama cevabı çözülür', () async {
    final c = MockClient((r) async {
      if (r.url.path.endsWith('aramalist')) {
        final g = jsonDecode(r.body) as Map;
        expect((g["data"] as Map)["arananKelime"], "+kira");
        return http.Response(
          jsonEncode({
            'data': {
              'data': [
                {
                  'id': '123',
                  'daire': '3. Hukuk Dairesi',
                  'esasNo': '2024/1',
                  'kararNo': '2024/2',
                  'kararTarihi': '01.02.2024',
                },
              ],
              'recordsFiltered': 1,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (r.url.path.endsWith('getDokuman')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({'data': '<p>Kira tespit davası ${'x' * 50}</p>'}),
          ),
          200,
        );
      }
      return http.Response(
        '',
        200,
        headers: {'set-cookie': 'JSESSIONID=abc; Path=/'},
      );
    });
    final ist = EmsalIstemci(istemci: c);
    final s = await ist.ara(emsalKaynaklari.first, '+kira');
    expect(s.toplam, 1);
    expect(s.kararlar.single.baslik, contains('3. Hukuk Dairesi'));
    expect(await ist.metin(s.kararlar.single), startsWith('Kira tespit'));
  });

  test('saatli tarihler', () {
    expect(saatliTarihler('Duruşma: 12.03.2027 saat 10:30, 01.01.2027'), [
      DateTime(2027, 3, 12, 10, 30),
    ]);
  });

  Future<Depo> ac(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final depo = Depo();
    await depo.yukle();
    await tester.pumpWidget(AvukatAjanda(depo: depo));
    await tester.tap(find.text('Örnek verilerle dene'));
    await tester.pumpAndSettle();
    return depo;
  }

  testWidgets('takvim dosyası, arama ve aylık özet', (tester) async {
    final depo = await ac(tester);
    final ics = takvimDosyasi(depo);
    expect(ics, contains('BEGIN:VCALENDAR'));
    expect(ics, contains('Duruşma:'));
    final d = depo.dosyalar.first;
    expect(genelArama(depo, d.esasNo).any((s) => s.baslik == d.baslik), isTrue);
    for (final w in const [
      GenelAramaEkrani(),
      AylikOzetEkrani(),
      EmsalEkrani(),
    ]) {
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => w));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(w.runtimeType))).pop();
      await tester.pumpAndSettle();
    }
  });
}
