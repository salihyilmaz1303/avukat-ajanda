import '../surum.dart';

/// Google bağlantı hatalarını avukatın anlayacağı dile çevirir.
String googleHataMetni(String neye, Object e) {
  final ham = e.toString();
  final k = ham.toLowerCase();
  final b = StringBuffer('$neye bağlanılamadı.');
  if (!playSurumu &&
      (k.contains('access_denied') ||
          k.contains('403') ||
          k.contains('süre doldu') ||
          k.contains('canceled') ||
          k.contains('cancelled'))) {
    b.write(
      '\n\nGoogle "403 access_denied" gösterdiyse: Google Cloud Console\'da '
      'projenizi açın → "Google Auth Platform" (OAuth izin ekranı) → '
      '"Kitle / Audience" → "Test kullanıcıları" bölümüne giriş yaptığınız '
      'Gmail adresini ekleyin, sonra tekrar deneyin. Uygulama "Test" '
      'aşamasındayken yalnızca bu listedeki hesaplar izin verebilir.',
    );
  }
  b.write('\n\nAyrıntı: $ham');
  return b.toString();
}
