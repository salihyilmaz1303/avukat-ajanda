import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Yüklenen belgeler uygulamanın kendi klasöründe saklanır.
class BelgeDeposu {
  static bool get destekleniyor => !kIsWeb;

  /// Ofis belgeleri bireysel belgelerden ayrı klasörde durur.
  static String klasorAdi = 'belgeler';

  /// Belge bu cihazda yoksa ofisin Drive'ından getirir (yönetici).
  static Future<Uint8List?> Function(String dosyaAdi)? uzaktanGetir;

  /// Belge indirilemiyorsa bağlantısını açar (çalışan). Açtıysa true döner.
  static Future<bool> Function(String dosyaAdi)? uzaktanAc;

  static Future<bool> _getir(String dosyaAdi) async {
    try {
      final v = await uzaktanGetir?.call(dosyaAdi);
      if (v == null) return false;
      await yaz(dosyaAdi, v);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> klasoruSil() async {
    final d = await _klasor();
    if (await d.exists()) await d.delete(recursive: true);
  }

  static Future<Directory> _klasor() async {
    final kok = await getApplicationSupportDirectory();
    final d = Directory('${kok.path}${Platform.pathSeparator}$klasorAdi');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<String> yol(String dosyaAdi) async =>
      '${(await _klasor()).path}${Platform.pathSeparator}$dosyaAdi';

  static Future<void> yaz(String dosyaAdi, Uint8List veri) async {
    await File(await yol(dosyaAdi)).writeAsBytes(veri, flush: true);
  }

  static Future<Uint8List?> oku(String dosyaAdi) async {
    final f = File(await yol(dosyaAdi));
    if (!await f.exists() && !await _getir(dosyaAdi)) return null;
    return f.readAsBytes();
  }

  static Future<bool> varMi(String dosyaAdi) async =>
      File(await yol(dosyaAdi)).exists();

  static Future<void> sil(String dosyaAdi) async {
    try {
      final f = File(await yol(dosyaAdi));
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Cihazın varsayılan PDF görüntüleyicisiyle açar. Hata mesajı döner.
  static Future<String?> ac(String dosyaAdi) async {
    final p = await yol(dosyaAdi);
    if (!await File(p).exists() && !await _getir(dosyaAdi)) {
      if (await uzaktanAc?.call(dosyaAdi) ?? false) return null;
      return 'Dosya bu cihazda bulunamadı.';
    }
    final r = await OpenFilex.open(p);
    if (r.type == ResultType.done) return null;
    if (r.type == ResultType.noAppToOpen) {
      return 'Bu dosyayı açacak bir uygulama bulunamadı.';
    }
    return 'Dosya açılamadı: ${r.message}';
  }
}
