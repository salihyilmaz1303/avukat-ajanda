import 'dart:typed_data';

import 'package:avukat_takip/esitleme/birlestir.dart';
import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/tebligat/uets_belge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dosyalar = [
    Dosya(id: 'd1', esasNo: '2026/123 E.', mahkeme: 'İstanbul 5. Asliye Hukuk'),
    Dosya(id: 'd2', esasNo: '2025/77', mahkeme: 'Ankara 2. İş Mahkemesi'),
  ];

  test('tebligat evrakından esas no, dosya ve süre bulunur', () {
    const metin = '''
T.C.
İSTANBUL 5. ASLİYE HUKUK MAHKEMESİ
Esas No : 2026/123
Davalı vekiline dava dilekçesinin tebliği ile tebliğinden itibaren
2 hafta içinde cevap dilekçesi sunması, aksi halde...
''';
    final a = tebligatAnaliz(metin, dosyalar);
    expect(a.esasNo, '2026/123');
    expect(a.dosyaId, 'd1');
    expect(a.sureMiktar, 2);
    expect(a.sureBirim, 'hafta');
    expect(a.ustYazi, isFalse);
    expect(a.kurum, contains('MAHKEMESİ'));
  });

  test('UETS üst yazısı tanınır, ulaşma tarihi okunur', () {
    const metin = '''
ELEKTRONİK TEBLİGAT
Barkod No: 12345678901234
Gönderen Kurum: Ankara 2. İş Mahkemesi
Alıcı: Av. X
Dosya No: 2025/77
Adrese Ulaşma Tarihi: 03.12.2026 14:22
''';
    final a = tebligatAnaliz(metin, dosyalar);
    expect(a.ustYazi, isTrue);
    expect(a.dosyaId, 'd2');
    expect(a.ulasma, DateTime(2026, 12, 3));
    expect(a.sureMiktar, isNull);
  });

  test('kesin süre ve yazıyla süre', () {
    const metin =
        'Davacı vekiline bilirkişi ücreti için tebliğden itibaren '
        'on beş gün içinde avans yatırması için kesin süre verilmesine.';
    final a = tebligatAnaliz(metin, dosyalar);
    expect(a.sureMiktar, 15);
    expect(a.sureBirim, 'gün');
    expect(a.kesin, isTrue);
  });

  test('esas nosuz danışmanlık dosyası', () {
    final d = Dosya(
      id: 'x',
      esasNo: '',
      mahkeme: '',
      tur: 'Danışmanlık',
      konu: 'Kira sözleşmesi',
    );
    expect(d.davasiz, isTrue);
    expect(d.baslik, 'Danışmanlık: Kira sözleşmesi');
    expect(d.ustBaslik, 'Kira sözleşmesi');
    expect(d.altBaslik, 'Danışmanlık');
  });

  test('görüşme kaydı JSON ve eşitleme', () {
    final g = Gorusme(
      id: 'g1',
      tarih: DateTime(2026, 12, 16, 10),
      kisiId: 'k1',
      sorular: [SoruCevap(soru: 'Olay nedir?', cevap: 'Kira ödenmedi')],
    );
    final g2 = Gorusme.fromJson(g.toJson());
    expect(g2.sorular.single.cevap, 'Kira ödenmedi');
    final sonuc = ucYolluBirlestir(
      null,
      {
        'gorusmeler': [g.toJson()],
      },
      {
        'gorusmeler': [Gorusme(id: 'g2', tarih: DateTime(2026)).toJson()],
      },
    );
    expect((sonuc['gorusmeler'] as List).length, 2);
  });

  test('belge imzası içerikten', () {
    expect(
      belgeImzasi(Uint8List.fromList([1, 2, 3])),
      belgeImzasi(Uint8List.fromList([1, 2, 3])),
    );
    expect(
      belgeImzasi(Uint8List.fromList([1, 2, 3])) ==
          belgeImzasi(Uint8List.fromList([1, 2, 4])),
      isFalse,
    );
  });
}
