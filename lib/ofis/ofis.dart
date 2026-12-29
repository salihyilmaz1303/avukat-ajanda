import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../belge_deposu.dart';
import '../esitleme/esitleyici.dart';
import '../esitleme/giris.dart';
import '../esitleme/google_hata.dart';
import '../store.dart';
import 'alan.dart';
import 'calisan.dart';
import 'drive_alani.dart';
import 'kurallar.dart';
import 'merkez.dart';
import 'veri.dart';

/// Yalnız geliştirici derlemesinde açık (--dart-define=GELISTIRICI=true).
/// Genel sürümlerde bu kod hiç derlenmez.
const gelistirici = bool.fromEnvironment('GELISTIRICI');

enum KullanimTuru { bireysel, yonetici, calisan }

/// Uygulamanın hangi türde kullanıldığı ve ofis eşitlemesi.
class Ofis extends ChangeNotifier {
  Ofis._();
  static final ornek = Ofis._();

  static const _turAnahtari = 'kullanim_turu';
  static const _davetAnahtari = 'ofis_davet';
  static const _okunanAnahtari = 'ofis_okunan';
  static const _denemeAnahtari = 'ofis_deneme';

  late Depo _depo;
  KullanimTuru tur = KullanimTuru.bireysel;

  /// İlk açılış: bireysel mi kurumsal mı sorulacak.
  bool secimGerekli = false;
  Merkez? merkez;
  Calisan? calisan;

  bool calisiyor = false;
  bool baglanmaGerekli = false;
  bool erisimKapali = false;
  String? hata;
  DateTime? sonEsitleme;
  final Set<String> _okunan = {};

  /// Son açılan ekran değişince sekmeler baştan kurulur.
  int surum = 0;

  void Function(List<OfisBildirimi>)? bildirimGoster;

  bool get kurumsal => tur != KullanimTuru.bireysel;
  bool get yonetici => tur == KullanimTuru.yonetici;
  OfisVerisi get veri => merkez?.ofis ?? calisan?.ofis ?? _bos;
  static final _bos = OfisVerisi();
  String get benimId => yonetici ? yoneticiKimligi : calisan?.benimId ?? '';
  String get benimAdim => yonetici ? 'Yönetici' : veri.kisiAdi(benimId);

  Timer? _periyodik, _gecikme;
  AppLifecycleListener? _yasam;
  DateTime? _sonKayit;
  bool _gecis = false;

  /// Uygulama açılırken, depo bireysel veriyle yüklendikten sonra çağrılır.
  Future<void> baslat(Depo depo) async {
    _depo = depo;
    depo.addListener(_depoDegisti);
    final p = await SharedPreferences.getInstance();
    _okunan.addAll(p.getStringList(_okunanAnahtari) ?? const []);
    final t = KullanimTuru.values.asNameMap()[p.getString(_turAnahtari)];
    if (gelistirici && p.getBool(_denemeAnahtari) == true) {
      await _denemeAc(p.getString('ofis_deneme_kim') ?? yoneticiKimligi);
      return;
    }
    if (t == null) {
      // Eskiden beri kullanan kişi sorulmadan bireysel devam eder; türü
      // Ayarlar'dan değiştirebilir.
      secimGerekli = depo.bos;
      if (!depo.bos) await p.setString(_turAnahtari, 'bireysel');
      notifyListeners();
      return;
    }
    if (t == KullanimTuru.bireysel) return;
    await Esitleyici.ornek.duraklat();
    await _yerelAc(t);
    unawaited(_baglan());
  }

  Davet? _davet(SharedPreferences p) {
    final l = p.getStringList(_davetAnahtari);
    return l == null || l.length != 6
        ? null
        : Davet(l[0], l[1], l[2], l[3], l[4], l[5]);
  }

  /// Bağlantı kurulmadan önce cihazdaki son hâli gösterir.
  Future<void> _yerelAc(KullanimTuru t) async {
    tur = t;
    _depo.tamYetki = t == KullanimTuru.yonetici;
    BelgeDeposu.klasorAdi = 'belgeler_ofis_${t.name}';
    await _depo.alanAc(t.name);
    _sonKayit = _depo.sonKayit;
    baglanmaGerekli = true;
    surum++;
    notifyListeners();
  }

