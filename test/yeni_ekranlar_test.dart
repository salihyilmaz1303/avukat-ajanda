import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/screens/formlar.dart';
import 'package:avukat_takip/screens/gorusmeler.dart';
import 'package:avukat_takip/screens/tebligatlarim.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/tercihler.dart';
import 'package:flutter_test/flutter_test.dart';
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

  Future<Depo> ac(WidgetTester tester, Size boyut) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final depo = Depo();
    await depo.yukle();
    await tester.pumpWidget(AvukatAjanda(depo: depo));
    await tester.tap(find.text('Örnek verilerle dene'));
    await tester.pumpAndSettle();
    return depo;
  }

  Future<void> git(WidgetTester tester, Widget w) async {
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => w));
    await tester.pumpAndSettle();
  }

  for (final boyut in [const Size(400, 850), const Size(1280, 800)]) {
    testWidgets('müvekkil görüşmesi kaydedilir ve okunur ($boyut)', (
      tester,
    ) async {
      final depo = await ac(tester, boyut);
      await git(tester, const GorusmelerEkrani());
      await tester.tap(find.text('Yeni görüşme'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Olay nedir'), findsOneWidget);
      final cevap = find.widgetWithText(TextField, 'Cevap');
      await tester.enterText(cevap.at(2), 'Kiracı üç aydır ödemiyor.');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.gorusmeler.length, 1);
      expect(
        depo.gorusmeler.first.sorular[2].cevap,
        'Kiracı üç aydır ödemiyor.',
      );
      await tester.tap(find.textContaining('soru cevaplandı'));
      await tester.pumpAndSettle();
      expect(find.text('Kiracı üç aydır ödemiyor.'), findsOneWidget);
      expect(find.text('Cevap yazılmadı'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('soru şablonu düzenlenir ($boyut)', (tester) async {
      final depo = await ac(tester, boyut);
      await git(tester, const SablonlarEkrani());
      await tester.tap(find.text('İlk görüşme'));
      await tester.pumpAndSettle();
      final once = depo.sablonlar.first.sorular.length;
      await tester.tap(find.text('Soru ekle'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Soru').last,
        'Kira bedeli ne kadar?',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.sablonlar.first.sorular.length, once + 1);
      expect(depo.sablonlar.first.sorular.last, 'Kira bedeli ne kadar?');
    });

    testWidgets('esas nosuz danışmanlık işi kaydedilir ($boyut)', (
      tester,
    ) async {
      final depo = await ac(tester, boyut);
      final once = depo.dosyalar.length;
      await git(tester, const DosyaFormu(tur: 'Danışmanlık'));
      expect(find.text('Esas no (varsa)'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'İşin konusu *'),
        'Kira sözleşmesi hazırlama',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(depo.dosyalar.length, once + 1);
      final d = depo.dosyalar.last;
      expect(d.davasiz, isTrue);
      expect(depo.dosyaBasligi(d.id), 'Danışmanlık: Kira sözleşmesi hazırlama');
    });

    testWidgets('tebligatlarım listesi ($boyut)', (tester) async {
      final depo = await ac(tester, boyut);
      final dosya = depo.dosyalar.first;
      final i = Is(
        id: 'i1',
        baslik: 'Cevap dilekçesi sunmak',
        dosyaId: dosya.id,
        uetsTarihi: DateTime(2026, 12, 10),
        tebligTarihi: DateTime(2026, 12, 15),
        sureMiktar: 2,
        sureBirim: 'hafta',
        sonGun: DateTime(2026, 12, 29),
        kaynak: 'uets',
      );
      depo.isKaydet(i);
      for (final t in ['Tebligat', 'Tebligat üst yazısı']) {
        depo.belgeKaydet(
          Belge(
            id: 'b$t',
            dosyaId: dosya.id,
            ad: '$t.pdf',
            tur: t,
            tarih: DateTime.now(),
            dosyaAdi: 'yok.pdf',
            tebligatGrubu: 'tg1',
            isId: 'i1',
          ),
        );
      }
      await git(tester, const TebligatlarimEkrani());
      expect(find.text('Cevap dilekçesi sunmak'), findsOneWidget);
      expect(find.textContaining('2 hafta'), findsOneWidget);
      expect(find.text('Tebligat üst yazısı.pdf'), findsOneWidget);
      expect(find.text('Süreyi düzenle'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
