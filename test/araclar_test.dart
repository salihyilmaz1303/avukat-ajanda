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

  test('Yargıtay yeni servis: arama ve karar metni', () async {
    final c = MockClient((r) async {
      expect(r.url.host, 'karararama-services.yargitay.gov.tr');
      if (r.url.path == '/api/kararlar') {
        expect(r.url.queryParameters['page'], '0');
        expect(r.url.queryParameters['searchText'], '+delil +karartma');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'content': [
                {
                  'id': '839e50e5-fd65-4d3b-83b7-3dc1962b5c5b',
                  'dosyaYil': 2025,
                  'dosyaSira': 3457,
                  'kararYil': 2025,
                  'kararSira': 8481,
                  'kararTarihi': '2025-05-07',
                  'daireAdi': '4. Ceza Dairesi',
                  'snippet': 'delilleri <em>karartma</em> ihtimali',
                },
              ],
              'totalElements': 779565,
              'number': 0,
            }),
          ),
          200,
        );
      }
      expect(
        r.url.path,
        '/api/kararlar/karar/839e50e5-fd65-4d3b-83b7-3dc1962b5c5b',
      );
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'id': '839e50e5-fd65-4d3b-83b7-3dc1962b5c5b',
            'kvtcontent':
                '<html><body><b>4. Ceza Dairesi</b><br>Delil karartma ${'x' * 50}</body></html>',
          }),
        ),
        200,
      );
    });
    final ist = EmsalIstemci(istemci: c);
    final s = await ist.ara(emsalKaynaklari.first, '+delil +karartma');
    expect(s.toplam, 779565);
    final k = s.kararlar.single;
    expect(
      k.baslik,
      'Yargıtay 4. Ceza Dairesi · E. 2025/3457 K. 2025/8481 · 07.05.2025',
    );
    expect(k.ozet, 'delilleri karartma ihtimali');
    expect(await ist.metin(k), contains('Delil karartma'));
  });

  test('Danıştay / UYAP Emsal (bedesten): arama ve karar metni', () async {
    final c = MockClient((r) async {
      expect(r.url.host, 'bedesten.adalet.gov.tr');
      expect(r.headers['AdaletCurrentPath'], '/');
      final g = jsonDecode(r.body) as Map;
      if (r.url.path.endsWith('getEmsalKarar')) {
        final d = g['data'] as Map;
        expect(d['itemTypeList'], ['DANISTAYKARAR']);
        expect(d['andKelimeler'], ['tazminat', 'idari']);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'data': {
                'emsalKararList': [
                  {
                    'documentId': '17540000',
                    'birimAdi': '6. Daire',
                    'esasNo': '1981/2740',
                    'kararNo': '1984/1712',
                    'kararTarihiStr': '06.04.1984',
                  },
                ],
                'total': 35106,
              },
            }),
          ),
          200,
        );
      }
      expect(r.url.path, '/emsal-karar/getDocContent');
      expect((g['data'] as Map)['documentId'], '17540000');
      final html =
          '<html><body><p>6. Daire 1981/2740 E. tazminat ${'y' * 50}</p></body></html>';
      return http.Response(
        jsonEncode({
          'data': {
            'content': base64.encode(utf8.encode(html)),
            'mimeType': 'text/html',
          },
        }),
        200,
      );
    });
    final ist = EmsalIstemci(istemci: c);
    final s = await ist.ara(emsalKaynaklari[2], '+tazminat +idari');
    expect(s.toplam, 35106);
    expect(s.kararlar.single.baslik, contains('Danıştay 6. Daire'));
    expect(
      await ist.metin(s.kararlar.single),
      startsWith('6. Daire 1981/2740'),
    );
    // UYAP Emsal: istinaf/yerel hukuk türleri, "herhangi biri"
    final (_, govde) = EmsalIstemci.aramaIstegi(
      emsalKaynaklari[1],
      'kira tespiti',
    );
    final d = (jsonDecode(govde!) as Map)['data'] as Map;
    expect(d['itemTypeList'], contains('ISTINAFHUKUK'));
    expect(d['orKelimeler'], ['kira', 'tespiti']);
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
