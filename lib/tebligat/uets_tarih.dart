// UETS'deki tarihlerden doğru olanı seçer. Tebliğ tarihi yalnız tebligatın
// UETS adresine ulaştığı günden (+5 gün) hesaplanır; okunma, kaydetme ya da
// indirme tarihi hiçbir zaman kullanılmaz (Tebligat Kanunu m.7/a).

import '../tarih.dart';

String _kucuk(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

final _tarihRe = RegExp(
  r'(?<!\d)(\d{1,2})[./-](\d{1,2})[./-](\d{4})(?!\d)(\s*[-–]?\s*\d{1,2}:\d{2})?',
);

// "Tebliğ edilmiş sayılma" gibi, doğrudan tebliğ tarihini veren yazılar
final _tebligRe = RegExp(
  r'tebliğ\s*(edilmiş\s*)?(sayıl|tarih|edilme|edildi)|okunmuş\s*sayıl',
);
final _ulasmaRe = RegExp(
  r'ulaş|gönder(?!en|ici)|teslim|iletil|geliş|alındı|tebligat\s*tarihi',
);
final _alakasizRe = RegExp(
  r'okun|açıl|kayde|kayıt|indir|yazdır|oluştur|görüntüle|sorgu|rapor|'
  r'karar|duruşma|evrak|belge|delil|güncel|son\s*işlem',
);

class UetsTarihi {
  final DateTime ulasma;

  /// Birden çok tarih vardı ve hangisinin ulaşma olduğu kesin değil.
  final bool belirsiz;
  const UetsTarihi(this.ulasma, {this.belirsiz = false});
}

DateTime? gecerliTarih(int y, int a, int g) {
  final t = DateTime(y, a, g);
  return y >= 2000 && y <= 2100 && t.month == a && t.day == g ? t : null;
}

/// Metindeki tarihlerden UETS'ye ulaşma gününü seçer; güvenilir bir tarih
/// yoksa null döner (bugünün tarihi asla varsayılmaz).
/// [yalnizEtiketli]: yanında ne olduğu yazmayan tarihleri kullanma.
UetsTarihi? uetsTarihiBul(
  String metin, {
  DateTime? simdi,
  bool yalnizEtiketli = false,
}) {
  final yarin = gunBasi(simdi ?? DateTime.now()).add(const Duration(days: 1));
  final k = _kucuk(metin);
  DateTime? ulasma, teblig;
  final etiketsiz = <({DateTime t, bool saatli})>[];
  var onceki = 0;
  for (final m in _tarihRe.allMatches(k)) {
    final t = gecerliTarih(
      int.parse(m.group(3)!),
      int.parse(m.group(2)!),
      int.parse(m.group(1)!),
    );
    // Etiket: bir önceki tarihten bu yana yazılanların son parçası
    var bas = onceki;
    if (m.start - bas > 45) bas = m.start - 45;
    onceki = m.end;
    if (t == null) continue;
    if (RegExp(r"^\s*('?\s*)?(tarihli|günlü)").hasMatch(k.substring(m.end))) {
      continue; // "05.12.2026 tarihli karar"
    }
    // Etiket tarihin hemen önündedir ("Okunma Tarihi: …"). Konu metninde geçen
    // "raporu", "karar" gibi kelimeler etiket sayılmaz.
    final etiket = k.substring(bas, m.start).split(RegExp(r'[·|;\n]')).last;
    final etiketli = RegExp(r'(:|tarihi|zamanı)\s*$').hasMatch(etiket);
    final yakin = etiketli ? 45 : 14;
    int son(RegExp r) {
      final e = r.allMatches(etiket).lastOrNull?.end ?? -1;
      return e < 0 || etiket.length - e > yakin ? -1 : e;
    }

    final iT = son(_tebligRe), iU = son(_ulasmaRe);
    final iA = etiketli
        ? son(_alakasizRe)
        : son(RegExp(r'okun|açıl|kayde|indir'));
    if (iT >= 0 && iT >= iU && iT >= iA) {
      teblig ??= t;
    } else if (iU >= 0 && iU >= iA) {
      if (t.isBefore(yarin)) ulasma ??= t;
    } else if (iA < 0 && t.isBefore(yarin)) {
      etiketsiz.add((t: t, saatli: m.group(4) != null));
    }
  }
  if (ulasma != null) return UetsTarihi(ulasma);
  if (teblig != null) {
    final u = DateTime(teblig.year, teblig.month, teblig.day - 5);
    if (u.isBefore(yarin)) return UetsTarihi(u);
  }
  if (yalnizEtiketli || etiketsiz.isEmpty) return null;
  final saatli = etiketsiz.where((e) => e.saatli).toList();
  final gunler = {
    for (final e in saatli.isEmpty ? etiketsiz : saatli) e.t,
  }.toList()..sort();
  // Birden çoksa en eskisi: ulaşma, okunma ve kaydetmeden önce olur. Erken
  // tarih süreyi uzatmaz; yine de avukata kontrol ettirilir.
  return UetsTarihi(gunler.first, belirsiz: gunler.length > 1);
}

/// UETS sayfasının kendi servisinden gelen tebligat kaydı.
class UetsMesaj {
  final String id;
  final String metin; // konu, gönderen vb. yazılar
  final DateTime? ulasma;
  final bool? okundu;
  const UetsMesaj(this.id, this.metin, this.ulasma, this.okundu);
}

DateTime? _zaman(Object? v) {
  int? ms;
  if (v is num) ms = v.toInt();
  if (v is String) {
    ms = int.tryParse(v);
    if (ms == null) {
      final d = DateTime.tryParse(v);
      if (d != null) return _turkiyeGunu(d);
      final m = _tarihRe.firstMatch(v);
      return m == null
          ? null
          : gecerliTarih(
              int.parse(m.group(3)!),
              int.parse(m.group(2)!),
              int.parse(m.group(1)!),
            );
    }
  }
  if (ms == null) return null;
  if (ms > 946684800 && ms < 4102444800) ms *= 1000; // saniye
  if (ms < 946684800000 || ms > 4102444800000) return null;
  return _turkiyeGunu(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));
}

