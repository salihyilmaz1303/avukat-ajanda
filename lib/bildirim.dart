import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'ofis/veri.dart' show OfisBildirimi;
import 'store.dart';
import 'tarih.dart';
import 'tercihler.dart';

/// Hatırlatmalar (gün ve saatler Ayarlar'dan değiştirilebilir):
/// - Android: süre son gününe N gün kala her sabah, duruşmadan önceki akşam
///   ve duruşma sabahı, taksit vadesinden önce zamanlanmış bildirim.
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
  static int get saat => Tercihler.ornek.bildirimSaati;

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
      Tercihler.ornek.addListener(_degisti);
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

    final t = Tercihler.ornek;
    // Süreler: son günden N gün önceden başlayarak sabahları.
    final gunler = t.sureBildirimGunleri();
    for (final i in depo.bekleyenIsler()) {
      final son = gunBasi(i.sonGun);
      if (son.isBefore(bugun)) continue;
      for (final k in gunler) {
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
    // Duruşmalar: N gün önce akşam ve aynı gün sabah 08:00.
    for (final d in depo.durusmalar.where((d) => !d.tamamlandi)) {
      if (d.tarih.isBefore(DateTime.now())) continue;
      final g = d.tarih;
      final metin =
          '${saatFmt(g)} · ${depo.dosyaBasligi(d.dosyaId)}'
          '${d.salon.isNotEmpty ? ' · ${d.salon}' : ''}';
      if (t.durusmaGunOnce > 0) {
        await zamanla(
          DateTime(
            g.year,
            g.month,
            g.day - t.durusmaGunOnce,
            t.durusmaAksamSaati,
          ),
          t.durusmaGunOnce == 1
              ? 'Yarın duruşma var'
              : '${t.durusmaGunOnce} gün sonra duruşma var',
          metin,
          'dosya:${d.dosyaId}',
        );
      }
      if (t.durusmaSabah) {
        await zamanla(
          DateTime(g.year, g.month, g.day, 8),
          'Bugün duruşma var',
          metin,
          'dosya:${d.dosyaId}',
        );
      }
    }
    // Ücret taksitleri: vadeden N gün önce ve vade günü.
    if (t.odemeHatirlat) {
      for (final (h, ts) in _bekleyenTaksitler(depo)) {
        final v = gunBasi(ts.taksit.vade);
        final metin =
            '${tl(ts.kalan)} · ${depo.dosyaBasligi(h.dosya?.id)}'
            ' · vade ${gunFmt(v)}';
        for (final k in {t.odemeGunOnce, 0}) {
          await zamanla(
            DateTime(v.year, v.month, v.day - k, saat),
            k == 0 ? 'Bugün taksit günü' : 'Taksit vadesine $k gün kaldı',
            metin,
            'dosya:${h.dosya?.id}',
          );
        }
      }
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
    final t = Tercihler.ornek;
    final yaklasan = depo
        .bekleyenIsler()
        .where(
          (i) => kalanGun(i.sonGun) >= 0 && kalanGun(i.sonGun) <= t.sureGunOnce,
        )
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
            '${i.tarihNotu == null ? '' : 'Tarihi kontrol edin · '}'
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
    if (t.odemeHatirlat) {
      final odemeler = _bekleyenTaksitler(depo).where((e) {
        final k = kalanGun(e.$2.taksit.vade);
        return k >= 0 && k <= t.odemeGunOnce;
      }).toList();
      if (odemeler.isNotEmpty) {
        await _eklenti.show(
          id: id++,
          title: 'Vadesi yaklaşan ${odemeler.length} taksit var',
          body: odemeler
              .map(
                (e) =>
                    '${gunFmt(e.$2.taksit.vade)} ${tl(e.$2.kalan)} '
                    '${depo.dosyaBasligi(e.$1.dosya?.id)}',
              )
              .join('\n'),
          notificationDetails: _detay,
          payload: 'dosya:${odemeler.first.$1.dosya?.id}',
        );
      }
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

  List<(DosyaHesabi, TaksitSatiri)> _bekleyenTaksitler(Depo depo) {
    final l = <(DosyaHesabi, TaksitSatiri)>[];
    for (final d in depo.dosyalar.where(
      (d) => !d.arsiv && d.taksitler.isNotEmpty,
    )) {
      final h = depo.hesap(d.id);
      for (final ts in h.taksitDurumlari) {
        if (ts.durum == TaksitDurumu.bekliyor ||
            ts.durum == TaksitDurumu.kismen) {
          l.add((h, ts));
        }
      }
    }
    return l;
  }

  /// E-posta / SMS'ten yakalanan yeni tebligatlar için anında bildirim.
  Future<void> tebligatGeldi(Depo depo, List<Is> l) async {
    if (!_hazir) return;
    var id = 2000;
    for (final i in l.take(5)) {
      await _eklenti.show(
        id: id++,
        title: 'UETS: yeni tebligat',
        body:
            '${i.baslik}${i.tebligTarihi == null ? '' : ' · tebliğ ${gunFmt(i.tebligTarihi!)}'}',
        notificationDetails: _detay,
        payload: 'is:${i.id}',
      );
    }
  }

  /// Ofiste yöneticiye ya da çalışana yeni düşenler.
  Future<void> ofisBildirimi(List<OfisBildirimi> l) async {
    if (!_hazir || !await acikMi()) return;
    var id = 3000;
    for (final b in l.take(4)) {
      await _eklenti.show(
        id: id++,
        title: 'Avukat Ajanda · Ofis',
        body: b.metin,
        notificationDetails: _detay,
        payload: 'ofis:${b.id}',
      );
    }
    if (l.length > 4) {
      await _eklenti.show(
        id: id++,
        title: 'Avukat Ajanda · Ofis',
        body: '${l.length - 4} bildirim daha var',
        notificationDetails: _detay,
        payload: 'ofis:',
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
