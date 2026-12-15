import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../store.dart';
import '../tarih.dart';

/// E-posta veya SMS'ten gelen "UETS'ye tebligat ulaştı" işareti.
class TebligatSinyali {
  final String kaynak; // 'e-posta' | 'sms'
  final String kimlik; // mesaj kimliği (tekrar işlememek için)
  final DateTime tarih;
  final String metin;
  TebligatSinyali({
    required this.kaynak,
    required this.kimlik,
    required this.tarih,
    required this.metin,
  });
}

const varsayilanAnahtarlar = [
  'uets',
  'elektronik tebligat',
  'e-tebligat',
  'etebligat',
  'e-tebligat',
];

String _kucuk(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

/// Metin bir UETS tebligat bildirimi gibi görünüyor mu?
bool tebligatMetniMi(String metin, {List<String>? anahtarlar}) {
  final k = _kucuk(metin);
  final a = anahtarlar ?? varsayilanAnahtarlar;
  if (!a.any((w) => k.contains(_kucuk(w)))) return false;
  // Şifre / doğrulama kodu SMS'lerini ayıkla
  if (RegExp(r'(doğrulama|giriş|tek kullanımlık|şifre)\s*(kodu|kodunuz)')
      .hasMatch(k)) {
    return false;
  }
  return k.contains('tebligat') || k.contains('uets');
}

/// Bildirimden gönderen kurumu tahmin eder.
String? kurumCikar(String metin) {
  final buyuk = RegExp(
    r"([A-ZÇĞİÖŞÜ0-9][A-ZÇĞİÖŞÜ0-9 .,'\-]{4,80}?(MAHKEMESİ|MÜDÜRLÜĞÜ|BAŞKANLIĞI|SAVCILIĞI|DAİRESİ|BAKANLIĞI|KURUMU|BELEDİYESİ|DEKANLIĞI))",
  ).firstMatch(metin);
  if (buyuk != null) return buyuk.group(1)!.trim();
  final m = RegExp(r'([A-ZÇĞİÖŞÜ][\wÇĞİÖŞÜçğıöşü .\-]{3,80}?)\s+tarafından')
      .firstMatch(metin);
  return m?.group(1)?.trim();
}

const _islenenAnahtari = 'tebligat_islenen_v1';

Future<Set<String>> islenenler() async {
  final p = await SharedPreferences.getInstance();
  return (p.getStringList(_islenenAnahtari) ?? const []).toSet();
}

Future<void> islendiIsaretle(Iterable<String> kimlikler) async {
  final p = await SharedPreferences.getInstance();
  final l = [...?p.getStringList(_islenenAnahtari), ...kimlikler];
  await p.setStringList(
    _islenenAnahtari,
    l.length > 800 ? l.sublist(l.length - 800) : l,
  );
}

/// Sinyali depoya işler. Aynı güne ait, bu kaynaktan henüz eşleşmemiş
/// otomatik kayıt varsa ona eklenir (e-posta ve SMS aynı tebligatı iki
/// kez kaydetmesin diye); yoksa yeni "Tebligat geldi" kaydı açılır.
/// Yeni kayıt açıldıysa onu döndürür.
Is? sinyalIsle(Depo depo, TebligatSinyali s) {
  final gun = gunBasi(s.tarih);
  final mevcut = depo.isler.where(
    (i) =>
        i.otomatik &&
        i.uetsTarihi != null &&
        ayniGun(i.uetsTarihi!, gun) &&
        !(i.kaynak ?? '').split('+').contains(s.kaynak),
  );
  if (mevcut.isNotEmpty) {
    final i = mevcut.first;
    i.kaynak = '${i.kaynak}+${s.kaynak}';
    final kurum = kurumCikar(s.metin);
    if (kurum != null && !i.baslik.contains(':')) {
      i.baslik = '${i.baslik}: $kurum';
    }
    depo.isKaydet(i);
    return null;
  }
  final kurum = kurumCikar(s.metin);
  final teblig = uetsTeblig(gun);
  final yeni = Is(
    id: yeniId(),
    baslik: 'UETS tebligatı geldi${kurum == null ? '' : ': $kurum'}',
    uetsTarihi: gun,
    tebligTarihi: teblig,
    sonGun: teblig,
    kaynak: s.kaynak,
    kaynakMetni: s.metin.length > 600 ? s.metin.substring(0, 600) : s.metin,
  );
  depo.isKaydet(yeni);
  return yeni;
}
