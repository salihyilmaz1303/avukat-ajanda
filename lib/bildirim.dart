import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'store.dart';
import 'tarih.dart';

/// Hatırlatmalar:
/// - Android: süre son gününe 7 gün kala her sabah, duruşmadan bir gün önce
///   ve duruşma sabahı zamanlanmış bildirim.
/// - Windows: uygulama açıkken günde bir kez yaklaşan süreler için bildirim.
class Bildirimler {
  Bildirimler._();
  static final ornek = Bildirimler._();

  final _eklenti = FlutterLocalNotificationsPlugin();
  bool _hazir = false;
  Timer? _zamanlayici;
  Depo? _depo;

  /// Bildirime dokununca çağrılır: payload `is:ID` ya da `dosya:ID`.
  void Function(String payload)? dokunuldu;
  String? baslangicPayload;

  static const _acikAnahtar = 'bildirim_acik';
  static const _sonGosterimAnahtar = 'bildirim_son_gosterim';
  static const saat = 9;

  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get windows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  bool get destekleniyor => android || windows;

  Future<bool> acikMi() async =>
      (await SharedPreferences.getInstance()).getBool(_acikAnahtar) ?? true;

  Future<void> acikAyarla(bool v) async {
    await (await SharedPreferences.getInstance()).setBool(_acikAnahtar, v);
    if (_depo != null) await planla(_depo!);
  }

