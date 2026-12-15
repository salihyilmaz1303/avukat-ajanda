import 'package:avukat_takip/kilavuz.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('yardımcı doğru maddeyi bulur', () {
    expect(kilavuzAra('Zaptı nasıl yüklerim?').first.baslik, contains('Zapt'));
    expect(kilavuzAra('UETS tebligatları nasıl çekerim').first.hedef, 'uets');
    expect(kilavuzAra('parmak izi kilidi').first.baslik, contains('Parmak'));
    expect(
      kilavuzAra('telefondaki veriler bilgisayarda görünsün').first.baslik,
      contains('eşitleme'),
    );
    expect(
      kilavuzAra('masraf avansı nereye yazarım').first.baslik,
      contains('Masraf'),
    );
    expect(kilavuzAra('xyz qwe'), isEmpty);
  });
}
