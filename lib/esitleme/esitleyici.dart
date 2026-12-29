import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../belge_deposu.dart';
import '../oto_yedek.dart';
import '../store.dart';
import 'birlestir.dart';
import 'giris.dart';
import 'google_hata.dart';

const _veriAdi = 'avukat_ajanda_veri.json';
const _belgeOnEki = 'belge_';
const _tabanAnahtari = 'drive_taban_v1';
const _sonAnahtari = 'drive_son_esitleme';

/// Telefon ve bilgisayar arasında Google Drive (uygulamaya özel gizli klasör)
/// üzerinden eşitleme.
class Esitleyici extends ChangeNotifier {
  Esitleyici._();
  static final ornek = Esitleyici._();

  Depo? _depo;
  http.Client? _istemci;
  bool calisiyor = false;
  bool baglanmaGerekli = false;
  DateTime? sonEsitleme;
  String? hata;
  bool _uyguluyor = false;
  bool _tekrar = false;
  DateTime? _sonGorulenKayit;
  Timer? _gecikme;
  Timer? _periyodik;
  AppLifecycleListener? _yasam;

  bool _durakli = false;

  /// Ofis modunda bireysel Drive eşitlemesi durur: ofis verisi kişisel
  /// Drive klasörüne karışmasın. Süren tur varsa bitmesini bekler.
  Future<void> duraklat() async {
    _durakli = true;
    _gecikme?.cancel();
    while (calisiyor) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> surdur() async {
    _durakli = false;
    final d = _depo;
    if (d == null) return;
    _sonGorulenKayit = d.sonKayit;
    if (_istemci != null) unawaited(esitle());
  }

  bool get destekleniyor => DriveGiris.destekleniyor;
  bool get bagli => _istemci != null;

  Future<void> baslat(Depo depo) async {
    _depo = depo;
    if (!destekleniyor) return;
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_sonAnahtari);
    sonEsitleme = s == null ? null : DateTime.tryParse(s);
    depo.addListener(_depoDegisti);
    _sonGorulenKayit = depo.sonKayit;
    try {
      _istemci = await DriveGiris.sessizIstemci();
      baglanmaGerekli = _istemci == null && p.getBool('drive_bagli') == true;
    } catch (_) {
      baglanmaGerekli = p.getBool('drive_bagli') == true;
    }
    notifyListeners();
    if (_istemci != null) {
      _zamanlayicilar();
      unawaited(esitle());
    }
  }

  void _zamanlayicilar() {
    _periyodik ??= Timer.periodic(const Duration(minutes: 3), (_) => esitle());
    _yasam ??= AppLifecycleListener(onResume: () => esitle());
  }

