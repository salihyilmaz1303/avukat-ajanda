import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../esitleme/giris.dart';
import '../esitleme/google_hata.dart';
import '../models.dart';
import '../store.dart';
import '../surum.dart';
import '../tercihler.dart';
import 'yakala.dart';

/// E-posta (Gmail) ve SMS'teki UETS bildirimlerini düzenli aralıklarla
/// kontrol edip "Tebligat geldi" kayıtları açar.
class TebligatTakipci extends ChangeNotifier {
  TebligatTakipci._();
  static final ornek = TebligatTakipci._();

  static const _sms = MethodChannel('avukat_ajanda/sms');

  Depo? _depo;
  http.Client? _gmail;
  bool calisiyor = false;
  DateTime? sonKontrol;
  String? epostaHata;
  String? smsHata;
  int sonBulunan = 0;
  Timer? _zamanlayici;
  AppLifecycleListener? _yasam;

  /// Yeni açılan kayıtlar için (bildirim göstermek üzere).
  void Function(List<Is>)? yeniKayitlar;

  bool get epostaDestekli => !playSurumu && GoogleIzin.gmail.destekleniyor;
  bool get smsDestekli =>
      !playSurumu && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get epostaBagli => _gmail != null;

  Future<void> baslat(Depo depo) async {
    _depo = depo;
    final t = Tercihler.ornek;
    if (t.epostaTakip && epostaDestekli) {
      try {
        _gmail = await GoogleIzin.gmail.sessizIstemci();
        if (_gmail == null) {
          epostaHata = 'Gmail bağlantısı yenilenmeli (Ayarlar → UETS).';
        }
      } catch (_) {
        epostaHata = 'Gmail bağlantısı yenilenmeli (Ayarlar → UETS).';
      }
    }
    _zamanlayici ??= Timer.periodic(
      const Duration(minutes: 10),
      (_) => kontrolEt(),
    );
    _yasam ??= AppLifecycleListener(onResume: kontrolEt);
    notifyListeners();
    unawaited(kontrolEt());
  }

  Future<void> epostaBaglan() async {
    epostaHata = null;
    notifyListeners();
    try {
      _gmail = await GoogleIzin.gmail.girisYap();
      final p = await SharedPreferences.getInstance();
      // Bağlandığı günden 5 gün öncesine kadarki bildirimler dikkate alınır.
      p.setInt(
        'eposta_baslangic',
        DateTime.now().subtract(const Duration(days: 5)).millisecondsSinceEpoch,
      );
      Tercihler.ornek.epostaTakipAyarla = true;
      await kontrolEt();
    } catch (e) {
      epostaHata = googleHataMetni('Gmail\'e', e);
      notifyListeners();
    }
  }

  Future<void> epostaKes() async {
    Tercihler.ornek.epostaTakipAyarla = false;
    _gmail?.close();
    _gmail = null;
    epostaHata = null;
    await GoogleIzin.gmail.cikisYap();
    notifyListeners();
  }

  Future<bool> smsAc() async {
    if (!smsDestekli) return false;
    try {
      final ok = await _sms.invokeMethod<bool>('izinIste') ?? false;
      if (!ok) {
        smsHata = 'SMS okuma izni verilmedi.';
        notifyListeners();
        return false;
      }
      final p = await SharedPreferences.getInstance();
      p.setInt(
        'sms_baslangic',
        DateTime.now().subtract(const Duration(days: 5)).millisecondsSinceEpoch,
      );
      smsHata = null;
      Tercihler.ornek.smsTakipAyarla = true;
      await kontrolEt();
      return true;
    } catch (e) {
      smsHata = 'SMS okunamıyor: $e';
      notifyListeners();
      return false;
    }
  }

  void smsKapat() {
    Tercihler.ornek.smsTakipAyarla = false;
    smsHata = null;
    notifyListeners();
  }

