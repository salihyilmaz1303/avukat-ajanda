import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'tarih.dart';

/// Android ana ekran widget'ının metnini hazırlar.
class WidgetOzeti {
  static const _kanal = MethodChannel('avukat_ajanda/widget');
  static Timer? _gecikme;

  static bool get destekleniyor =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static void baslat(Depo depo) {
    if (!destekleniyor) return;
    depo.addListener(() {
      _gecikme?.cancel();
      _gecikme = Timer(const Duration(seconds: 2), () => guncelle(depo));
    });
    guncelle(depo);
  }

  /// Widget satırları (tarih sırasıyla, en fazla [adet]).
  static List<String> satirlar(Depo depo, {DateTime? simdi, int adet = 6}) {
    final s = simdi ?? DateTime.now();
    final bugun = gunBasi(s);
    final sinir = bugun.add(const Duration(days: 8));
    final l = <(DateTime, String)>[];
    for (final d in depo.durusmalar) {
      if (d.tamamlandi || d.tarih.isBefore(bugun) || !d.tarih.isBefore(sinir)) {
        continue;
      }
      l.add((
        d.tarih,
        '⚖ ${_gun(d.tarih, bugun)} ${saatFmt(d.tarih)} · ${depo.dosyaBasligi(d.dosyaId)}',
      ));
    }
    for (final i in depo.bekleyenIsler()) {
      final g = gunBasi(i.sonGun);
      if (!g.isBefore(sinir)) continue;
      final gecti = g.isBefore(bugun);
      l.add((
        g,
        '${gecti ? '⚠ Gecikti' : '⏳ ${_gun(g, bugun)}'} · ${i.baslik}',
      ));
    }
    l.sort((a, b) => a.$1.compareTo(b.$1));
    return l.take(adet).map((e) => e.$2).toList();
  }

  // Gün değişince eskimesin diye "Bugün/Yarın" yerine gün adı ve tarih.
  static String _gun(DateTime t, DateTime bugun) =>
      DateFormat('EEE dd.MM', 'tr_TR').format(t);

  static Future<void> guncelle(Depo depo) async {
    if (!destekleniyor) return;
    try {
      final s = DateTime.now();
      final l = satirlar(depo, simdi: s);
      final p = await SharedPreferences.getInstance();
      await p.setString('widget_baslik', '⚖ Avukat Ajanda · yaklaşanlar');
      await p.setString(
        'widget_icerik',
        l.isEmpty ? 'Önümüzdeki 7 günde duruşma veya süre yok.' : l.join('\n'),
      );
      await p.setString('widget_alt', 'Güncellendi: ${gunSaatFmt(s)}');
      await _kanal.invokeMethod('guncelle');
    } catch (e) {
      debugPrint('Widget güncellenemedi: $e');
    }
  }
}