  void _depoDegisti() {
    final d = _depo;
    if (d == null || _uyguluyor || _durakli || _istemci == null) return;
    if (d.sonKayit == _sonGorulenKayit) return;
    _sonGorulenKayit = d.sonKayit;
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(seconds: 5), esitle);
  }

  /// Kullanıcıdan izin alır ve ilk eşitlemeyi yapar.
  Future<void> baglan() async {
    hata = null;
    notifyListeners();
    try {
      _istemci = await DriveGiris.girisYap();
      baglanmaGerekli = false;
      _zamanlayicilar();
      notifyListeners();
      await esitle();
    } catch (e) {
      hata = googleHataMetni('Google hesabına', e);
      notifyListeners();
    }
  }

  Future<void> kes() async {
    _gecikme?.cancel();
    _periyodik?.cancel();
    _periyodik = null;
    _istemci?.close();
    _istemci = null;
    baglanmaGerekli = false;
    await DriveGiris.cikisYap();
    final p = await SharedPreferences.getInstance();
    await p.remove(_tabanAnahtari);
    notifyListeners();
  }

  Future<void> esitle() async {
    final depo = _depo;
    if (depo == null || _durakli) return;
    if (calisiyor) {
      _tekrar = true;
      return;
    }
    if (_istemci == null) return;
    calisiyor = true;
    hata = null;
    notifyListeners();
    try {
      await _esitle(depo, drive.DriveApi(_istemci!));
      sonEsitleme = DateTime.now();
      final p = await SharedPreferences.getInstance();
      await p.setString(_sonAnahtari, sonEsitleme!.toIso8601String());
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status == 401 || e.status == 403) {
        // Android'de belirteç bayatlamış olabilir: sessizce yenilemeyi dene.
        final yeni = await DriveGiris.sessizIstemci().catchError((_) => null);
        if (yeni != null) {
          _istemci = yeni;
          _tekrar = true;
        } else {
          baglanmaGerekli = true;
          hata = 'Google oturumu sona erdi. Yeniden bağlanın.';
        }
      } else {
        hata = 'Eşitleme hatası: ${e.message}';
      }
    } catch (e) {
      hata = 'Eşitlenemedi (internet bağlantısını kontrol edin).';
      debugPrint('Eşitleme: $e');
    } finally {
      calisiyor = false;
      notifyListeners();
    }
    if (_tekrar) {
      _tekrar = false;
      unawaited(esitle());
    }
  }

  Future<void> _esitle(Depo depo, drive.DriveApi api) async {
    // 1) Drive'daki dosyaların listesi
    final uzakDosyalar = <String, String>{}; // ad -> id
    String? sayfa;
    do {
      final l = await api.files.list(
        spaces: 'appDataFolder',
        pageSize: 1000,
        pageToken: sayfa,
        $fields: 'nextPageToken, files(id, name)',
      );
      for (final f in l.files ?? const <drive.File>[]) {
        if (f.name != null && f.id != null) uzakDosyalar[f.name!] = f.id!;
      }
      sayfa = l.nextPageToken;
    } while (sayfa != null);

    // 2) Veriyi indir ve birleştir
    Map<String, dynamic> uzak = {};
    final veriId = uzakDosyalar[_veriAdi];
    if (veriId != null) {
      final metin = utf8.decode(await _indir(api, veriId));
      uzak = jsonDecode(metin) as Map<String, dynamic>;
    }
    final p = await SharedPreferences.getInstance();
    final tabanHam = p.getString(_tabanAnahtari);
    final taban = tabanHam == null
        ? null
        : jsonDecode(tabanHam) as Map<String, dynamic>;
    if (taban == null) await OtoYedek.al(depo, 'esitleme-oncesi');
    final yerel = jsonDecode(jsonEncode(depo.toJson())) as Map<String, dynamic>;
    final birlesik = ucYolluBirlestir(taban, yerel, uzak);
    final imza = icerikImzasi(birlesik);

    if (imza != icerikImzasi(yerel)) {
      _uyguluyor = true;
      try {
        depo.jsondanYukle(jsonEncode(birlesik));
        _sonGorulenKayit = depo.sonKayit;
      } finally {
        _uyguluyor = false;
      }
    }
    if (veriId == null || imza != icerikImzasi(uzak)) {
      final bayt = utf8.encode(jsonEncode(depo.toJson()));
      await _yukle(api, _veriAdi, Uint8List.fromList(bayt), veriId);
    }
    await p.setString(_tabanAnahtari, imza);

    // 3) Belgeler (PDF vb.)
    if (!BelgeDeposu.destekleniyor) return;
    final gerekli = <String>{};
    for (final b in depo.belgeler) {
      final ad = '$_belgeOnEki${b.dosyaAdi}';
      gerekli.add(ad);
      final yerelde = await BelgeDeposu.varMi(b.dosyaAdi);
      final uzakta = uzakDosyalar.containsKey(ad);
      if (yerelde && !uzakta) {
        final v = await BelgeDeposu.oku(b.dosyaAdi);
        if (v != null) await _yukle(api, ad, v, null);
      } else if (!yerelde && uzakta) {
        await BelgeDeposu.yaz(b.dosyaAdi, await _indir(api, uzakDosyalar[ad]!));
      }
    }
    // Silinen belgelerin Drive'daki kopyaları
    for (final e in uzakDosyalar.entries) {
      if (e.key.startsWith(_belgeOnEki) && !gerekli.contains(e.key)) {
        try {
          await api.files.delete(e.value);
        } catch (_) {}
      }
    }
  }

  Future<Uint8List> _indir(drive.DriveApi api, String id) async {
    final m = await api.files.get(
      id,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final b = BytesBuilder(copy: false);
    await for (final parca in m.stream) {
      b.add(parca);
    }
    return b.takeBytes();
  }

  Future<void> _yukle(
    drive.DriveApi api,
    String ad,
    Uint8List veri,
    String? id,
  ) async {
    final media = drive.Media(Stream.value(veri), veri.length);
    if (id == null) {
      await api.files.create(
        drive.File(name: ad, parents: ['appDataFolder']),
        uploadMedia: media,
        $fields: 'id',
      );
    } else {
      await api.files.update(drive.File(), id, uploadMedia: media);
    }
  }
}
