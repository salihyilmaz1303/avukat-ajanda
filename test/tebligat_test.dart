import 'package:avukat_takip/store.dart';
import 'package:avukat_takip/tebligat/yakala.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('UETS bildirim metni tanınır, kod SMSleri ayıklanır', () {
    expect(
      tebligatMetniMi(
        'Sayın Av. X, adınıza İSTANBUL 12. İŞ MAHKEMESİ tarafından UETS hesabınıza elektronik tebligat gönderilmiştir.',
      ),
      isTrue,
    );
    expect(tebligatMetniMi('UETS giriş doğrulama kodunuz: 123456'), isFalse);
    expect(tebligatMetniMi('Kargonuz yola çıktı'), isFalse);
    expect(
      kurumCikar('adınıza İSTANBUL 12. İŞ MAHKEMESİ tarafından'),
      'İSTANBUL 12. İŞ MAHKEMESİ',
    );
  });

  test('aynı tebligat e-posta ve SMS ile gelirse tek kayıt olur', () async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo();
    await depo.yukle();
    final gun = DateTime(2026, 12, 14, 10, 20);
    final a = sinyalIsle(
      depo,
      TebligatSinyali(
        kaynak: 'e-posta',
        kimlik: 'm1',
        tarih: gun,
        metin: 'UETS: ANKARA 3. ASLİYE TİCARET MAHKEMESİ tarafından tebligat',
      ),
    );
    expect(a, isNotNull);
    expect(a!.tebligTarihi, DateTime(2026, 12, 19));
    expect(a.baslik, contains('ANKARA 3. ASLİYE TİCARET MAHKEMESİ'));
    final b = sinyalIsle(
      depo,
      TebligatSinyali(
        kaynak: 'sms',
        kimlik: 's1',
        tarih: gun.add(const Duration(minutes: 1)),
        metin: 'UETS adresinize tebligat ulasmistir',
      ),
    );
    expect(b, isNull);
    expect(depo.isler.length, 1);
    expect(depo.isler.first.kaynak, 'e-posta+sms');
    // Aynı gün ikinci bir e-posta: ikinci tebligat
    final c = sinyalIsle(
      depo,
      TebligatSinyali(
        kaynak: 'e-posta',
        kimlik: 'm2',
        tarih: gun,
        metin: 'UETS tebligat',
      ),
    );
    expect(c, isNotNull);
    expect(depo.isler.length, 2);
  });
}