/// Cihazın saat dilimi ne olursa olsun Türkiye'deki gün (UTC+3).
DateTime _turkiyeGunu(DateTime d) =>
    gunBasi(d.isUtc ? d.add(const Duration(hours: 3)) : d);

final _gonderimAnahtari = RegExp(
  r'^(sent|send|deliver|arriv|receiv|ulas|gonder|teslim)',
  caseSensitive: false,
);
final _okunduAnahtari = RegExp(
  r'^(is)?_?(read|seen|opened|okundu)',
  caseSensitive: false,
);

/// Servisin JSON cevabındaki tebligatları bulur.
List<UetsMesaj> uetsMesajlari(Object? json, {DateTime? simdi}) {
  final yarin = gunBasi(simdi ?? DateTime.now()).add(const Duration(days: 1));
  final sonuc = <String, UetsMesaj>{};
  void gez(Object? n) {
    if (n is List) return n.forEach(gez);
    if (n is! Map) return;
    final id = n['id'] ?? n['messageId'] ?? n['_id'];
    DateTime? ulasma;
    bool? okundu;
    final yazilar = <String>[];
    void yaz(Object? v) {
      if (v is String && v.length > 2) yazilar.add(v);
      if (v is Map) v.values.forEach(yaz);
    }

    for (final e in n.entries) {
      final a = '${e.key}';
      final v = e.value;
      if (_gonderimAnahtari.hasMatch(a) && (v is num || v is String)) {
        final t = _zaman(v);
        if (t != null && t.isBefore(yarin)) {
          // Gönderim ve ulaşma ayrıysa ulaşma (daha geç olan) esastır
          if (ulasma == null || t.isAfter(ulasma)) ulasma = t;
          continue;
        }
      }
      if (_okunduAnahtari.hasMatch(a)) {
        okundu = !(v == null || v == false || v == 0 || v == '');
        continue;
      }
      yaz(v);
    }
    if (id != null && '$id'.isNotEmpty && (ulasma != null || okundu != null)) {
      sonuc['$id'] = UetsMesaj(
        '$id',
        yazilar.join(' ').replaceAll(RegExp(r'\s+'), ' '),
        ulasma,
        okundu,
      );
      return;
    }
    n.values.forEach(gez);
  }

  gez(json);
  return sonuc.values.toList();
}

/// Ekrandaki liste satırına karşılık gelen servis kaydı; tek ve kesin
/// eşleşme yoksa null (yanlış tebligatın tarihi kullanılmasın).
UetsMesaj? satirinMesaji(String satir, Iterable<UetsMesaj> mesajlar) {
  Set<String> kelimeler(String s) =>
      _kucuk(s)
          .split(RegExp(r'[^a-zçğıöşü0-9/]+'))
          .where((x) => x.length > 2)
          .toSet();
  final s = kelimeler(satir);
  final gun = [
    for (final m in _tarihRe.allMatches(satir))
      gecerliTarih(
        int.parse(m.group(3)!),
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
      ),
  ];
  final puanlar = <(double, UetsMesaj)>[];
  for (final m in mesajlar) {
    if (gun.isNotEmpty && m.ulasma != null && !gun.contains(m.ulasma)) {
      continue;
    }
    final ortak = kelimeler(m.metin).where(s.contains).length;
    if (ortak < 2) continue;
    puanlar.add((ortak / s.length, m));
  }
  puanlar.sort((a, b) => b.$1.compareTo(a.$1));
  if (puanlar.isEmpty || puanlar.first.$1 < 0.4) return null;
  if (puanlar.length > 1 && puanlar[1].$1 == puanlar.first.$1) return null;
  return puanlar.first.$2;
}
