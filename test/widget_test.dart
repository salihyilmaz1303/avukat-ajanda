import 'dart:convert';

import 'package:avukat_takip/screens/tercih_ekranlari.dart';
import 'package:avukat_takip/tercihler.dart';
import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/models.dart';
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

  test('tutar okuma', () {
    expect(tutarOku('1.234,50'), 1234.5);
    expect(tutarOku('1234,5'), 1234.5);
    expect(tutarOku('1234.50'), 1234.5);
    expect(tutarOku('12.500'), 12500);
    expect(tutarOku('1.250.000'), 1250000);
    expect(tutarOku(''), isNull);
    expect(tl(1234.5), '1.234,50 TL');
  });

  test('UETS tebliğ tarihi ulaşmayı izleyen 5. gün', () {
    expect(uetsTeblig(DateTime(2026, 12, 1)), DateTime(2026, 12, 6));
  });

  test('ücret ve masraf hesabı', () {
    final d = Dosya(
      id: 'd',
      esasNo: '1',
      mahkeme: 'm',
      ucret: 30000,
      taksitler: [
        Taksit(tutar: 10000, vade: DateTime(2020, 1, 1)),
        Taksit(tutar: 10000, vade: DateTime(2020, 2, 1)),
        Taksit(tutar: 10000, vade: DateTime(2999, 1, 1)),
      ],
    );
    final h = DosyaHesabi(
      d,
      [
        Masraf(id: 'a', dosyaId: 'd', tutar: 1000, tarih: DateTime(2020)),
        Masraf(id: 'b', dosyaId: 'd', tutar: 500, tarih: DateTime(2020)),
        Masraf(
          id: 'c',
          dosyaId: 'd',
          tutar: 99,
          tarih: DateTime(2020),
          muvekkileYansit: false,
        ),
      ],
      [
        Tahsilat(id: 'x', dosyaId: 'd', tutar: 15000, tarih: DateTime(2020)),
        Tahsilat(
          id: 'y',
          dosyaId: 'd',
          tur: 'Masraf avansı',
          tutar: 600,
          tarih: DateTime(2020),
        ),
      ],
    );
    expect(h.istenecekMasraf, 900);
    expect(h.kalanUcret, 15000);
    expect(h.toplamAlacak, 15900);
    final t = h.taksitDurumlari;
    expect(t[0].durum, TaksitDurumu.odendi);
    expect(t[1].durum, TaksitDurumu.gecikti);
    expect(t[1].kalan, 5000);
    expect(t[2].durum, TaksitDurumu.bekliyor);
    expect(h.sonrakiTaksit, d.taksitler[1]);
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
      for (final t in [
        'Duruşmalar',
        'Süreler',
        'Belgeler',
        'Masraf / Ücret',
        'Notlar',
        'Kişiler',
      ]) {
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

  for (final boyut in [const Size(400, 850), const Size(1280, 800)]) {
    testWidgets('zabıt metni yapıştırınca işler eklenir ($boyut)', (
      tester,
    ) async {
      await ac(tester, boyut);
      await tester.tap(find.text('Dosyalar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2026/412 E.').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('Belgeler').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Belgeler').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zabıt metni yapıştır'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'GEREĞİ DÜŞÜNÜLDÜ: 1-Davacı vekiline tanık listesi sunmak üzere 2 '
        'haftalık kesin süre verilmesine, 2-Davalı vekiline beyanda bulunmak '
        'için iki haftalık süre verilmesine, 3-Duruşmanın 12/03/2027 günü '
        "saat 10:30'a bırakılmasına",
      );
      await tester.tap(find.text('İşleri çıkar'));
      await tester.pumpAndSettle();
      expect(find.text('Duruşmada yapılacaklar'), findsOneWidget);
      expect(find.textContaining('Tanık listesi sunmak'), findsWidgets);
      expect(find.text('Bana da ekle', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('tüm verileri sil hiçbir kayıt bırakmaz', () async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo()..ornekVeriYukle();
    depo.gorusmeler.add(Gorusme(id: 'g', tarih: DateTime(2026), not: 'gizli'));
    depo.gorusmeSablonlari.add(GorusmeSablonu(id: 's', ad: 'Şablon'));
    depo.hepsiniSil();
    final m = jsonDecode(depo.jsonMetni()) as Map<String, dynamic>;
    for (final e in m.entries.where((e) => e.value is List)) {
      expect(e.value, isEmpty, reason: e.key);
    }
  });

  test('bildirim günleri tercihlere göre', () {
    final t = Tercihler.ornek;
    t.sureGunOnce = 7;
    t.sureHerGun = true;
    expect(t.sureBildirimGunleri(), [7, 6, 5, 4, 3, 2, 1, 0]);
    t.sureHerGun = false;
    expect(t.sureBildirimGunleri(), [7, 2, 1, 0]);
    t.sureGunOnce = 1;
    expect(t.sureBildirimGunleri(), [1, 0]);
    t.sureGunOnce = 7;
    t.sureHerGun = true;
  });

  for (final boyut in [const Size(400, 850), const Size(1280, 800)]) {
    testWidgets('ayar ekranları açılır ($boyut)', (tester) async {
      Tercihler.ornek.animasyonlar = false;
      await ac(tester, boyut);
      await tester.tap(find.text(boyut.width < 800 ? 'Diğer' : 'Ayarlar').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Yazı boyutu'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Yazı boyutu'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Avukat Ajanda hakkında'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Avukat Ajanda hakkında'));
      await tester.pumpAndSettle();
      expect(find.textContaining('çok sevdiğim karıma'), findsOneWidget);
      Navigator.of(tester.element(find.byType(HakkindaEkrani))).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(home: const BildirimZamanlariEkrani(android: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Artır').first);
      await tester.pumpAndSettle();
      expect(Tercihler.ornek.sureGunOnce, 8);
      Tercihler.ornek.sureGunOnce = 7;
      expect(tester.takeException(), isNull);
    });
  }
}
