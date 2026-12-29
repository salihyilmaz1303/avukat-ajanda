// UYAP'ta açık dosyanın evraklarını uygulamadaki dosyanın Belgeler
// sekmesine kaydeder.

import 'dart:typed_data';

import 'belge_deposu.dart';
import 'models.dart';
import 'screens/para.dart' show belgeTuruTahmin;
import 'store.dart';
import 'tebligat/uets_belge.dart';
import 'uyap.dart';
import 'uyap_servis.dart';

class EvrakToplayici {
  final Depo depo;
  final Future<void> Function(String dosyaAdi, Uint8List veri) yaz;
  EvrakToplayici(this.depo, {this.yaz = BelgeDeposu.yaz});

  bool varMi(String dosyaId, String kaynakNo) =>
      depo.belgeler.any((b) => b.dosyaId == dosyaId && b.kaynakNo == kaynakNo);

  /// Evrakı dosyaya kaydeder; yeni eklenen belge sayısını döner. Tanınmayan
  /// içerikte null döner (eksik sayılır).
  Future<int?> kaydet(
    String dosyaId,
    Uint8List veri, {
    required String ad,
    required String kaynakNo,
    DateTime? tarih,
    String icerikTuru = '',
  }) async {
    var n = 0;
    var tanindi = false;
    for (final p in paketiAc(veri, ad)) {
      var uzanti = belgeUzantisi(p.veri, p.ad);
      if (uzanti == '.eyp') continue;
      if (uzanti.isEmpty) uzanti = _digerUzanti(p.veri, icerikTuru);
      if (uzanti.isEmpty) continue;
      tanindi = true;
      final imza = belgeImzasi(p.veri);
      final eski = depo.belgeler
          .where((b) => b.dosyaId == dosyaId && b.id.endsWith('_$imza'))
          .firstOrNull;
      if (eski != null) {
        // Aynı içerik zaten var; bir daha indirilmesin
        eski.kaynakNo ??= kaynakNo;
        if (eski.kaynakNo == kaynakNo) continue;
      }
      final id = '${yeniId()}_$imza';
      await yaz('$id$uzanti', p.veri);
      final bAd = p.ad == ad ? ad : '$ad - ${p.ad}';
      depo.belgeler.add(
        Belge(
          id: id,
          dosyaId: dosyaId,
          ad: bAd,
          tur: belgeTuruTahmin(bAd),
          tarih: tarih ?? DateTime.now(),
          dosyaAdi: '$id$uzanti',
          boyut: p.veri.length,
          kaynakNo: kaynakNo,
        ),
      );
      n++;
    }
    if (tanindi) depo.degisti();
    return tanindi ? n : null;
  }
}

String _digerUzanti(Uint8List v, String tur) {
  bool bas(List<int> b) =>
      v.length > b.length &&
      [for (var i = 0; i < b.length; i++) v[i] == b[i]].every((x) => x);
  if (bas([0x49, 0x49, 0x2A]) || bas([0x4D, 0x4D, 0x00])) return '.tif';
  if (bas([0xFF, 0xD8])) return '.jpg';
  if (bas([0x89, 0x50, 0x4E])) return '.png';
  if (bas([0xD0, 0xCF, 0x11])) return '.doc';
  if (tur.contains('html')) return '.html';
  return '';
}

/// UYAP kaydını uygulamadaki dosyayla eşleştirir; yoksa oluşturur.
({Dosya dosya, bool yeni}) uyapDosyasiKaydet(Depo depo, UyapKayit k) {
  final d = dosyaEslestir(k.esasNo, k.mahkeme, depo.dosyalar);
  if (d != null) return (dosya: d, yeni: false);
  final y = Dosya(
    id: yeniId(),
    esasNo: k.esasNo,
    mahkeme: k.mahkeme,
    tur: k.tur,
    durum: k.acik ? 'Derdest' : 'Kapandı / Arşiv',
    arsiv: !k.acik,
    acilisTarihi: k.acilis,
  );
  depo.dosyalar.add(y);
  return (dosya: y, yeni: true);
}
