import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/tarih.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'tr_TR';
    await initializeDateFormatting('tr_TR');
  });

  group('Süre hesabı', () {
    test('hafta sonuna denk gelen son gün pazartesiye kayar', () {
      // 2026-12-01 Salı + 4 gün = 5 Aralık Cumartesi -> 7 Aralık Pazartesi
      final h = sureHesapla(DateTime(2026, 12, 1), 4, 'gün');
      expect(h.sonGun, DateTime(2026, 12, 7));
      expect(h.kaydirildi, isTrue);
    });
    test('resmi tatil atlanır', () {
      // 22 Ekim 2026 Perşembe + 1 hafta = 29 Ekim (Cumhuriyet Bayramı) -> 30 Ekim
      final h = sureHesapla(DateTime(2026, 10, 22), 1, 'hafta');
      expect(h.sonGun, DateTime(2026, 10, 30));
    });
    test('ay ekleme ay sonunu taşmaz', () {
      final h = sureHesapla(DateTime(2027, 1, 31), 1, 'ay');
      expect(h.hamSonGun, DateTime(2027, 2, 28));
      expect(h.sonGun, DateTime(2027, 3, 1)); // 28 Şubat 2027 Pazar
    });
    test('adli tatil uyarısı', () {
      final h = sureHesapla(DateTime(2026, 7, 20), 2, 'hafta');
      expect(h.adliTatil, isTrue);
    });
  });

  test('yedek alma ve geri yükleme veriyi korur', () async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo();
    await depo.yukle();
    depo.ornekVeriYukle();
    final json = depo.jsonMetni();
    final ikinci = Depo();
    await ikinci.yukle();
    ikinci.jsondanYukle(json);
    expect(ikinci.dosyalar.length, depo.dosyalar.length);
    expect(ikinci.durusmalar.length, depo.durusmalar.length);
    expect(ikinci.kisiler.first.ad, depo.kisiler.first.ad);
  });

  Future<void> ac(WidgetTester tester, Size boyut) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final depo = Depo();
    await depo.yukle();
    await tester.pumpWidget(AvukatAjanda(depo: depo));
    await tester.tap(find.text('Örnek verilerle dene'));
    await tester.pumpAndSettle();
  }

  for (final boyut in [const Size(400, 850), const Size(1280, 800)]) {
    testWidgets('tüm ekranlar açılır ($boyut)', (tester) async {
      await ac(tester, boyut);
      expect(find.text('Sonuç girilmedi'), findsOneWidget);
      for (final ad in ['Takvim', 'Dosyalar', 'Yapılacaklar']) {
        await tester.tap(find.text(ad).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Dosyalar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2026/412 E.').first);
      await tester.pumpAndSettle();
      expect(find.text('Genel'), findsOneWidget);
      for (final t in ['Duruşmalar', 'Süreler', 'Notlar', 'Kişiler']) {
        await tester.tap(find.textContaining(t).last);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sonuç gir yeni duruşma oluşturur', (tester) async {
    await ac(tester, const Size(1280, 900));
    final once = find.text('Sonuç gir').evaluate().length;
    await tester.tap(find.text('Sonuç gir').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Bilirkişi raporu alındı.',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Sonuç gir').evaluate().length, once - 1);
  });
}