  Future<void> _baglan() async {
    try {
      final c = await GoogleIzin.ofis.sessizIstemci();
      if (c == null) {
        baglanmaGerekli = true;
        notifyListeners();
        return;
      }
      final p = await SharedPreferences.getInstance();
      if (yonetici) {
        await _merkezKur(DriveAlani(c), tur.name);
      } else {
        final d = _davet(p);
        if (d == null) return;
        await _calisanKur(DriveAlani(c), tur.name, d);
      }
      baglanmaGerekli = false;
      _zamanla();
      await esitle();
    } catch (e) {
      hata = _hataMetni(e);
      notifyListeners();
    }
  }

  Future<void> _merkezKur(OfisAlani alan, String anahtar) async {
    final m = Merkez(depo: _depo, alan: alan, anahtar: 'ofis_$anahtar');
    await m.yukle();
    m.yeniBildirim = (l) => bildirimGoster?.call(l);
    m.degisti = notifyListeners;
    merkez = m;
    calisan = null;
    BelgeDeposu.uzaktanGetir = _getir(alan);
    BelgeDeposu.uzaktanAc = null;
  }

  Future<void> _calisanKur(OfisAlani alan, String anahtar, Davet d) async {
    final c = Calisan(
      depo: _depo,
      alan: alan,
      anahtar: 'ofis_$anahtar',
      kutu: d,
    );
    await c.yukle();
    c.yeniBildirim = (l) => bildirimGoster?.call(l);
    c.red = (m) {
      redler.insert(0, m);
      if (redler.length > 20) redler.removeLast();
    };
    c.degisti = notifyListeners;
    calisan = c;
    merkez = null;
    final deneme = alan.baglanti('') == null;
    BelgeDeposu.uzaktanGetir = deneme ? _getir(alan) : null;
    // Çalışan PDF'yi, ona açılan klasörden kendi Google hesabıyla açar.
    BelgeDeposu.uzaktanAc = (ad) async {
      final id = _uzakId(ad);
      final adres = id == null ? null : alan.baglanti(id);
      return adres != null &&
          await launchUrl(
            Uri.parse(adres),
            mode: LaunchMode.externalApplication,
          );
    };
  }

  /// Yöneticinin kabul etmediği değişiklikler (yeniden eskiye).
  final List<String> redler = [];

  String? _uzakId(String ad) =>
      _depo.belgeler.where((b) => b.dosyaAdi == ad).firstOrNull?.uzakId;

  Future<Uint8List?> Function(String) _getir(OfisAlani alan) => (ad) async {
    final id = _uzakId(ad);
    return id == null ? null : alan.oku(id);
  };

  void _zamanla() {
    _periyodik ??= Timer.periodic(const Duration(seconds: 45), (_) => esitle());
    _yasam ??= AppLifecycleListener(onResume: esitle);
  }

  void _depoDegisti() {
    if (!kurumsal || _gecis || _depo.sonKayit == _sonKayit) return;
    _sonKayit = _depo.sonKayit;
    _yakinda();
  }

