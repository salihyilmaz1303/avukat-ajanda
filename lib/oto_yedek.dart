import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'tarih.dart';

class YedekDosyasi {
  final File dosya;
  final DateTime tarih;
  final String neden;
  YedekDosyasi(this.dosya, this.tarih, this.neden);
}

/// Cihazda otomatik yedekler: her gün ilk açılışta, sürüm değiştiğinde ve
/// Drive ile ilk eşitlemeden önce. En yeni [saklanacak] yedek tutulur.
class OtoYedek {
  static const saklanacak = 15;
  static bool get destekleniyor => !kIsWeb;

  static Future<Directory> _klasor() async {
    final kok = await getApplicationSupportDirectory();
    final d = Directory('${kok.path}${Platform.pathSeparator}yedekler');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static String _iki(int n) => n.toString().padLeft(2, '0');

  static Future<void> al(Depo depo, String neden) async {
    if (!destekleniyor || depo.bos) return;
    try {
      final d = await _klasor();
      final t = DateTime.now();
      final ad =
          'yedek_${t.year}${_iki(t.month)}${_iki(t.day)}_'
          '${_iki(t.hour)}${_iki(t.minute)}${_iki(t.second)}_$neden.json';
      await File('${d.path}${Platform.pathSeparator}$ad')
          .writeAsString(depo.jsonMetni(), flush: true);
      final l = await liste();
      for (final y in l.skip(saklanacak)) {
        await y.dosya.delete();
      }
    } catch (e) {
      debugPrint('Otomatik yedek alınamadı: $e');
    }
  }

  /// Açılışta: gün veya sürüm değiştiyse yedek al.
  static Future<void> acilista(Depo depo) async {
    if (!destekleniyor) return;
    try {
      final p = await SharedPreferences.getInstance();
      String surum = '';
      try {
        final i = await PackageInfo.fromPlatform();
        surum = '${i.version}+${i.buildNumber}';
      } catch (_) {}
      final bugun = gunFmt(DateTime.now());
      final eskiSurum = p.getString('oto_yedek_surum');
      if (eskiSurum != null && eskiSurum != surum) {
        await al(depo, 'surum-oncesi');
      } else if (p.getString('oto_yedek_gun') != bugun) {
        await al(depo, 'gunluk');
      }
      await p.setString('oto_yedek_surum', surum);
      await p.setString('oto_yedek_gun', bugun);
    } catch (e) {
      debugPrint('Açılış yedeği: $e');
    }
  }

  static Future<List<YedekDosyasi>> liste() async {
    if (!destekleniyor) return [];
    final d = await _klasor();
    final l = <YedekDosyasi>[];
    await for (final f in d.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      final ad = f.uri.pathSegments.last;
      final m = RegExp(
        r'yedek_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})_(.+)\.json',
      ).firstMatch(ad);
      if (m == null) continue;
      int g(int i) => int.parse(m.group(i)!);
      l.add(
        YedekDosyasi(
          f,
          DateTime(g(1), g(2), g(3), g(4), g(5), g(6)),
          m.group(7)!,
        ),
      );
    }
    l.sort((a, b) => b.tarih.compareTo(a.tarih));
    return l;
  }

  static String nedenMetni(String n) => switch (n) {
    'surum-oncesi' => 'Güncellemeden önce',
    'gunluk' => 'Günlük',
    'esitleme-oncesi' => 'Drive eşitlemesinden önce',
    'geri-yukleme-oncesi' => 'Geri yüklemeden önce',
    _ => n,
  };
}
