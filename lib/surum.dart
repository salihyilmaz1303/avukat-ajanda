/// Google Play için derlenen sürüm mü? (`--dart-define=PLAY=true`)
///
/// Play kuralları gereği bu sürümde SMS okuma ve GitHub'dan kendi kendini
/// güncelleme yoktur. Aynı bayrak android/app/build.gradle.kts'te ilgili
/// izinleri de paketten çıkarır.
const playSurumu = bool.fromEnvironment('PLAY');

const gizlilikAdresi =
    'https://salihyilmaz1303.github.io/avukat-ajanda/gizlilik/';
