import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'animasyon.dart';

/// GitHub sürümlerinden güncelleme denetimi ve kurulumu.
class Guncelleme {
  static const depo = 'salihyilmaz1303/avukat-ajanda';
  static const _atlananAnahtar = 'guncelleme_atlanan';

  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get windows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  static bool get destekleniyor =>
      // Geliştirici sürümünün üzerine genel sürüm kurulmasın.
      !const bool.fromEnvironment('GELISTIRICI') &&
      (android || windows) &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  static String get _dosyaAdi =>
      android ? 'AvukatAjanda.apk' : 'AvukatAjanda-Kurulum.exe';

  /// "v0.3.12" -> 12 (CI çalıştırma numarası).
  static int _yapi(String s) {
    final m = RegExp(r'(\d+)\D*$').firstMatch(s);
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  static Future<String> mevcutSurum() async {
    final p = await PackageInfo.fromPlatform();
    return '${p.version} (${p.buildNumber})';
  }

  /// Yeni sürüm varsa bilgisini döner. [elle] ise atlanan sürüm de gösterilir.
  static Future<SurumBilgisi?> denetle({bool elle = false}) async {
    if (!destekleniyor) return null;
    final r = await http
        .get(
          Uri.parse('https://api.github.com/repos/$depo/releases/latest'),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'AvukatAjanda',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw Exception('Sunucu yanıtı ${r.statusCode}');
    }
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final etiket = j['tag_name'] as String? ?? '';
    final p = await PackageInfo.fromPlatform();
    final mevcut = int.tryParse(p.buildNumber) ?? 0;
    if (_yapi(etiket) <= mevcut) return null;
    if (!elle) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_atlananAnahtar) == etiket) return null;
    }
    final varlik = ((j['assets'] as List?) ?? const [])
        .cast<Map>()
        .where((a) => a['name'] == _dosyaAdi)
        .firstOrNull;
    if (varlik == null) return null;
    return SurumBilgisi(
      etiket: etiket,
      ad: (j['name'] as String?) ?? etiket,
      notlar: (j['body'] as String?) ?? '',
      url: varlik['browser_download_url'] as String,
      boyut: (varlik['size'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<void> atla(String etiket) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_atlananAnahtar, etiket);
  }

  /// Açılışta sessizce denetler; yeni sürüm varsa sorar.
  static Future<void> acilistaDenetle(BuildContext context) async {
    try {
      final s = await denetle();
      if (s != null && context.mounted) await sor(context, s);
    } catch (e) {
      debugPrint('Güncelleme denetlenemedi: $e');
    }
  }

  static Future<void> sor(BuildContext context, SurumBilgisi s) async {
    final secim = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.system_update, size: 36),
        title: Text('Yeni sürüm: ${s.surumAdi}'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.notlar.trim().isNotEmpty) ...[
                  const Text(
                    'Bu sürümde:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(s.notlar.trim()),
                  const SizedBox(height: 12),
                ],
                const Text(
                  'Verileriniz korunur. Bu sürümü istemiyorsanız "Bu sürümü atla" '
                  'deyin; bir sonraki sürüme kadar sorulmaz.',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'atla'),
            child: const Text('Bu sürümü atla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, 'sonra'),
            child: const Text('Sonra'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(c, 'guncelle'),
            icon: const Icon(Icons.download),
            label: const Text('Güncelle'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (secim == 'atla') {
      await atla(s.etiket);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            persist: false,
            content: Text(
              '${s.surumAdi} atlandı. Ayarlar > Güncellemeleri denetle ile istediğiniz zaman kurabilirsiniz.',
            ),
          ),
        );
      }
    } else if (secim == 'guncelle') {
      await _indirVeKur(context, s);
    }
  }

  static Future<void> _indirVeKur(BuildContext context, SurumBilgisi s) async {
    final ilerleme = ValueNotifier<double?>(null);
    var iptal = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Güncelleme indiriliyor'),
        content: ValueListenableBuilder<double?>(
          valueListenable: ilerleme,
          builder: (_, v, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TeraziAnimasyonu(boyut: 64),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: v),
              const SizedBox(height: 8),
              Text(
                v == null ? 'Başlıyor…' : '%${(v * 100).toStringAsFixed(0)}',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              iptal = true;
              Navigator.pop(c);
            },
            child: const Text('İptal'),
          ),
        ],
      ),
    );
    String? hata;
    File? dosya;
    final istemci = http.Client();
    try {
      final yanit = await istemci.send(http.Request('GET', Uri.parse(s.url)));
      if (yanit.statusCode != 200) {
        throw Exception('İndirme hatası ${yanit.statusCode}');
      }
      final toplam = yanit.contentLength ?? s.boyut;
      final klasor = await getTemporaryDirectory();
      dosya = File('${klasor.path}${Platform.pathSeparator}$_dosyaAdi');
      final yaz = dosya.openWrite();
      var alinan = 0;
      await for (final parca in yanit.stream) {
        if (iptal) break;
        yaz.add(parca);
        alinan += parca.length;
        if (toplam > 0) ilerleme.value = alinan / toplam;
      }
      await yaz.close();
    } catch (e) {
      hata = '$e';
    } finally {
      istemci.close();
    }
    if (iptal) return;
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (hata != null || dosya == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            persist: false,
            content: Text('Güncelleme indirilemedi: $hata'),
          ),
        );
      }
      return;
    }
    if (android) {
      final r = await OpenFilex.open(
        dosya.path,
        type: 'application/vnd.android.package-archive',
      );
      if (r.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            persist: false,
            content: Text('Kurulum başlatılamadı: ${r.message}'),
          ),
        );
      }
    } else if (windows) {
      // Kurulum sessizce çalışır, uygulamayı kapatıp yenisini açar.
      await Process.start(dosya.path, [
        '/SILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/CLOSEAPPLICATIONS',
      ], mode: ProcessStartMode.detached);
      exit(0);
    }
  }
}

class SurumBilgisi {
  final String etiket;
  final String ad;
  final String notlar;
  final String url;
  final int boyut;
  SurumBilgisi({
    required this.etiket,
    required this.ad,
    required this.notlar,
    required this.url,
    required this.boyut,
  });

  String get surumAdi => etiket.startsWith('v') ? etiket.substring(1) : etiket;
}
