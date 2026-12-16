// Duruşma zaptı / ara karar metninden yapılacak işleri çıkaran kurallar.
// Saf Dart: arayüzden bağımsız, testlerle denetlenir.

/// Türkçe küçük harfe çevirme (İ -> i, I -> ı).
String trKucuk(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

enum Taraf { biz, karsi, herIki, belirsiz }

class ZabitMaddesi {
  final int no;
  final String metin;
  final String baslik;
  final int? miktar;
  final String birim; // gün / hafta / ay
  final bool kesin;
  final bool tebligden;
  final Taraf taraf;
  final bool isMi; // bize düşen bir iş mi
  final DateTime? durusmaTarihi; // bu madde bir sonraki duruşmayı belirliyorsa

  ZabitMaddesi({
    required this.no,
    required this.metin,
    required this.baslik,
    this.miktar,
    this.birim = 'gün',
    this.kesin = false,
    this.tebligden = false,
    this.taraf = Taraf.belirsiz,
    this.isMi = false,
    this.durusmaTarihi,
  });

  bool get sureli => miktar != null;
}

class ZabitSonucu {
  final String araKarar;
  final List<ZabitMaddesi> maddeler;
  final DateTime? sonrakiDurusma;
  final List<DateTime> gecenTarihler;
  ZabitSonucu(
    this.araKarar,
    this.maddeler,
    this.sonrakiDurusma,
    this.gecenTarihler,
  );

  List<ZabitMaddesi> get bizeIsler => maddeler.where((m) => m.isMi).toList();
  List<ZabitMaddesi> get karsiyaSureler => maddeler
      .where((m) => !m.isMi && m.sureli && m.taraf == Taraf.karsi)
      .toList();
  List<ZabitMaddesi> get digerleri => maddeler
      .where(
        (m) =>
            !m.isMi &&
            !(m.sureli && m.taraf == Taraf.karsi) &&
            m.durusmaTarihi == null,
      )
      .toList();
}

const _sayiKelimeleri = {
  'kırk beş': 45,
  'kırkbeş': 45,
  'on beş': 15,
  'onbeş': 15,
  'on iki': 12,
  'yirmi': 20,
  'otuz': 30,
  'altmış': 60,
  'doksan': 90,
  'bir': 1,
  'iki': 2,
  'üç': 3,
  'dört': 4,
  'beş': 5,
  'altı': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
  'on': 10,
};

final _sureRe = RegExp(
  '(\\d{1,3}|${_sayiKelimeleri.keys.join('|')})\\s*(?:\\(\\s*\\d{1,3}\\s*\\)\\s*)?'
  '(gün|hafta|ay)(?:lık|luk|lik|lük)?(?![a-zçğıöşü])',
);

final _tarihRe = RegExp(r'(\d{1,2})[./](\d{1,2})[./](\d{4})');
final _saatRe = RegExp(r'saat\s*:?\s*(\d{1,2})[:.](\d{2})');

/// Müvekkil sıfatına göre bizim ve karşı tarafın anahtar kelimeleri.
(List<String>, List<String>) tarafKelimeleri(String muvekkilSifati) {
  final s = trKucuk(muvekkilSifati);
  switch (s) {
    case 'davacı':
      return (['davacı'], ['davalı']);
    case 'davalı':
      return (['davalı'], ['davacı']);
    case 'katılan':
    case 'müşteki':
      return (['katılan', 'müşteki', 'mağdur'], ['sanık']);
    case 'sanık':
      return (['sanık', 'müdafi'], ['katılan', 'müşteki']);
    case 'alacaklı':
      return (['alacaklı'], ['borçlu']);
    case 'borçlu':
      return (['borçlu'], ['alacaklı']);
    case 'başvurucu':
      return (['başvurucu', 'başvuran'], ['karşı taraf', 'aleyhine başvuru']);
    default:
      return ([s], []);
  }
}

const _herIkiKelimeleri = [
  'taraf vekillerine',
  'taraf vekilleri',
  'taraflara',
  'tarafların',
  'her iki taraf',
  'tarafların vekillerine',
  'taraf vekillerinin',
];

const _isFiilleri = [
  'sunulmasına',
  'sunmak',
  'sunması',
  'bildirmek',
  'bildirilmesine',
  'bildirmesine',
  'yatırılmasına',
  'yatırması',
  'yatırmak',
  'ibraz',
  'beyanda bulun',
  'beyan',
  'getirilmesine',
  'hazır edilmesine',
  'hazır bulundurul',
  'gösterilmesine',
  'göstermesi',
  'tamamlanmasına',
  'ikmal',
  'cevap vermek',
  'dilekçe',
];

int? _sayi(String s) => int.tryParse(s) ?? _sayiKelimeleri[s];

/// Zabıt metnini çözümler. [muvekkilSifati] hangi tarafın biz olduğunu belirler.
ZabitSonucu zabitCozumle(String hamMetin, {String muvekkilSifati = 'Davacı'}) {
  var metin = hamMetin
      .replaceAll('\r', '\n')
      .replaceAll(RegExp(r'[ \t ]+'), ' ');
  // Satır sonu tirelerini birleştir, satırları boşlukla birleştir.
  metin = metin
      .replaceAll(RegExp(r'-\n(?=[a-zçğıöşü])'), '')
      .replaceAll(RegExp(r'\s*\n\s*'), ' ')
      .trim();
  final kucuk = trKucuk(metin);

  // Tüm tarihler (zaptın kendi tarihi gibi bilgiler için)
  final tarihler = <DateTime>[];
  for (final m in _tarihRe.allMatches(metin)) {
    final g = int.parse(m.group(1)!),
        a = int.parse(m.group(2)!),
        y = int.parse(m.group(3)!);
    if (a >= 1 && a <= 12 && g >= 1 && g <= 31) tarihler.add(DateTime(y, a, g));
  }

  // "Gereği düşünüldü" bölümü
  var bas = -1;
  for (final k in [
    'gereği düşünüldü',
    'gereği görüşülüp düşünüldü',
    'gereği düşünülerek',
  ]) {
    final i = kucuk.indexOf(k);
    if (i >= 0 && (bas < 0 || i < bas)) bas = i + k.length;
  }
  if (bas < 0) bas = 0;
  var son = kucuk.length;
  for (final k in [
    ' dair ',
    'katip',
    'kâtip',
    'zabıt katibi',
    'hakim ',
    'hâkim ',
    'başkan ',
    'üye ',
  ]) {
    final i = kucuk.indexOf(k, bas + 20);
    if (i > bas && i < son && k != ' dair ') {
      // imza bloğu: yalnızca sona yakınsa kes
      if (i > bas + (kucuk.length - bas) * 0.5) son = i;
    } else if (k == ' dair ' && i > bas && i < son) {
      son = i + k.length;
    }
  }
  final bolum = metin
      .substring(bas, son)
      .replaceFirst(RegExp(r'^[\s:]+'), '')
      .trim();

  // Madde numaralarına göre böl: "1-", "2 -", "3)" , "4." (ardından harf)
  final numRe = RegExp(
    r'(?:^|[\s,;:.])(\d{1,2})\s*[-–—)\.]\s*(?=[A-Za-zÇĞİÖŞÜçğıöşü])',
  );
  final adaylar = numRe.allMatches(bolum).toList();
  final secilen = <RegExpMatch>[];
  var beklenen = 1;
  for (final m in adaylar) {
    final n = int.parse(m.group(1)!);
    if (n == beklenen) {
      secilen.add(m);
      beklenen++;
    }
  }
  final parcalar = <(int, String)>[];
  if (secilen.length >= 2 || (secilen.length == 1 && secilen.first.start < 5)) {
    for (var i = 0; i < secilen.length; i++) {
      final b = secilen[i].end;
      final e = i + 1 < secilen.length ? secilen[i + 1].start : bolum.length;
      parcalar.add((i + 1, bolum.substring(b, e).trim()));
    }
  } else {
    // Numarasız: cümlelere ("-masına," / ";" ile biten) böl
    final cumleler = bolum.split(
      RegExp(
        r'(?<=(?:masına|mesine|ilmesine|ılmasına|ulmasına|ülmesine))\s*[,;]\s*',
      ),
    );
    for (var i = 0; i < cumleler.length; i++) {
      if (cumleler[i].trim().isNotEmpty) {
        parcalar.add((i + 1, cumleler[i].trim()));
      }
    }
  }

  final (bizK, karsiK) = tarafKelimeleri(muvekkilSifati);
  final maddeler = <ZabitMaddesi>[];
  DateTime? sonraki;

  for (final (no, mt) in parcalar) {
    final k = trKucuk(mt);

    // Sonraki duruşma
    DateTime? durusma;
    if (k.contains('duruşma') ||
        k.contains('bırakıl') ||
        k.contains('ertelen')) {
      for (final t in _tarihRe.allMatches(mt)) {
        final g = int.parse(t.group(1)!),
            a = int.parse(t.group(2)!),
            y = int.parse(t.group(3)!);
        if (a < 1 || a > 12 || g < 1 || g > 31) continue;
        var saat = 9, dk = 0;
        final sonrasi = k.substring(t.end, (t.end + 40).clamp(0, k.length));
        final sm = _saatRe.firstMatch(sonrasi);
        if (sm != null) {
          saat = int.parse(sm.group(1)!);
          dk = int.parse(sm.group(2)!);
        }
        final d = DateTime(y, a, g, saat, dk);
        if (durusma == null || d.isAfter(durusma)) durusma = d;
      }
      if (durusma != null && (sonraki == null || durusma.isAfter(sonraki))) {
        sonraki = durusma;
      }
    }

    // Süre
    final sm = _sureRe.firstMatch(k);
    final miktar = sm == null ? null : _sayi(sm.group(1)!);
    final birim = sm?.group(2) ?? 'gün';
    final kesin = k.contains('kesin');
    final tebligden =
        k.contains('tebliğ') &&
        (k.contains('itibaren') || k.contains('tarihinden'));

    // Taraf: önce geçen taraf
    int ilk(List<String> l) {
      var en = -1;
      for (final w in l) {
        final i = k.indexOf(w);
        if (i >= 0 && (en < 0 || i < en)) en = i;
      }
      return en;
    }

    final hi = ilk(_herIkiKelimeleri);
    final bi = ilk(bizK);
    final ki = karsiK.isEmpty ? -1 : ilk(karsiK);
    Taraf taraf;
    final adaylar2 = <(int, Taraf)>[
      if (hi >= 0) (hi, Taraf.herIki),
      if (bi >= 0) (bi, Taraf.biz),
      if (ki >= 0) (ki, Taraf.karsi),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    taraf = adaylar2.isEmpty ? Taraf.belirsiz : adaylar2.first.$2;

    final fiil = _isFiilleri.any(k.contains);
    final isMi =
        durusma == null &&
        (taraf == Taraf.biz ||
            taraf == Taraf.herIki ||
            (taraf == Taraf.belirsiz && miktar != null)) &&
        (miktar != null || fiil);

    maddeler.add(
      ZabitMaddesi(
        no: no,
        metin: mt,
        baslik: _baslikCikar(mt, sm),
        miktar: miktar,
        birim: birim,
        kesin: kesin,
        tebligden: tebligden,
        taraf: taraf,
        isMi: isMi,
        durusmaTarihi: durusma,
      ),
    );
  }

  return ZabitSonucu(bolum, maddeler, sonraki, tarihler);
}

String _ilkHarfBuyuk(String s) {
  if (s.isEmpty) return s;
  final c = s[0];
  final b = c == 'i' ? 'İ' : (c == 'ı' ? 'I' : c.toUpperCase());
  return b + s.substring(1);
}

String _kisalt(String s, [int n = 90]) {
  s = s.trim().replaceAll(RegExp(r'[\s,;:.]+$'), '');
  if (s.length <= n) return s;
  final kes = s.lastIndexOf(' ', n);
  return '${s.substring(0, kes > 40 ? kes : n)}…';
}

/// Maddeden kısa bir iş başlığı çıkarır.
String _baslikCikar(String mt, RegExpMatch? sure) {
  final k = trKucuk(mt);
  // Taraf ifadesinin bittiği yer
  var bas = 0;
  final tarafRe = RegExp(
    r'(vekillerine|vekiline|vekili|müdafiine|tarafına|tarafa|taraflara|vekilinin|tarafın)\s',
  );
  final tm = tarafRe.firstMatch(k);
  if (tm != null && (sure == null || tm.start < sure.start)) bas = tm.end;

  if (sure != null) {
    // "... için / üzere <süre>"
    final once = k.substring(bas, sure.start);
    final amac = RegExp(r'^(.*?)\s+(için|üzere|amacıyla)\s*$')
        .firstMatch(once.trim());
    if (amac != null && amac.group(1)!.trim().length > 3) {
      final s = mt.substring(
        bas,
        bas + amac.group(1)!.length + (once.length - once.trimLeft().length),
      );
      return _ilkHarfBuyuk(_kisalt(s.trim()));
    }
    // "<süre> ... içerisinde/içinde <iş>"
    final sonra = mt.substring(sure.end);
    final sk = trKucuk(sonra);
    final ic = RegExp(r'(içerisinde|içinde|zarfında)\s+').firstMatch(sk);
    if (ic != null) {
      var parca = sonra.substring(ic.end);
      final dur = RegExp(r'[,;]|\baksi\b|\bihtar').firstMatch(trKucuk(parca));
      if (dur != null) parca = parca.substring(0, dur.start);
      parca = parca.replaceAll(
        RegExp(
          r'\s+(verilmesine|olmak üzere|(için|üzere)(\s+(kesin\s+)?süre.*)?)$',
        ),
        '',
      );
      final onceMetin = mt
          .substring(bas, sure.start)
          .replaceAll(RegExp(r'[\s,]+$'), '')
          .trim();
      if (parca.trim().length > 3) {
        final birlesik = onceMetin.length > 3
            ? '$onceMetin ${parca.trim()}'
            : parca.trim();
        return _ilkHarfBuyuk(_kisalt(birlesik));
      }
    }
  }
  final s = mt.substring(bas);
  final dur = RegExp(r'[,;]|\baksi\b').firstMatch(trKucuk(s));
  return _ilkHarfBuyuk(_kisalt(dur == null ? s : s.substring(0, dur.start)));
}

/// Metindeki ilk süre ifadesi ("2 hafta", "on beş gün"); (miktar, birim, eşleşme).
(int, String, RegExpMatch)? sureBul(String kucukMetin) {
  for (final m in _sureRe.allMatches(kucukMetin)) {
    final n = _sayi(m.group(1)!);
    if (n != null && n > 0 && n <= 365) return (n, m.group(2)!, m);
  }
  return null;
}

/// Süre içeren cümleden kısa iş başlığı.
String sureliIsBasligi(String cumle, RegExpMatch sure) =>
    _baslikCikar(cumle, sure);
