// Google Play sürümü: flutter test --dart-define=PLAY=true test/play_test.dart
import 'package:avukat_takip/guncelleme.dart';
import 'package:avukat_takip/kilavuz.dart';
import 'package:avukat_takip/surum.dart';
import 'package:avukat_takip/tebligat/takipci.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Testlerde varsayılan platform Android'dir.
  test('Play sürümünde SMS, Gmail ve GitHub güncellemesi kapalı', () {
    expect(defaultTargetPlatform, TargetPlatform.android);
    expect(TebligatTakipci.ornek.smsDestekli, !playSurumu);
    if (playSurumu) expect(TebligatTakipci.ornek.epostaDestekli, isFalse);
    expect(Guncelleme.android, !playSurumu);
  });

  test('Play sürümünün kılavuzu olmayan özellikleri anlatmaz', () {
    final metin = kilavuz.map((m) => '${m.baslik} ${m.metin}').join('\n');
    expect(metin.contains('SMS'), !playSurumu);
    expect(metin.contains('Gmail'), !playSurumu);
    expect(metin.contains('Bu sürümü atla'), !playSurumu);
  });
}
