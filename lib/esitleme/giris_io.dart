import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/services.dart';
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

  /// Ofis (kurumsal mod): yalnız uygulamanın oluşturduğu ya da kullanıcının
  /// seçtiği Drive dosyaları.
  static const ofis = GoogleIzin._('ofis_kimlik_v1', 'ofis_bagli', [
    DriveApi.driveFileScope,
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

  static const _seciciKanali = MethodChannel('avukat_ajanda/google');

  /// Başka bir hesabın paylaştığı dosyalara erişmek için: Google'ın dosya
  /// seçim sayfasını yalnız [dosyalar] görünecek şekilde açar. Hepsi
  /// seçilmediyse hata verir. Seçim kalıcıdır.
  Future<http.Client> secerekGiris(List<String> dosyalar) async {
    final p = await SharedPreferences.getInstance();
    if (Platform.isAndroid) {
      final secilen = await _seciciKanali.invokeMethod<String>('dosyaSec', {
        'dosyalar': dosyalar.join(','),
      });
      _hepsiSecildi(dosyalar, secilen);
      await p.setBool(_bagliAnahtari, true);
      final c = await sessizIstemci();
      if (c != null) return c;
      return girisYap();
    }
    final sunucu = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final adres = 'http://localhost:${sunucu.port}';
      final r = Random.secure();
      String rastgele(int n) => base64Url
          .encode([for (var i = 0; i < n; i++) r.nextInt(256)])
          .replaceAll('=', '');
      final durum = rastgele(16);
      final dogrulayici = rastgele(48);
      final url = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': _masaustuKimlik,
        'redirect_uri': adres,
        'response_type': 'code',
        'scope': kapsamlar.join(' '),
        'access_type': 'offline',
        'prompt': 'consent',
        'trigger_onepick': 'true',
        'allow_multiple': 'true',
        'file_ids': dosyalar.join(','),
        'state': durum,
        'code_challenge': base64Url
            .encode(sha256.convert(ascii.encode(dogrulayici)).bytes)
            .replaceAll('=', ''),
        'code_challenge_method': 'S256',
      });
      await launchUrl(url, mode: LaunchMode.externalApplication);
      final istek = await sunucu
          .firstWhere((i) => i.uri.queryParameters['state'] == durum)
          .timeout(
            const Duration(minutes: 5),
            onTimeout: () => throw GoogleIzinHatasi(
              'Google onayı tamamlanmadı (süre doldu).',
            ),
          );
      final q = istek.uri.queryParameters;
      istek.response
        ..headers.contentType = ContentType.html
        ..write(
          '<html><head><meta charset="utf-8"><title>Avukat Ajanda</title>'
          '</head><body style="font-family:sans-serif;text-align:center;'
          'padding-top:80px"><h2>${q['code'] == null ? 'Onay verilmedi' : 'Tamam'}</h2>'
          '<p>Bu pencereyi kapatıp Avukat Ajanda\'ya dönebilirsiniz.</p>'
          '</body></html>',
        );
      await istek.response.close();
      if (q['code'] == null) {
        throw GoogleIzinHatasi('Google onayı verilmedi (${q['error']}).');
      }
      _hepsiSecildi(dosyalar, q['picked_file_ids']);
      final y = await http.post(
        Uri.https('oauth2.googleapis.com', '/token'),
        body: {
          'client_id': _masaustuKimlik,
          'client_secret': _masaustuSir,
          'code': q['code'],
          'code_verifier': dogrulayici,
          'grant_type': 'authorization_code',
          'redirect_uri': adres,
        },
      );
      final j = jsonDecode(y.body) as Map<String, dynamic>;
      if (y.statusCode != 200) {
        throw GoogleIzinHatasi('Google girişi başarısız: ${j['error']}');
      }
      final k = AccessCredentials(
        AccessToken(
          'Bearer',
          j['access_token'] as String,
          DateTime.now().toUtc().add(
            Duration(seconds: (j['expires_in'] as int) - 60),
          ),
        ),
        j['refresh_token'] as String?,
        kapsamlar,
      );
      await p.setString(_kimlikAnahtari, jsonEncode(k.toJson()));
      await p.setBool(_bagliAnahtari, true);
      return (await sessizIstemci())!;
    } finally {
      await sunucu.close(force: true);
    }
  }

  static void _hepsiSecildi(List<String> istenen, String? secilen) {
    final s = (secilen ?? '').split(',').toSet();
    if (!istenen.every(s.contains)) {
      throw GoogleIzinHatasi(
        'Google sayfasında ofisin paylaştığı ${istenen.length} dosyanın '
        'hepsini seçip onaylayın. Dosyalar görünmüyorsa davetin gönderildiği '
        'Gmail hesabıyla giriş yaptığınızdan emin olun.',
      );
    }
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
