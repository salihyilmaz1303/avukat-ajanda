import 'package:http/http.dart' as http;

/// Web sürümünde Drive eşitlemesi yok.
class DriveGiris {
  static bool get destekleniyor => false;
  static Future<http.Client?> sessizIstemci() async => null;
  static Future<http.Client> girisYap() =>
      Future.error(UnsupportedError('Bu sürümde desteklenmiyor'));
  static Future<void> cikisYap() async {}
}

class GoogleIzin {
  const GoogleIzin._();
  static const drive = GoogleIzin._();
  static const gmail = GoogleIzin._();
  static const ofis = GoogleIzin._();
  Future<http.Client> secerekGiris(List<String> dosyalar) => girisYap();
  bool get destekleniyor => false;
  Future<http.Client?> sessizIstemci() async => null;
  Future<http.Client> girisYap() =>
      Future.error(UnsupportedError('Bu sürümde desteklenmiyor'));
  Future<void> cikisYap() async {}
}
