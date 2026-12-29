import 'dart:convert';

/// Kayıt listeleri (her kaydın "id" alanı vardır).
const kayitListeleri = [
  'dosyalar',
  'durusmalar',
  'isler',
  'kisiler',
  'notlar',
  'belgeler',
  'masraflar',
  'tahsilatlar',
  'gorusmeler',
  'gorusmeSablonlari',
];

/// Üç yollu birleştirme.
/// [taban]: son eşitlemede iki tarafın ortak hâli (ilk eşitlemede null).
/// [yerel]: bu cihazdaki veri, [uzak]: Drive'daki veri.
/// Bir kaydı yalnız bir taraf değiştirdiyse o değişiklik alınır; iki taraf da
/// değiştirdiyse bu cihazdaki hâli kazanır. Bir tarafta silinip diğer tarafta
/// değiştirilen kayıt korunur (veri kaybını önlemek için).
Map<String, dynamic> ucYolluBirlestir(
  Map<String, dynamic>? taban,
  Map<String, dynamic> yerel,
  Map<String, dynamic> uzak, {
  List<String> listeler = kayitListeleri,
}) {
  final sonuc = <String, dynamic>{...uzak, ...yerel};
  for (final k in listeler) {
    final t = _sozluk(taban?[k]);
    final y = _sozluk(yerel[k]);
    final u = _sozluk(uzak[k]);
    final sira = <String>[
      ...y.keys,
      ...u.keys.where((id) => !y.containsKey(id)),
    ];
    final liste = <Map<String, dynamic>>[];
    for (final id in sira) {
      final ty = t[id], yy = y[id], uy = u[id];
      final ts = ty == null ? null : jsonEncode(ty);
      final ys = yy == null ? null : jsonEncode(yy);
      final us = uy == null ? null : jsonEncode(uy);
      Map<String, dynamic>? secilen;
      if (ys == us) {
        secilen = yy;
      } else if (ys == ts) {
        secilen = uy; // yalnız uzakta değişti (veya silindi)
      } else if (us == ts) {
        secilen = yy; // yalnız burada değişti (veya silindi)
      } else {
        secilen =
            yy ?? uy; // ikisi de değişti: bu cihaz; silme değişikliğe yenilir
      }
      if (secilen != null) liste.add(secilen);
    }
    sonuc[k] = liste;
  }
  return sonuc;
}

Map<String, Map<String, dynamic>> _sozluk(Object? liste) {
  final m = <String, Map<String, dynamic>>{};
  if (liste is List) {
    for (final e in liste) {
      if (e is Map && e['id'] != null) {
        m[e['id'].toString()] = Map<String, dynamic>.from(e);
      }
    }
  }
  return m;
}

/// Karşılaştırma için zaman damgası dışındaki içerik.
String icerikImzasi(
  Map<String, dynamic> j, {
  List<String> listeler = kayitListeleri,
}) {
  final c = <String, dynamic>{for (final k in listeler) k: j[k] ?? const []};
  return jsonEncode(c);
}