  Future<void> kontrolEt() async {
    final depo = _depo;
    if (depo == null || calisiyor) return;
    final t = Tercihler.ornek;
    if (!t.epostaTakip && !t.smsTakip) return;
    calisiyor = true;
    notifyListeners();
    final sinyaller = <TebligatSinyali>[];
    try {
      if (t.epostaTakip && _gmail != null) {
        try {
          sinyaller.addAll(await _epostalar(_gmail!));
          epostaHata = null;
        } catch (e) {
          epostaHata = 'E-posta kontrol edilemedi.';
          debugPrint('Gmail: $e');
        }
      }
      if (t.smsTakip && smsDestekli) {
        try {
          sinyaller.addAll(await _smsler());
          smsHata = null;
        } catch (e) {
          smsHata = 'SMS okunamadı.';
          debugPrint('SMS: $e');
        }
      }
      sinyaller.sort((a, b) => a.tarih.compareTo(b.tarih));
      final yeni = <Is>[];
      for (final s in sinyaller) {
        final i = sinyalIsle(depo, s);
        if (i != null) yeni.add(i);
      }
      await islendiIsaretle(sinyaller.map((s) => '${s.kaynak}:${s.kimlik}'));
      sonBulunan = yeni.length;
      sonKontrol = DateTime.now();
      if (yeni.isNotEmpty) yeniKayitlar?.call(yeni);
    } finally {
      calisiyor = false;
      notifyListeners();
    }
  }

  Future<List<TebligatSinyali>> _epostalar(http.Client c) async {
    final api = gmail.GmailApi(c);
    final p = await SharedPreferences.getInstance();
    final baslangic = p.getInt('eposta_baslangic') ?? 0;
    final islenen = await islenenler();
    final l = await api.users.messages.list(
      'me',
      q: Tercihler.ornek.epostaSorgusu,
      maxResults: 30,
    );
    final sonuc = <TebligatSinyali>[];
    for (final m in l.messages ?? const <gmail.Message>[]) {
      final id = m.id;
      if (id == null || islenen.contains('e-posta:$id')) continue;
      final d = await api.users.messages.get(
        'me',
        id,
        format: 'metadata',
        metadataHeaders: ['Subject', 'From'],
      );
      final zaman = int.tryParse(d.internalDate ?? '') ?? 0;
      if (zaman < baslangic) continue;
      String baslik(String ad) =>
          d.payload?.headers
              ?.where((h) => h.name?.toLowerCase() == ad.toLowerCase())
              .firstOrNull
              ?.value ??
          '';
      final metin = '${baslik('Subject')}\n${d.snippet ?? ''}';
      if (!tebligatMetniMi('$metin ${baslik('From')}')) continue;
      sonuc.add(
        TebligatSinyali(
          kaynak: 'e-posta',
          kimlik: id,
          tarih: DateTime.fromMillisecondsSinceEpoch(zaman),
          metin: metin,
        ),
      );
    }
    return sonuc;
  }

  Future<List<TebligatSinyali>> _smsler() async {
    final p = await SharedPreferences.getInstance();
    final baslangic = p.getInt('sms_baslangic') ?? 0;
    final islenen = await islenenler();
    final ham = await _sms.invokeListMethod<Map>('oku', {'sonra': baslangic});
    final sonuc = <TebligatSinyali>[];
    for (final m in ham ?? const <Map>[]) {
      final id = m['id']?.toString() ?? '';
      if (id.isEmpty || islenen.contains('sms:$id')) continue;
      final metin = (m['metin'] ?? '').toString();
      final gonderen = (m['gonderen'] ?? '').toString();
      if (!tebligatMetniMi('$gonderen $metin')) continue;
      sonuc.add(
        TebligatSinyali(
          kaynak: 'sms',
          kimlik: id,
          tarih: DateTime.fromMillisecondsSinceEpoch(
            (m['tarih'] as num?)?.toInt() ?? 0,
          ),
          metin: metin,
        ),
      );
    }
    return sonuc;
  }
}
