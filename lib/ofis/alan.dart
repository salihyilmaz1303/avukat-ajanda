import 'dart:convert';
import 'dart:typed_data';

/// Ortak verinin durduğu yer. Bugün yöneticinin Google Drive'ı; ileride ofis
/// sunucusu ya da yerel ağ klasörü aynı arayüzle eklenebilir.
abstract class OfisAlani {
  Future<String> dosyaOlustur(
    String ad,
    Uint8List veri, {
    String? klasor,
    bool ana = false,
  });
  Future<String> klasorOlustur(String ad, {String? ust});
  Future<Uint8List> oku(String id);
  Future<void> yaz(String id, Uint8List veri);

  /// İçerik değiştikçe değişen damga.
  Future<String> damga(String id);
  Future<void> paylas(String id, String eposta, {bool yazabilir = false});
  Future<void> paylasimiKaldir(String id, String eposta);
  Future<void> sil(String id);

  /// Bu hesapta daha önce kurulmuş ofisin ana dosyası.
  Future<String?> anaDosya();

  /// Belgenin tarayıcıda açılacağı adres (yoksa null).
  String? baglanti(String id);
}

/// Erişim yok ya da dosya silinmiş.
class ErisimYok implements Exception {
  @override
  String toString() => 'Dosyaya erişim yok.';
}

class _BellekDosyasi {
  Uint8List veri;
  final String? ust;
  final bool ana;
  int surum;
  final Map<String, bool> paylasilan; // e-posta -> yazabilir
  _BellekDosyasi(this.veri, this.ust, this.ana, [this.surum = 1, Map? p])
    : paylasilan = Map<String, bool>.from(p ?? const {});
}

/// İnternetsiz deneme ofisi ve testler için Drive taklidi. Paylaşım kuralları
/// Drive'daki gibi uygulanır: paylaşılmayan dosya okunamaz.
class BellekDrive {
  final String sahip;
  final Map<String, _BellekDosyasi> _d = {};
  int _sira = 0;
  void Function()? degisti;
  BellekDrive(this.sahip);

  OfisAlani hesap(String eposta) => _BellekAlani(this, eposta);

  bool _izin(String id, String eposta, {bool yaz = false}) {
    if (eposta == sahip) return true;
    for (_BellekDosyasi? f = _d[id]; f != null; f = _d[f.ust]) {
      final p = f.paylasilan[eposta];
      if (p != null && (!yaz || p)) return true;
    }
    return false;
  }

  String jsonMetni() => jsonEncode({
    'sahip': sahip,
    'sira': _sira,
    'd': {
      for (final e in _d.entries)
        e.key: {
          'v': base64Encode(e.value.veri),
          'u': e.value.ust,
          'a': e.value.ana,
          's': e.value.surum,
          'p': e.value.paylasilan,
        },
    },
  });

  factory BellekDrive.fromJson(String metin) {
    final j = jsonDecode(metin) as Map<String, dynamic>;
    final b = BellekDrive(j['sahip'])..sira = j['sira'];
    (j['d'] as Map).forEach((k, v) {
      b._d[k] = _BellekDosyasi(
        base64Decode(v['v']),
        v['u'],
        v['a'],
        v['s'],
        v['p'],
      );
    });
    return b;
  }
  set sira(int v) => _sira = v;
}

class _BellekAlani implements OfisAlani {
  final BellekDrive b;
  final String eposta;
  _BellekAlani(this.b, this.eposta);

  _BellekDosyasi _al(String id, {bool yaz = false}) {
    final f = b._d[id];
    if (f == null || !b._izin(id, eposta, yaz: yaz)) throw ErisimYok();
    return f;
  }

  void _sahipMi() {
    if (eposta != b.sahip) throw ErisimYok();
  }

  @override
  Future<String> dosyaOlustur(
    String ad,
    Uint8List veri, {
    String? klasor,
    bool ana = false,
  }) async {
    _sahipMi();
    final id = 'b${++b._sira}';
    b._d[id] = _BellekDosyasi(veri, klasor, ana);
    b.degisti?.call();
    return id;
  }

  @override
  Future<String> klasorOlustur(String ad, {String? ust}) =>
      dosyaOlustur(ad, Uint8List(0), klasor: ust);

  @override
  Future<Uint8List> oku(String id) async => _al(id).veri;

  @override
  Future<void> yaz(String id, Uint8List veri) async {
    _al(id, yaz: true)
      ..veri = veri
      ..surum += 1;
    b.degisti?.call();
  }

  @override
  Future<String> damga(String id) async => '${_al(id).surum}';

  @override
  Future<void> paylas(
    String id,
    String eposta, {
    bool yazabilir = false,
  }) async {
    _sahipMi();
    _al(id).paylasilan[eposta] = yazabilir;
    b.degisti?.call();
  }

  @override
  Future<void> paylasimiKaldir(String id, String eposta) async {
    _sahipMi();
    b._d[id]?.paylasilan.remove(eposta);
    b.degisti?.call();
  }

  @override
  Future<void> sil(String id) async {
    _sahipMi();
    b._d.remove(id);
    b.degisti?.call();
  }

  @override
  Future<String?> anaDosya() async => eposta != b.sahip
      ? null
      : b._d.entries.where((e) => e.value.ana).firstOrNull?.key;

  @override
  String? baglanti(String id) => null;
}
