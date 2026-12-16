import 'dart:convert';
import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignIn;
import 'package:googleapis/drive/v3.dart' show DriveApi;
import 'package:googleapis/gmail/v1.dart' show GmailApi;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Masaüstü OAuth istemcisi. Gizli anahtar depoda tutulmaz; derleme sırasında
/// GitHub Actions sırrından (--dart-define) verilir.
const _masaustuKimlik =
    '574151033649-glh8v2g2pj0r7g7i1dcett246i52o479.apps.googleusercontent.com';
const _masaustuSir = String.fromEnvironment('DRIVE_ISTEMCI_SIRRI');

final _masaustuIstemci = ClientId(_masaustuKimlik, _masaustuSir);

/// Google hesabıyla oturum. Android'de Google Play hizmetleri,
/// Windows'ta tarayıcıda onay (yerel geri dönüş adresi) kullanılır.
class GoogleIzin {
  final String _kimlikAnahtari;
  final String _bagliAnahtari;
  final List<String> kapsamlar;
  const GoogleIzin._(this._kimlikAnahtari, this._bagliAnahtari, this.kapsamlar);

  static const drive = GoogleIzin._('drive_kimlik_v1', 'drive_bagli', [
    DriveApi.driveAppdataScope,
  ]);
  static const gmail = GoogleIzin._('gmail_kimlik_v1', 'gmail_bagli', [
    GmailApi.gmailReadonlyScope,
  ]);

  bool get destekleniyor => GoogleIzin.platformDestekli;

  static bool get platformDestekli =>
      !Platform.environment.containsKey('FLUTTER_TEST') &&
      (Platform.isAndroid || (Platform.isWindows && _masaustuSir.isNotEmpty));

  static bool _gsiHazir = false;
  static Future<void> _gsi() async {
    if (_gsiHazir) return;
    await GoogleSignIn.instance.initialize();
    _gsiHazir = true;
  }

  /// Daha önce izin verildiyse kullanıcıya bir şey sormadan istemci döner.
  Future<http.Client?> sessizIstemci() async {
    if (!destekleniyor) return null;
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_bagliAnahtari) != true) return null;
    if (Platform.isAndroid) {
      await _gsi();
      final a = await GoogleSignIn.instance.authorizationClient
          .authorizationForScopes(kapsamlar);
      return a?.authClient(scopes: kapsamlar);
    }
    final ham = p.getString(_kimlikAnahtari);
    if (ham == null) return null;
    final k = AccessCredentials.fromJson(
      jsonDecode(ham) as Map<String, dynamic>,
    );
    if (k.refreshToken == null) return null;
    final c = autoRefreshingClient(_masaustuIstemci, k, http.Client());
    c.credentialUpdates.listen(
      (y) => p.setString(_kimlikAnahtari, jsonEncode(y.toJson())),
    );
    return c;
  }

  /// Kullanıcıdan izin ister (hesap seçimi / tarayıcıda onay).
  Future<http.Client> girisYap() async {
    final p = await SharedPreferences.getInstance();
    http.Client c;
    if (Platform.isAndroid) {
      await _gsi();
      final a = await GoogleSignIn.instance.authorizationClient.authorizeScopes(
        kapsamlar,
      );
      c = a.authClient(scopes: kapsamlar);
    } else {
      // Google izin sayfasında hata çıkarsa (ör. 403 access_denied) tarayıcı
      // uygulamaya geri dönmez; sonsuza dek beklememek için süre sınırı.
      final ac =
          await clientViaUserConsent(
            _masaustuIstemci,
            kapsamlar,
            (url) =>
                launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            customPostAuthPage:
                '<html><head><meta charset="utf-8"><title>Avukat Ajanda</title></head>'
                '<body style="font-family:sans-serif;text-align:center;padding-top:80px">'
                '<h2>Google hesabı bağlandı</h2><p>Bu pencereyi kapatıp Avukat Ajanda\'ya dönebilirsiniz.</p>'
                '</body></html>',
          ).timeout(
            const Duration(minutes: 4),
            onTimeout: () => throw GoogleIzinHatasi(
              'Google onayı tamamlanmadı (süre doldu).',
            ),
          );
      await p.setString(_kimlikAnahtari, jsonEncode(ac.credentials.toJson()));
      ac.credentialUpdates.listen(
        (y) => p.setString(_kimlikAnahtari, jsonEncode(y.toJson())),
      );
      c = ac;
    }
    await p.setBool(_bagliAnahtari, true);
    return c;
  }

  Future<void> cikisYap() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kimlikAnahtari);
    await p.setBool(_bagliAnahtari, false);
    if (Platform.isAndroid) {
      try {
        await _gsi();
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }
}

/// Eski adlandırma: Drive eşitlemesi.
class DriveGiris {
  static bool get destekleniyor => GoogleIzin.drive.destekleniyor;
  static Future<http.Client?> sessizIstemci() =>
      GoogleIzin.drive.sessizIstemci();
  static Future<http.Client> girisYap() => GoogleIzin.drive.girisYap();
  static Future<void> cikisYap() => GoogleIzin.drive.cikisYap();
}

class GoogleIzinHatasi implements Exception {
  final String mesaj;
  GoogleIzinHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}
