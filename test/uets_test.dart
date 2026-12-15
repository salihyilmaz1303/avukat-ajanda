import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/uets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UETS metninden tebligat ve dosya eşleşmesi', () {
    final dosyalar = [
      Dosya(id: 'd1', esasNo: '2026/412 E.', mahkeme: 'İstanbul 12. İş'),
    ];
    const metin = '''
Gelen Tebligatlar
Gönderici\tKonu\tGönderim Tarihi
İSTANBUL 12. İŞ MAHKEMESİ\t2026/412 Esas sayılı dosya - Bilirkişi raporu\t14.12.2026 10:21
ANKARA 3. ASLİYE TİCARET MAHKEMESİ\t2025/77 Esas - Gerekçeli karar\t10.12.2026 15:02
''';
    final l = uetsCozumle(metin, dosyalar);
    expect(l.length, 2);
    expect(l.first.dosyaId, 'd1');
    expect(l.first.tarih, DateTime(2026, 12, 14));
    expect(l[1].esasNo, '2025/77');
    expect(l[1].dosyaId, isNull);
  });
}
