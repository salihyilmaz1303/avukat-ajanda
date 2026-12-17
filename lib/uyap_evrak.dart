// UYAP'ta açık dosyanın evraklarını uygulamadaki dosyanın Belgeler
// sekmesine kaydeder.

import 'dart:typed_data';

import 'belge_deposu.dart';
import 'models.dart';
import 'screens/para.dart' show belgeTuruTahmin;
import 'store.dart';
import 'tebligat/uets_belge.dart';

class EvrakToplayici {
  final Depo depo;
  EvrakToplayici(this.depo);

  /// Evrakların ekleneceği dosya.
  String? dosyaId;
  final _imzalar = <String>{};

  Future<Belge?> belgeGeldi(Uint8List veri, String ad) async {
    final d = dosyaId;
    if (d == null) return null;
    final uzanti = belgeUzantisi(veri, ad);
    if (uzanti.isEmpty || veri.length < 200) return null;
    final imza = belgeImzasi(veri);
    final anahtar = '$d|$imza';
    if (!_imzalar.add(anahtar)) return null;
    if (depo.belgeler.any((b) => b.dosyaId == d && b.id.endsWith('_$imza'))) {
      return null;
    }
    final id = '${yeniId()}_$imza';
    final dosyaAdi = '$id$uzanti';
    await BelgeDeposu.yaz(dosyaAdi, veri);
    var temiz = ad.trim();
    if (temiz.isEmpty || temiz == 'download') temiz = 'UYAP evrakı';
    final b = Belge(
      id: id,
      dosyaId: d,
      ad: temiz,
      tur: belgeTuruTahmin(temiz),
      tarih: DateTime.now(),
      dosyaAdi: dosyaAdi,
      boyut: veri.length,
    );
    depo.belgeKaydet(b);
    return b;
  }
}

/// UYAP sorgu formundaki yargı türü adı.
String yargiTuru(Dosya d) => switch (d.tur) {
  'Ceza' => 'ceza',
  'İdare' => 'idari',
  'İcra' => 'icra',
  _ => 'hukuk',
};

/// "2026/123 E." → (2026, 123)
(int, int)? esasParca(String esasNo) {
  final m = RegExp(r'(\d{4})\s*/\s*(\d{1,7})').firstMatch(esasNo);
  if (m == null) return null;
  return (int.parse(m.group(1)!), int.parse(m.group(2)!));
}
