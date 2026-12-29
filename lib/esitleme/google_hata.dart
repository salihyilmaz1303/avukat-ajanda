/// Google bağlantı hatalarını avukatın anlayacağı dile çevirir.
String googleHataMetni(String neye, Object e) {
  final ham = e.toString();
  final k = ham.toLowerCase();
  final b = StringBuffer('$neye bağlanılamadı.');
  if (k.contains('access_denied') ||
      k.contains('403') ||
      k.contains('süre doldu') ||
      k.contains('canceled') ||
      k.contains('cancelled')) {
    b.write(
      '\n\nGoogle "403 access_denied" gösterdiyse: Google bağlantısı şimdilik '
      'yalnız deneme listesindeki hesaplara açık. Uygulamayı size veren '
      'kişiden, giriş yaptığınız Gmail adresini listeye eklemesini isteyin, '
      'sonra tekrar deneyin.',
    );
  }
  b.write('\n\nAyrıntı: $ham');
  return b.toString();
}