  Future<void> baslat(Depo depo) async {
    _depo = depo;
    if (!destekleniyor) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
      await _eklenti.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'Avukat Ajanda',
            appUserModelId: 'AvukatAjanda.App',
            guid: '3f6c2b1e-8d4a-4c7e-9b2f-5a1d0e7c4b93',
          ),
        ),
        onDidReceiveNotificationResponse: (r) {
          final p = r.payload;
          if (p != null && p.isNotEmpty) dokunuldu?.call(p);
        },
      );
      final acilis = await _eklenti.getNotificationAppLaunchDetails();
      if (acilis?.didNotificationLaunchApp ?? false) {
        baslangicPayload = acilis!.notificationResponse?.payload;
      }
      _hazir = true;
      if (android) {
        await _eklenti
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      depo.addListener(_degisti);
      await planla(depo);
      if (windows) {
        _zamanlayici = Timer.periodic(
          const Duration(minutes: 30),
          (_) => _windowsGunluk(depo),
        );
      }
    } catch (e) {
      debugPrint('Bildirimler başlatılamadı: $e');
    }
  }

  Timer? _gecikme;
  void _degisti() {
    // Arka arkaya değişikliklerde bir kez planla.
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(seconds: 2), () {
      if (_depo != null) planla(_depo!);
    });
  }

  static const _kanal = AndroidNotificationDetails(
    'hatirlatmalar',
    'Süre ve duruşma hatırlatmaları',
    channelDescription: 'Son günü yaklaşan süreler ve duruşmalar',
    importance: Importance.high,
    priority: Priority.high,
  );
  static const _detay = NotificationDetails(
    android: _kanal,
    windows: WindowsNotificationDetails(),
  );

  /// Bir sürenin bildirim metni.
  static String sureMetni(int kalan) =>
      kalan == 0 ? 'Son gün bugün!' : 'Son güne $kalan gün kaldı';

  Future<void> planla(Depo depo) async {
    if (!_hazir) return;
    if (android) {
      await _androidPlanla(depo);
    } else if (windows) {
      await _windowsGunluk(depo);
    }
  }

  Future<void> _androidPlanla(Depo depo) async {
    await _eklenti.cancelAll();
    if (!await acikMi()) return;
    final simdi = tz.TZDateTime.now(tz.local);
    final bugun = gunBasi(DateTime.now());
    var sayac = 0;
    const sinir = 400;

    Future<void> zamanla(
      DateTime an,
      String baslik,
      String metin,
      String payload,
    ) async {
      if (sayac >= sinir) return;
      final t = tz.TZDateTime(
        tz.local,
        an.year,
        an.month,
        an.day,
        an.hour,
        an.minute,
      );
      if (!t.isAfter(simdi)) return;
      sayac++;
      await _eklenti.zonedSchedule(
        id: sayac,
        title: baslik,
        body: metin,
        scheduledDate: t,
        notificationDetails: _detay,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }

    // Süreler: son günden 7 gün önceden başlayarak her sabah.
    for (final i in depo.bekleyenIsler()) {
      final son = gunBasi(i.sonGun);
      if (son.isBefore(bugun)) continue;
      for (var k = 7; k >= 0; k--) {
        final gun = DateTime(son.year, son.month, son.day - k);
        if (gun.isBefore(bugun)) continue;
        await zamanla(
          DateTime(gun.year, gun.month, gun.day, saat),
          '${i.kesin ? 'Kesin süre: ' : ''}${i.baslik}',
          '${sureMetni(k)} (${gunFmt(son)}) · ${depo.dosyaBasligi(i.dosyaId)}',
          'is:${i.id}',
        );
      }
    }
    // Duruşmalar: bir gün önce 18:00 ve aynı gün sabah 08:00.
    for (final d in depo.durusmalar.where((d) => !d.tamamlandi)) {
      if (d.tarih.isBefore(DateTime.now())) continue;
      final g = d.tarih;
      final metin =
          '${saatFmt(g)} · ${depo.dosyaBasligi(d.dosyaId)}'
          '${d.salon.isNotEmpty ? ' · ${d.salon}' : ''}';
      await zamanla(
        DateTime(g.year, g.month, g.day - 1, 18),
        'Yarın duruşma var',
        metin,
        'dosya:${d.dosyaId}',
      );
      await zamanla(
        DateTime(g.year, g.month, g.day, 8),
        'Bugün duruşma var',
        metin,
        'dosya:${d.dosyaId}',
      );
    }
  }

  /// Windows'ta zamanlanmış bildirim iptal edilemediği için uygulama
  /// açıkken günde bir kez, saat 9'dan sonra gösterilir.
  Future<void> _windowsGunluk(Depo depo, {bool zorla = false}) async {
    if (!_hazir || !await acikMi()) return;
    final prefs = await SharedPreferences.getInstance();
    final bugunMetni = gunFmt(DateTime.now());
    if (!zorla) {
      if (prefs.getString(_sonGosterimAnahtar) == bugunMetni) return;
      if (DateTime.now().hour < saat) return;
    }
    final yaklasan = depo
        .bekleyenIsler()
        .where((i) => kalanGun(i.sonGun) >= 0 && kalanGun(i.sonGun) <= 7)
        .toList();
    final bugunDurusma = depo
        .gunDurusmalari(DateTime.now())
        .where((d) => !d.tamamlandi)
        .toList();
    await prefs.setString(_sonGosterimAnahtar, bugunMetni);
    var id = 1000;
    for (final i in yaklasan.take(5)) {
      await _eklenti.show(
        id: id++,
        title: '${i.kesin ? 'Kesin süre: ' : ''}${i.baslik}',
        body:
            '${sureMetni(kalanGun(i.sonGun))} (${gunFmt(i.sonGun)}) · '
            '${depo.dosyaBasligi(i.dosyaId)}',
        notificationDetails: _detay,
        payload: 'is:${i.id}',
      );
    }
    if (yaklasan.length > 5) {
      await _eklenti.show(
        id: id++,
        title: 'Son günü yaklaşan ${yaklasan.length - 5} süre daha var',
        body: 'Yapılacaklar ekranından görebilirsiniz.',
        notificationDetails: _detay,
        payload: 'yapilacaklar',
      );
    }
    if (bugunDurusma.isNotEmpty) {
      await _eklenti.show(
        id: id++,
        title: 'Bugün ${bugunDurusma.length} duruşma var',
        body: bugunDurusma
            .map((d) => '${saatFmt(d.tarih)} ${depo.dosyaBasligi(d.dosyaId)}')
            .join('\n'),
        notificationDetails: _detay,
        payload: 'dosya:${bugunDurusma.first.dosyaId}',
      );
    }
  }

  /// Ayarlar'daki "Deneme bildirimi" için.
  Future<bool> deneme(Depo depo) async {
    if (!_hazir) return false;
    final ilk = depo.bekleyenIsler().firstOrNull;
    await _eklenti.show(
      id: 999,
      title: ilk == null ? 'Avukat Ajanda' : ilk.baslik,
      body: ilk == null
          ? 'Bildirimler çalışıyor.'
          : '${sureMetni(kalanGun(ilk.sonGun).clamp(0, 999))} · dokununca iş açılır',
      notificationDetails: _detay,
      payload: ilk == null ? '' : 'is:${ilk.id}',
    );
    return true;
  }

  Future<void> windowsHemenGoster(Depo depo) =>
      _windowsGunluk(depo, zorla: true);

  void kapat() => _zamanlayici?.cancel();
}
