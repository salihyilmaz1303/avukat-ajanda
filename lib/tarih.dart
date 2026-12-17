import 'package:intl/intl.dart';

final _gun = DateFormat('dd.MM.yyyy', 'tr_TR');
final _saat = DateFormat('HH:mm', 'tr_TR');
final _gunAdi = DateFormat('EEEE', 'tr_TR');
final _uzun = DateFormat('d MMMM yyyy, EEEE', 'tr_TR');
final _ayYil = DateFormat('MMMM yyyy', 'tr_TR');

String gunFmt(DateTime d) => _gun.format(d);
String saatFmt(DateTime d) => _saat.format(d);
String gunSaatFmt(DateTime d) => '${_gun.format(d)} ${_saat.format(d)}';
String gunAdiFmt(DateTime d) => _gunAdi.format(d);
String uzunFmt(DateTime d) => _uzun.format(d);
String ayYilFmt(DateTime d) => _ayYil.format(d);

DateTime gunBasi(DateTime d) => DateTime(d.year, d.month, d.day);
bool ayniGun(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Bugünden bu tarihe kaç gün var (negatif: geçmiş).
int kalanGun(DateTime d, {DateTime? simdi}) =>
    (gunBasi(d).difference(gunBasi(simdi ?? DateTime.now())).inHours / 24)
        .round();

String kalanGunMetni(DateTime d) {
  final k = kalanGun(d);
  if (k == 0) return 'Bugün';
  if (k == 1) return 'Yarın';
  if (k == -1) return 'Dün';
  if (k < 0) return '${-k} gün gecikti';
  return '$k gün kaldı';
}

/// Sabit tarihli resmi tatiller (ay, gün).
const _sabitTatiller = [
  (1, 1), // Yılbaşı
  (4, 23), // Ulusal Egemenlik ve Çocuk Bayramı
  (5, 1), // Emek ve Dayanışma Günü
  (5, 19), // Atatürk'ü Anma, Gençlik ve Spor Bayramı
  (7, 15), // Demokrasi ve Milli Birlik Günü
  (8, 30), // Zafer Bayramı
  (10, 29), // Cumhuriyet Bayramı
];

/// Dini bayramlar (tam gün). Her yıl için Diyanet takviminden eklenmeli.
final _diniBayramlar = <DateTime>[
  // 2026 Ramazan Bayramı
  DateTime(2026, 3, 20), DateTime(2026, 3, 21), DateTime(2026, 3, 22),
  // 2026 Kurban Bayramı
  DateTime(2026, 5, 27), DateTime(2026, 5, 28), DateTime(2026, 5, 29),
  DateTime(2026, 5, 30),
  // 2027 Ramazan Bayramı
  DateTime(2027, 3, 9), DateTime(2027, 3, 10), DateTime(2027, 3, 11),
  // 2027 Kurban Bayramı
  DateTime(2027, 5, 16), DateTime(2027, 5, 17), DateTime(2027, 5, 18),
  DateTime(2027, 5, 19),
];

bool resmiTatilMi(DateTime d) {
  if (_sabitTatiller.any((t) => t.$1 == d.month && t.$2 == d.day)) return true;
  return _diniBayramlar.any((b) => ayniGun(b, d));
}

bool isGunuMu(DateTime d) =>
    d.weekday != DateTime.saturday &&
    d.weekday != DateTime.sunday &&
    !resmiTatilMi(d);

/// Adli tatil: 20 Temmuz – 31 Ağustos.
bool adliTatilMi(DateTime d) => (d.month == 7 && d.day >= 20) || d.month == 8;

/// Adli tatile denk gelen süreleri uzat (Ayarlar'dan kapatılabilir).
bool adliTatilUzatmasi = true;

class SureSonucu {
  final DateTime sonGun;
  final DateTime hamSonGun;
  final bool kaydirildi;
  final bool adliTatil;

  /// Adli tatil nedeniyle uzatıldıysa yasal dayanak (HMK 104 / CMK 331).
  final String? uzatma;
  SureSonucu(
    this.sonGun,
    this.hamSonGun,
    this.kaydirildi,
    this.adliTatil, {
    this.uzatma,
  });
}

/// Tebliğ tarihine süreyi ekler; son gün tatile denk gelirse ilk iş gününe
/// kaydırır. Sonuç yalnızca öneridir.
SureSonucu sureHesapla(
  DateTime teblig,
  int miktar,
  String birim, {
  bool ceza = false,
  bool? adliTatilUzat,
}) {
  final t = gunBasi(teblig);
  DateTime ham;
  switch (birim) {
    case 'hafta':
      ham = DateTime(t.year, t.month, t.day + 7 * miktar);
      break;
    case 'ay':
      final hedefAy = t.month + miktar;
      final yil = t.year + (hedefAy - 1) ~/ 12;
      final ay = (hedefAy - 1) % 12 + 1;
      final sonGunAy = DateTime(yil, ay + 1, 0).day;
      ham = DateTime(yil, ay, t.day > sonGunAy ? sonGunAy : t.day);
      break;
    default:
      ham = DateTime(t.year, t.month, t.day + miktar);
  }
  var son = ham;
  String? uzatma;
  // HMK 104: adli tatile rastlayan süre, tatilin bittiği günden itibaren
  // 1 hafta; CMK 331/4: 3 gün uzatılmış sayılır.
  if ((adliTatilUzat ?? adliTatilUzatmasi) && adliTatilMi(son)) {
    son = DateTime(son.year, 8, 31 + (ceza ? 3 : 7));
    uzatma = ceza
        ? 'CMK 331/4: adli tatil bitiminden itibaren 3 gün'
        : 'HMK 104: adli tatil bitiminden itibaren 1 hafta';
  }
  while (!isGunuMu(son)) {
    son = DateTime(son.year, son.month, son.day + 1);
  }
  return SureSonucu(
    son,
    ham,
    uzatma == null && !ayniGun(son, ham),
    adliTatilMi(ham),
    uzatma: uzatma,
  );
}

final _para = NumberFormat('#,##0.00', 'tr_TR');

/// 1234.5 -> "1.234,50 TL"
String tl(double v) => '${_para.format(v)} TL';

/// "1.234,50", "1234,5", "1234.50" gibi girişleri sayıya çevirir.
double? tutarOku(String metin) {
  var s = metin.replaceAll(RegExp(r'[^0-9,.\-]'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if ('.'.allMatches(s).length > 1) {
    s = s.replaceAll('.', '');
  } else if (RegExp(r'\.\d{3}$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// Elektronik tebligat, UETS'ye ulaştığı günü izleyen 5. günün sonunda
/// yapılmış sayılır (Tebligat Kanunu m.7/a).
DateTime uetsTeblig(DateTime ulasma) =>
    DateTime(ulasma.year, ulasma.month, ulasma.day + 5);
