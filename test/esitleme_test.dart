import 'package:avukat_takip/esitleme/birlestir.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> v(List<Map<String, dynamic>> isler) => {'isler': isler};
Map<String, dynamic> k(String id, String b) => {'id': id, 'baslik': b};

List<String> basliklar(Map<String, dynamic> j) =>
    (j['isler'] as List).map((e) => '${e['id']}:${e['baslik']}').toList();

void main() {
  test('ilk eşitleme: iki taraf birleşir', () {
    final s = ucYolluBirlestir(null, v([k('1', 'a')]), v([k('2', 'b')]));
    expect(basliklar(s), ['1:a', '2:b']);
  });

  test('yalnız telefonda eklenen ve PCde değişen kayıt', () {
    final taban = v([k('1', 'a'), k('2', 'b')]);
    final pc = v([k('1', 'a2'), k('2', 'b')]);
    final tel = v([k('1', 'a'), k('2', 'b'), k('3', 'c')]);
    expect(basliklar(ucYolluBirlestir(taban, pc, tel)), ['1:a2', '2:b', '3:c']);
  });

  test('bir tarafta silinen kayıt diğerinde de silinir', () {
    final taban = v([k('1', 'a'), k('2', 'b')]);
    expect(basliklar(ucYolluBirlestir(taban, v([k('1', 'a')]), taban)), [
      '1:a',
    ]);
    expect(basliklar(ucYolluBirlestir(taban, taban, v([k('2', 'b')]))), [
      '2:b',
    ]);
  });

  test('silinen ama diğer tarafta değiştirilen kayıt korunur', () {
    final taban = v([k('1', 'a')]);
    expect(basliklar(ucYolluBirlestir(taban, v([]), v([k('1', 'a3')]))), [
      '1:a3',
    ]);
  });

  test('iki tarafta da değişirse bu cihaz kazanır', () {
    final taban = v([k('1', 'a')]);
    expect(
      basliklar(ucYolluBirlestir(taban, v([k('1', 'y')]), v([k('1', 'u')]))),
      ['1:y'],
    );
  });
}
