import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tarih.dart' show adliTatilUzatmasi;

/// Kullanıcının ayarladığı tercihler. Uygulama açılışında yüklenir.
class Tercihler extends ChangeNotifier {
  Tercihler._();
  static final ornek = Tercihler._();

  SharedPreferences? _p;

  // Bildirimler
  int bildirimSaati = 9; // süre bildirimlerinin saati
  int sureGunOnce = 7; // son günden kaç gün önce başlasın
  bool sureHerGun = true; // false: yalnız ilk gün, son 2 gün ve son gün
  int durusmaGunOnce = 1; // duruşmadan kaç gün önce (akşam)
  int durusmaAksamSaati = 18;
  bool durusmaSabah = true; // duruşma günü sabah 08:00
  bool odemeHatirlat = true; // taksit vadeleri
  int odemeGunOnce = 3;

  // Görünüm
  double yaziOlcegi = 1.0;
  bool animasyonlar = true;
  int acilisSekmesi = 0; // 0 Ana sayfa, 1 Takvim, 2 Dosyalar, 3 Yapılacaklar
  int yaklasanGun = 7; // ana sayfada "yaklaşan süreler" aralığı

  // Güvenlik
  bool kilit = false; // parmak izi / Windows Hello
  bool adliTatil = true; // süreleri adli tatilde uzat
  int kilitDakika = 1; // arka planda bu kadar kaldıysa yeniden sor

  // Otomatik tebligat yakalama
  bool epostaTakip = false;
  bool smsTakip = false;
  String epostaSorgusu = varsayilanEpostaSorgusu;
  static const varsayilanEpostaSorgusu =
      '(UETS OR "elektronik tebligat" OR "e-tebligat") newer_than:14d';

  // UYAP
  static const varsayilanUyap = 'https://avukatbeta.uyap.gov.tr';
  String uyapAdresi = varsayilanUyap;

  // UETS
  static const varsayilanUets = 'https://ptt.etebligat.gov.tr/login';
  String uetsAdresi = varsayilanUets;

  Future<void> yukle() async {
    final p = _p = await SharedPreferences.getInstance();
    bildirimSaati = p.getInt('t_bildirimSaati') ?? bildirimSaati;
    sureGunOnce = p.getInt('t_sureGunOnce') ?? sureGunOnce;
    sureHerGun = p.getBool('t_sureHerGun') ?? sureHerGun;
    durusmaGunOnce = p.getInt('t_durusmaGunOnce') ?? durusmaGunOnce;
    durusmaAksamSaati = p.getInt('t_durusmaAksamSaati') ?? durusmaAksamSaati;
    durusmaSabah = p.getBool('t_durusmaSabah') ?? durusmaSabah;
    odemeHatirlat = p.getBool('t_odemeHatirlat') ?? odemeHatirlat;
    odemeGunOnce = p.getInt('t_odemeGunOnce') ?? odemeGunOnce;
    yaziOlcegi = p.getDouble('t_yaziOlcegi') ?? yaziOlcegi;
    animasyonlar = p.getBool('t_animasyonlar') ?? animasyonlar;
    acilisSekmesi = (p.getInt('t_acilisSekmesi') ?? acilisSekmesi).clamp(0, 3);
    yaklasanGun = p.getInt('t_yaklasanGun') ?? yaklasanGun;
    uetsAdresi = p.getString('t_uetsAdresi') ?? uetsAdresi;
    // 0.3.11 ve 0.3.13'teki eski adresler: kullanıcının verdiği giriş sayfası
    if (uetsAdresi.contains('etebligat.ptt.gov.tr') ||
        RegExp(r'^https?://(www\.)?etebligat\.gov\.tr/?$')
            .hasMatch(uetsAdresi)) {
      uetsAdresi = varsayilanUets;
    }
    uyapAdresi = p.getString('t_uyapAdresi') ?? uyapAdresi;
    kilit = p.getBool('t_kilit') ?? kilit;
    kilitDakika = p.getInt('t_kilitDakika') ?? kilitDakika;
    adliTatil = p.getBool('t_adliTatil') ?? adliTatil;
    adliTatilUzatmasi = adliTatil;
    epostaTakip = p.getBool('t_epostaTakip') ?? epostaTakip;
    smsTakip = p.getBool('t_smsTakip') ?? smsTakip;
    epostaSorgusu = p.getString('t_epostaSorgusu') ?? epostaSorgusu;
  }

  Future<void> _int(String k, int v) async {
    notifyListeners();
    await _p?.setInt('t_$k', v);
  }

  Future<void> _bool(String k, bool v) async {
    notifyListeners();
    await _p?.setBool('t_$k', v);
  }

  set bildirimSaatiAyarla(int v) => _int('bildirimSaati', bildirimSaati = v);
  set sureGunOnceAyarla(int v) => _int('sureGunOnce', sureGunOnce = v);
  set sureHerGunAyarla(bool v) => _bool('sureHerGun', sureHerGun = v);
  set durusmaGunOnceAyarla(int v) => _int('durusmaGunOnce', durusmaGunOnce = v);
  set durusmaAksamSaatiAyarla(int v) =>
      _int('durusmaAksamSaati', durusmaAksamSaati = v);
  set durusmaSabahAyarla(bool v) => _bool('durusmaSabah', durusmaSabah = v);
  set odemeHatirlatAyarla(bool v) => _bool('odemeHatirlat', odemeHatirlat = v);
  set odemeGunOnceAyarla(int v) => _int('odemeGunOnce', odemeGunOnce = v);
  set animasyonlarAyarla(bool v) => _bool('animasyonlar', animasyonlar = v);
  set acilisSekmesiAyarla(int v) => _int('acilisSekmesi', acilisSekmesi = v);
  set yaklasanGunAyarla(int v) => _int('yaklasanGun', yaklasanGun = v);
  set kilitAyarla(bool v) => _bool('kilit', kilit = v);
  set adliTatilAyarla(bool v) {
    adliTatilUzatmasi = v;
    _bool('adliTatil', adliTatil = v);
  }

  set kilitDakikaAyarla(int v) => _int('kilitDakika', kilitDakika = v);
  set epostaTakipAyarla(bool v) => _bool('epostaTakip', epostaTakip = v);
  set smsTakipAyarla(bool v) => _bool('smsTakip', smsTakip = v);
  set epostaSorgusuAyarla(String v) {
    epostaSorgusu = v.trim().isEmpty ? varsayilanEpostaSorgusu : v.trim();
    notifyListeners();
    _p?.setString('t_epostaSorgusu', epostaSorgusu);
  }

  set uyapAdresiAyarla(String v) {
    uyapAdresi = v.trim().isEmpty ? varsayilanUyap : v.trim();
    notifyListeners();
    _p?.setString('t_uyapAdresi', uyapAdresi);
  }

  set uetsAdresiAyarla(String v) {
    uetsAdresi = v.trim().isEmpty ? varsayilanUets : v.trim();
    notifyListeners();
    _p?.setString('t_uetsAdresi', uetsAdresi);
  }

  set yaziOlcegiAyarla(double v) {
    yaziOlcegi = v;
    notifyListeners();
    _p?.setDouble('t_yaziOlcegi', v);
  }

  /// Süre bildiriminin gösterileceği "kalan gün" değerleri (büyükten küçüğe).
  List<int> sureBildirimGunleri() {
    if (sureHerGun) return [for (var k = sureGunOnce; k >= 0; k--) k];
    return {sureGunOnce, 2, 1, 0}.where((k) => k <= sureGunOnce).toList()
      ..sort((a, b) => b.compareTo(a));
  }
}
