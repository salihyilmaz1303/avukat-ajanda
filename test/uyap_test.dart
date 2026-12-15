import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/uyap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UYAP metninden dosya ve duruşmalar', () {
    final dosyalar = [
      Dosya(
        id: 'd1',
        esasNo: '2026/412 E.',
        mahkeme: 'İstanbul 12. İş Mahkemesi',
      ),
    ];
    const metin = '''
Duruşma Sorgulama
Birim\tDosya No\tDuruşma Tarihi\tİşlem
İstanbul 12. İş Mahkemesi\t2026/412 Esas\t12/03/2027 10:30\tTahkikat
Ankara 3. Asliye Ticaret Mahkemesi\t2025/77 Esas\t20.01.2027 14:00\tKarar
''';
    final l = uyapCozumle(metin, dosyalar);
    expect(l.length, 2);
    final a = l.firstWhere((d) => d.dosyaId == 'd1');
    expect(a.durusmalar, [DateTime(2027, 3, 12, 10, 30)]);
    final b = l.firstWhere((d) => d.dosyaId == null);
    expect(b.esasNo, '2025/77 E.');
    expect(b.mahkeme, 'Ankara 3. Asliye Ticaret Mahkemesi');
    expect(b.durusmalar, [DateTime(2027, 1, 20, 14)]);
  });
}