  void _yakinda() {
    if (merkez == null && calisan == null) return;
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(seconds: 3), esitle);
  }

  Future<void>? _tur;
  bool _tekrar = false;

  Future<void> esitle() async {
    if (_gecis || (merkez == null && calisan == null)) return;
    if (_tur != null) {
      _tekrar = true;
      return _tur;
    }
    calisiyor = true;
    notifyListeners();
    final t = _tur = _esitle();
    await t;
    _tur = null;
    calisiyor = false;
    notifyListeners();
    if (_tekrar) {
      _tekrar = false;
      _yakinda();
    }
  }

  Future<void> _esitle() async {
    try {
      if (merkez != null) await merkez!.dongu();
      if (calisan != null) {
        await calisan!.dongu();
        // Deneme ofisinde yöneticinin uygulaması da bu cihazda çalışır.
        if (gelistirici && _arkaMerkez != null) {
          await _arkaMerkez!.dongu();
          await calisan!.dongu();
        }
      }
      hata = null;
      sonEsitleme = DateTime.now();
    } on ErisimKapatildi {
      await _erisimBitti();
    } catch (e) {
      debugPrint('Ofis eşitleme: $e');
      final k = e.toString().toLowerCase();
      if (k.contains('401') ||
          k.contains('invalid_grant') ||
          k.contains('access was denied')) {
        baglanmaGerekli = true;
        hata = 'Google oturumu sona erdi. Yeniden bağlanın.';
      } else {
        hata = _hataMetni(e);
      }
    }
  }

  static String _hataMetni(Object e) => switch (e) {
    ErisimYok() =>
      'Ofisin Drive dosyalarına ulaşılamıyor. Doğru Google hesabıyla '
          'bağlandığınızdan emin olun.',
    SocketException() ||
    TimeoutException() => 'İnternet yok; değişiklikler bağlanınca gönderilir.',
    _ => 'Eşitlenemedi: $e',
  };

  /// Yönetici erişimi kapattı: ofis verisi bu cihazdan silinir.
  Future<void> _erisimBitti() async {
    await calisan?.unut();
    calisan = null;
    erisimKapali = true;
    _gecis = true;
    _depo.jsondanYukle('{}');
    _gecis = false;
    try {
      await BelgeDeposu.klasoruSil();
    } catch (_) {}
  }

  // --------------------------------------------------------- Kurulum

  Future<void> bireyselSec() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_turAnahtari, KullanimTuru.bireysel.name);
    secimGerekli = false;
    notifyListeners();
  }

  /// Yönetici: Google ile bağlanır; ofis varsa açar, yoksa kurar.
  Future<void> ofisKur(String ad) async {
    final c = await GoogleIzin.ofis.girisYap();
    await _birak();
    await _yerelAc(KullanimTuru.yonetici);
    await _merkezKur(DriveAlani(c), tur.name);
    await merkez!.kur(ad);
    await _kuruldu();
  }

  /// Çalışan: davet metnindeki kutuya bağlanır.
  Future<void> ofiseKatil(Davet d) async {
    final c = await GoogleIzin.ofis.secerekGiris(d.dosyalar);
    final p = await SharedPreferences.getInstance();
    if (!listEquals(p.getStringList(_davetAnahtari), d.toJson())) {
      await _ofisiSil(KullanimTuru.calisan);
      await p.setStringList(_davetAnahtari, d.toJson());
    }
    await _birak();
    erisimKapali = false;
    await _yerelAc(KullanimTuru.calisan);
    await _calisanKur(DriveAlani(c), tur.name, d);
    await _kuruldu();
  }

  Future<void> _kuruldu() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_turAnahtari, tur.name);
    secimGerekli = false;
    baglanmaGerekli = false;
    _zamanla();
    notifyListeners();
    await esitle();
  }

  /// Google oturumu bittiyse aynı ofise yeniden bağlanır.
  Future<void> yenidenBaglan() async {
    try {
      hata = null;
      if (yonetici) {
        await GoogleIzin.ofis.girisYap();
      } else {
        final d = _davet(await SharedPreferences.getInstance());
        if (d == null) return;
        await GoogleIzin.ofis.secerekGiris(d.dosyalar);
      }
      await _baglan();
    } catch (e) {
      hata = googleHataMetni('Google hesabına', e);
      notifyListeners();
    }
  }

  Future<void> _birak() async {
    _gecis = true;
    _gecikme?.cancel();
    _periyodik?.cancel();
    _periyodik = null;
    await _tur;
    await Esitleyici.ornek.duraklat();
    merkez = null;
    calisan = null;
    _arkaMerkez = null;
    hata = null;
    redler.clear();
    BelgeDeposu.uzaktanGetir = null;
    BelgeDeposu.uzaktanAc = null;
    _gecis = false;
  }

  /// Bireysel kayıtlara döner. Ofis verisi Drive'da ve bu cihazda kalır.
  Future<void> bireyseleDon() async {
    await _birak();
    tur = KullanimTuru.bireysel;
    _depo.tamYetki = true;
    BelgeDeposu.klasorAdi = 'belgeler';
    await _depo.alanAc(null);
    final p = await SharedPreferences.getInstance();
    await p.setString(_turAnahtari, tur.name);
    await p.remove(_denemeAnahtari);
    baglanmaGerekli = false;
    erisimKapali = false;
    surum++;
    notifyListeners();
    await Esitleyici.ornek.surdur();
  }

  /// Daha önce kullanılan ofis (varsa), bireyselden geri dönmek için.
  Future<KullanimTuru?> oncekiOfis() async {
    final p = await SharedPreferences.getInstance();
    if (p.getString('ofis_yonetici_ana') != null) return KullanimTuru.yonetici;
    return _davet(p) == null ? null : KullanimTuru.calisan;
  }

  Future<void> ofiseDon(KullanimTuru t) async {
    await _birak();
    await _yerelAc(t);
    final p = await SharedPreferences.getInstance();
    await p.setString(_turAnahtari, t.name);
    await _baglan();
  }

  /// Ofisi bu cihazdan kaldırır (Drive'daki veri durur).
  Future<void> ofistenCik() async {
    final t = tur;
    if (t == KullanimTuru.bireysel) return;
    await bireyseleDon();
    await _ofisiSil(t);
    await GoogleIzin.ofis.cikisYap();
  }

  Future<void> _ofisiSil(KullanimTuru t) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('ofis_veri_${t.name}');
    if (t == KullanimTuru.calisan) await p.remove(_davetAnahtari);
    for (final k in p.getKeys().toList()) {
      if (k.startsWith('ofis_${t.name}_')) await p.remove(k);
    }
    final once = BelgeDeposu.klasorAdi;
    BelgeDeposu.klasorAdi = 'belgeler_ofis_${t.name}';
    try {
      await BelgeDeposu.klasoruSil();
    } catch (_) {}
    BelgeDeposu.klasorAdi = once;
  }

  /// Bireysel kayıtları (belgeleriyle) ofise kopyalar. Aynı kimlikli kayıt
  /// varsa ofisteki korunur; bireysel veri olduğu gibi kalır.
  Future<int> bireyseliAktar() async {
    if (!yonetici) return 0;
    final p = await SharedPreferences.getInstance();
    final b = Depo();
    await b.alanAc(null);
    final hedef = _depo.toJson(), kaynak = b.toJson();
    var n = 0;
    for (final t in [...calisanListeleri, 'tahsilatlar']) {
      final l = kayitListesi(hedef, t);
      final var_ = {for (final k in l) k['id']};
      for (final k in kayitListesi(kaynak, t)) {
        if (var_.contains(k['id'])) continue;
        l.add(k);
        if (t == 'dosyalar') n++;
      }
    }
    for (final x in b.belgeler) {
      BelgeDeposu.klasorAdi = 'belgeler';
      final v = await BelgeDeposu.varMi(x.dosyaAdi)
          ? await BelgeDeposu.oku(x.dosyaAdi)
          : null;
      BelgeDeposu.klasorAdi = 'belgeler_ofis_${tur.name}';
      if (v != null) await BelgeDeposu.yaz(x.dosyaAdi, v);
    }
    await p.setBool('ofis_aktarildi', true);
    _depo.jsondanYukle(jsonEncode(hedef));
    return n;
  }

  Future<int> bireyselDosyaSayisi() async {
    final b = Depo();
    await b.alanAc(null);
    return b.dosyalar.length;
  }

  // ------------------------------------------------- Yönetici işlemleri

  Future<T?> islem<T>(T Function(Kurallar) f) async {
    final m = merkez;
    if (m == null) return null;
    final r = await m.islem(f);
    _yakinda();
    return r;
  }

  Future<Uye> uyeEkle(String ad, String eposta) async {
    final u = await merkez!.uyeEkle(ad, eposta);
    _yakinda();
    return u;
  }

  String davetMetni(Uye u) =>
      'Avukat Ajanda: ${veri.ad} ofisine davet\n\n'
      '1. Avukat Ajanda\'yı kurun ve açın.\n'
      '2. "Davetle katıl"ı seçip bu mesajın tamamını yapıştırın. Uygulama '
      'zaten kuruluysa: Ayarlar → Kullanım türü → Davetle katıl.\n'
      '3. ${u.eposta} hesabıyla Google\'a girin ve çıkan 3 dosyayı seçip '
      'onaylayın.\n\n${Davet.kod(veri.ad, u)}';

  Future<void> uyeAktif(Uye u, bool aktif) =>
      aktif ? merkez!.uyeAc(u) : merkez!.uyeKapat(u);

  Future<void> gorevDurumu(String id, GorevDurumu d, {String? yanit}) async {
    final g = veri.gorevler.where((g) => g.id == id).firstOrNull;
    if (g == null) return;
    if (yonetici) {
      await islem((k) => k.gorevDurumu(g, d, yanit: yanit));
    } else {
      await calisan?.gorevDurumu(g, d, yanit ?? g.yanit);
      _yakinda();
    }
  }

  // --------------------------------------------------------- Bildirimler

  List<OfisBildirimi> get bildirimler => [
    for (final b in veri.bildirimler)
      if (b.alici == benimId) b,
  ];
  bool okundu(OfisBildirimi b) => _okunan.contains(b.id);
  int get okunmamis => bildirimler.where((b) => !okundu(b)).length;

  Future<void> okunduYap(Iterable<OfisBildirimi> l) async {
    final once = _okunan.length;
    _okunan.addAll(l.map((b) => b.id));
    if (_okunan.length == once) return;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    final x = _okunan.toList();
    await p.setStringList(
      _okunanAnahtari,
      x.length > 1500 ? x.sublist(x.length - 1500) : x,
    );
  }

  /// Yönetici kararı bekleyen tebligat sayısı.
  int get bekleyenTebligat => !yonetici
      ? 0
      : _depo.isler
            .where(
              (i) =>
                  !i.tamamlandi &&
                  (i.uetsTarihi != null || i.kaynak != null) &&
                  veri.karar(i.id) == null,
            )
            .length;

  // ------------------------------------------------- Geliştirici sürümü

  Merkez? _arkaMerkez;
  BellekDrive? _denemeDrive;
  String denemeKimligi = '';
  bool get denemede => gelistirici && denemeKimligi.isNotEmpty;

  Future<File> _denemeDosyasi() async => File(
    '${(await getApplicationSupportDirectory()).path}'
    '${Platform.pathSeparator}deneme_ofisi.json',
  );

  /// İnternetsiz deneme ofisinde [kim] olarak görünür (yönetici ya da bir
  /// çalışan). Gerçek veriye dokunmaz.
  Future<void> _denemeAc(String kim) async {
    if (!gelistirici) return;
    await _birak();
    await Esitleyici.ornek.duraklat();
    final p = await SharedPreferences.getInstance();
    final f = await _denemeDosyasi();
    final d = _denemeDrive ??= await f.exists()
        ? BellekDrive.fromJson(await f.readAsString())
        : BellekDrive('yonetici@deneme');
    d.degisti = () => f.writeAsStringSync(d.jsonMetni());

    // Yönetici tarafı: ya ekranda ya da arka planda.
    final ekranda = kim == yoneticiKimligi;
    final md = ekranda ? _depo : Depo();
    BelgeDeposu.klasorAdi = 'belgeler_deneme';
    if (!ekranda) await md.alanAc('deneme_yonetici');
    tur = ekranda ? KullanimTuru.yonetici : KullanimTuru.calisan;
    _depo.tamYetki = ekranda;
    await _depo.alanAc(ekranda ? 'deneme_yonetici' : 'deneme_$kim');
    final alan = d.hesap(d.sahip);
    final Merkez m;
    if (ekranda) {
      await _merkezKur(alan, 'deneme_yonetici');
      m = merkez!;
    } else {
      m = Merkez(depo: md, alan: alan, anahtar: 'ofis_deneme_yonetici');
      await m.yukle();
    }
    if (m.anaId == null) {
      if (md.bos) md.ornekVeriYukle();
      await m.kur('Deneme Hukuk Bürosu');
      final e = await m.uyeEkle('Av. Elif (deneme)', 'elif@deneme');
      await m.uyeEkle('Stj. Kaan (deneme)', 'kaan@deneme');
      final ilk = md.dosyalar.first.id;
      await m.islem((k) {
        k.ata(ilk, e.id);
        k.gorevKaydet(
          Gorev(
            id: yeniId(),
            baslik: 'Dava dilekçesi yaz',
            aciklama: 'Taslağı dosyanın Belgeler sekmesine ekleyin.',
            atanan: e.id,
            dosyaId: ilk,
            sonGun: DateTime.now().add(const Duration(days: 5)),
          ),
        );
      });
    }
    await m.dongu();
    if (!ekranda) {
      _arkaMerkez = m;
      final u = m.ofis.uye(kim)!;
      await _calisanKur(
        d.hesap(u.eposta),
        'deneme_$kim',
        Davet(m.ofis.ad, u.ad, u.eposta, u.gelen, u.giden, u.paket),
      );
    }
    denemeKimligi = kim;
    denemeUyeleri = [
      for (final u in m.ofis.uyeler)
        if (u.aktif) u,
    ];
    await p.setBool(_denemeAnahtari, true);
    await p.setString('ofis_deneme_kim', kim);
    secimGerekli = false;
    baglanmaGerekli = false;
    erisimKapali = false;
    surum++;
    _zamanla();
    notifyListeners();
    await esitle();
  }

  List<Uye> denemeUyeleri = [];

  Future<void> denemeyeGec(String kim) => _denemeAc(kim);

  Future<void> denemedenCik() async {
    if (!gelistirici) return;
    denemeKimligi = '';
    await bireyseleDon();
  }

  @visibleForTesting
  void testKur({
    required KullanimTuru t,
    Merkez? m,
    Calisan? c,
    Depo? depo,
    bool secim = false,
  }) {
    tur = t;
    merkez = m;
    calisan = c;
    m?.degisti = notifyListeners;
    c?.degisti = notifyListeners;
    secimGerekli = secim;
    if (depo != null) _depo = depo;
    surum++;
    notifyListeners();
  }
}
