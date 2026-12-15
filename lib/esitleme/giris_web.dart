import 'package:http/http.dart' as http;

/// Web sürümünde Drive eşitlemesi yok.
class DriveGiris {
  static bool get destekleniyor => false;
  static Future<http.Client?> sessizIstemci() async => null;
  static Future<http.Client> girisYap() =>
      Future.error(UnsupportedError('Bu sürümde desteklenmiyor'));
  static Future<void> cikisYap() async {}
}
