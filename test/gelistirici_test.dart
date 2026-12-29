import 'dart:io';

import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/ofis/ofis.dart';
import 'package:avukat_takip/ofis/veri.dart';
import 'package:avukat_takip/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Deneme ofisi yalnız --dart-define=GELISTIRICI=true ile derlenir:
/// flutter test --dart-define=GELISTIRICI=true test/gelistirici_test.dart
void main() {
  test('genel sürümde deneme ofisi açılamaz', () async {
    SharedPreferences.setMockInitialValues({'ofis_deneme': true});
    await Ofis.ornek.baslat(Depo());
    await Ofis.ornek.denemeyeGec(yoneticiKimligi);
    expect(Ofis.ornek.denemede, isFalse);
    expect(Ofis.ornek.kurumsal, isFalse);
  }, skip: gelistirici);

  testWidgets('deneme ofisinde kimlik değiştirme', (t) async {
    final klasor = Directory.systemTemp.createTempSync('deneme');
    addTearDown(() => klasor.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => klasor.path,
    );
    Intl.defaultLocale = 'tr_TR';
    await initializeDateFormatting('tr_TR');
    SharedPreferences.setMockInitialValues({});
    final o = Ofis.ornek;
    final depo = Depo();
    await t.runAsync(() async {
      await depo.yukle();
      depo.ornekVeriYukle();
      final bireysel = depo.dosyalar.map((d) => d.id).toSet();
      await o.baslat(depo);
      await o.denemeyeGec(yoneticiKimligi);
      expect(o.hata, isNull);
      expect(o.yonetici, isTrue);
      expect(depo.dosyalar, hasLength(5));
      expect(depo.dosyalar.map((d) => d.id).toSet(), isNot(bireysel));
      final elif = o.denemeUyeleri.first;

      await o.denemeyeGec(elif.id);
      expect(o.hata, isNull);
      expect(o.tur, KullanimTuru.calisan);
      expect(depo.dosyalar, hasLength(1));
      expect(depo.tamYetki, isFalse);
      depo.dosyalar.single.konu = 'çalışan değiştirdi';
      depo.degisti();
      await o.gorevDurumu(
        o.veri.gorevler.single.id,
        GorevDurumu.kontrolde,
        yanit: 'hazır',
      );
      await o.esitle();
      expect(o.calisan!.bekleyen, 0);

      await o.denemeyeGec(yoneticiKimligi);
      expect(
        depo.dosyalar.where((d) => d.konu == 'çalışan değiştirdi'),
        hasLength(1),
      );
      expect(o.veri.gorevler.single.durum, GorevDurumu.kontrolde);

      await o.denemedenCik();
      expect(o.kurumsal, isFalse);
      expect(depo.dosyalar.map((d) => d.id).toSet(), bireysel);
      expect(depo.dosyalar.any((d) => d.konu.contains('çalışan')), isFalse);
    });
    await t.pumpWidget(AvukatAjanda(depo: depo));
    await t.pumpAndSettle(const Duration(seconds: 1));
  }, skip: !gelistirici);
}
