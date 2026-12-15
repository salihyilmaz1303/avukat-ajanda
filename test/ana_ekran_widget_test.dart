import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/widget_ozet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ana ekran widget satırları', () async {
    Intl.defaultLocale = 'tr_TR';
    await initializeDateFormatting('tr_TR');
    SharedPreferences.setMockInitialValues({});
    final depo = Depo();
    await depo.yukle();
    depo.dosyalar.add(
      Dosya(id: 'd', esasNo: '2026/1 E.', mahkeme: 'Ankara 1. İş'),
    );
    final simdi = DateTime(2026, 12, 15, 9);
    depo.durusmalar.add(
      Durusma(id: 'a', dosyaId: 'd', tarih: DateTime(2026, 12, 16, 10, 30)),
    );
    depo.durusmalar.add(
      Durusma(id: 'b', dosyaId: 'd', tarih: DateTime(2027, 1, 30, 10)),
    );
    depo.isler.add(
      Is(id: 'i', baslik: 'Cevap dilekçesi', sonGun: DateTime(2026, 12, 18)),
    );
    final l = WidgetOzeti.satirlar(depo, simdi: simdi);
    expect(l.length, 2);
    expect(l[0], startsWith('⚖ Çar 16.12 10:30'));
    expect(l[1], contains('18.12'));
    expect(l[1], contains('Cevap dilekçesi'));
  });
}
