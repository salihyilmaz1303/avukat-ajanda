import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'belge_deposu.dart';
import 'models.dart';
import 'tarih.dart';

const _bireyselAnahtar = 'avukat_ajanda_veri_v1';
const _uuid = Uuid();
String yeniId() => _uuid.v4();

/// Uygulamanın tüm verisi. Değişiklikte cihaza kaydedilir.
class Depo extends ChangeNotifier {
  final List<Dosya> dosyalar = [];
  final List<Durusma> durusmalar = [];
  final List<Is> isler = [];
  final List<Kisi> kisiler = [];
  final List<Not> notlar = [];
  final List<Belge> belgeler = [];
  final List<Masraf> masraflar = [];
  final List<Tahsilat> tahsilatlar = [];
  final List<Gorusme> gorusmeler = [];
  final List<GorusmeSablonu> gorusmeSablonlari = [];
  DateTime? sonKayit;

  SharedPreferences? _prefs;
  String _anahtar = _bireyselAnahtar;

  /// Ofiste çalışan (yönetici olmayan) için false: ücret anlaşması ve
  /// tahsilatlar gösterilmez, dosya silinemez.
  bool tamYetki = true;

  /// Ofis verisi bireysel veriden ayrı bir yerde durur. [alan] null ise
  /// bireysel veri açılır.
  Future<void> alanAc(String? alan) async {
    _prefs ??= await SharedPreferences.getInstance();
    _anahtar = alan == null ? _bireyselAnahtar : 'ofis_veri_$alan';
    jsondanYukle(_prefs!.getString(_anahtar) ?? '{}', kaydet: false);
  }

  Future<void> yukle() async {
    _prefs = await SharedPreferences.getInstance();
    final ham = _prefs!.getString(_anahtar);
    if (ham != null) {
      jsondanYukle(ham, kaydet: false);
    }
  }

  bool get bos =>
      dosyalar.isEmpty &&
      durusmalar.isEmpty &&
      isler.isEmpty &&
      kisiler.isEmpty;

  Map<String, dynamic> toJson() => {
    'surum': 1,
    'kayitZamani': DateTime.now().toIso8601String(),
    'dosyalar': dosyalar.map((e) => e.toJson()).toList(),
    'durusmalar': durusmalar.map((e) => e.toJson()).toList(),
    'isler': isler.map((e) => e.toJson()).toList(),
    'kisiler': kisiler.map((e) => e.toJson()).toList(),
    'notlar': notlar.map((e) => e.toJson()).toList(),
    'belgeler': belgeler.map((e) => e.toJson()).toList(),
    'masraflar': masraflar.map((e) => e.toJson()).toList(),
    'tahsilatlar': tahsilatlar.map((e) => e.toJson()).toList(),
    'gorusmeler': gorusmeler.map((e) => e.toJson()).toList(),
    'gorusmeSablonlari': gorusmeSablonlari.map((e) => e.toJson()).toList(),
  };

  String jsonMetni() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Yedekten geri yükleme. Hatalı dosyada istisna fırlatır, mevcut veri bozulmaz.
  void jsondanYukle(String metin, {bool kaydet = true}) {
    final j = jsonDecode(metin) as Map<String, dynamic>;
    List<T> oku<T>(String k, T Function(Map<String, dynamic>) f) =>
        ((j[k] as List?) ?? const [])
            .map((e) => f(Map<String, dynamic>.from(e as Map)))
            .toList();
    final d = oku('dosyalar', Dosya.fromJson);
    final du = oku('durusmalar', Durusma.fromJson);
    final i = oku('isler', Is.fromJson);
    final k = oku('kisiler', Kisi.fromJson);
    final n = oku('notlar', Not.fromJson);
    final b = oku('belgeler', Belge.fromJson);
    final m = oku('masraflar', Masraf.fromJson);
    final t = oku('tahsilatlar', Tahsilat.fromJson);
    final g = oku('gorusmeler', Gorusme.fromJson);
    final gs = oku('gorusmeSablonlari', GorusmeSablonu.fromJson);
    gorusmeler
      ..clear()
      ..addAll(g);
    gorusmeSablonlari
      ..clear()
      ..addAll(gs);
    dosyalar
      ..clear()
      ..addAll(d);
    durusmalar
      ..clear()
      ..addAll(du);
    isler
      ..clear()
      ..addAll(i);
    kisiler
      ..clear()
      ..addAll(k);
    notlar
      ..clear()
      ..addAll(n);
    belgeler
      ..clear()
      ..addAll(b);
    masraflar
      ..clear()
      ..addAll(m);
    tahsilatlar
      ..clear()
      ..addAll(t);
    if (kaydet) {
      _kaydet();
    } else {
      notifyListeners();
    }
  }

  Future<void> _kaydet() async {
    sonKayit = DateTime.now();
    notifyListeners();
    await _prefs?.setString(_anahtar, jsonEncode(toJson()));
  }

  void degisti() => _kaydet();

  /// Eşitleme, form açıkken listeyi yenilemiş olabilir: aynı kimlikli eski
  /// nesnenin yerine formdaki konur ki düzenleme kaybolmasın.
  void _koy<T>(List<T> liste, T yeni, String Function(T) kimlik) {
    final i = liste.indexWhere((x) => kimlik(x) == kimlik(yeni));
    if (i < 0) {
      liste.add(yeni);
    } else {
      liste[i] = yeni;
    }
  }

  // ---- Sorgular ----
  Dosya? dosya(String? id) =>
      id == null ? null : dosyalar.where((d) => d.id == id).firstOrNull;
  Kisi? kisi(String? id) =>
      id == null ? null : kisiler.where((k) => k.id == id).firstOrNull;

  String dosyaBasligi(String? id) {
    final d = dosya(id);
    if (d == null) return 'Dosyasız';
    return d.baslik;
  }

  String muvekkilAdlari(Dosya d) =>
      d.muvekkilIds.map((id) => kisi(id)?.ad).whereType<String>().join(', ');

  List<Durusma> dosyaDurusmalari(String dosyaId) =>
      durusmalar.where((d) => d.dosyaId == dosyaId).toList()
        ..sort((a, b) => a.tarih.compareTo(b.tarih));

  List<Is> dosyaIsleri(String dosyaId) =>
      isler.where((i) => i.dosyaId == dosyaId).toList()
        ..sort((a, b) => a.sonGun.compareTo(b.sonGun));

  List<Not> dosyaNotlari(String dosyaId) =>
      notlar.where((n) => n.dosyaId == dosyaId).toList()..sort((a, b) {
        if (a.sabit != b.sabit) return a.sabit ? -1 : 1;
        return b.tarih.compareTo(a.tarih);
      });

  Durusma? sonrakiDurusma(String dosyaId) {
    final bugun = gunBasi(DateTime.now());
    return dosyaDurusmalari(dosyaId)
        .where((d) => !d.tamamlandi && !d.tarih.isBefore(bugun))
        .firstOrNull;
  }

  List<Durusma> gunDurusmalari(DateTime gun) =>
      durusmalar.where((d) => ayniGun(d.tarih, gun)).toList()
        ..sort((a, b) => a.tarih.compareTo(b.tarih));

  List<Is> gunIsleri(DateTime gun) =>
      isler.where((i) => ayniGun(i.sonGun, gun)).toList();

  /// Saati geçmiş ama sonucu girilmemiş duruşmalar.
  List<Durusma> sonucBekleyenler() {
    final simdi = DateTime.now();
    return durusmalar
        .where((d) => !d.tamamlandi && d.tarih.isBefore(simdi))
        .toList()
      ..sort((a, b) => a.tarih.compareTo(b.tarih));
  }

  List<Is> bekleyenIsler() =>
      isler.where((i) => !i.tamamlandi).toList()
        ..sort((a, b) => a.sonGun.compareTo(b.sonGun));

  List<Dosya> kisininDosyalari(String kisiId) => dosyalar
      .where(
        (d) =>
            d.muvekkilIds.contains(kisiId) ||
            d.karsiTarafIds.contains(kisiId) ||
            d.karsiVekilId == kisiId,
      )
      .toList();

  // ---- Değişiklikler ----
  Belge? belge(String? id) =>
      id == null ? null : belgeler.where((b) => b.id == id).firstOrNull;

  List<Belge> dosyaBelgeleri(String dosyaId) =>
      belgeler.where((b) => b.dosyaId == dosyaId).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  List<Masraf> dosyaMasraflari(String dosyaId) =>
      masraflar.where((m) => m.dosyaId == dosyaId).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  List<Tahsilat> dosyaTahsilatlari(String dosyaId) =>
      tahsilatlar.where((t) => t.dosyaId == dosyaId).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  DosyaHesabi hesap(String dosyaId) => DosyaHesabi(
    dosya(dosyaId),
    dosyaMasraflari(dosyaId),
    dosyaTahsilatlari(dosyaId),
  );

  /// Bir müvekkilin tüm dosyalarındaki hesapların toplamı.
  List<DosyaHesabi> muvekkilHesaplari(String kisiId) => dosyalar
      .where((d) => d.muvekkilIds.contains(kisiId))
      .map((d) => hesap(d.id))
      .toList();

  /// Vadesi geçmiş ya da 7 gün içinde gelecek ücret taksitleri olan dosyalar.
  List<DosyaHesabi> vadesiYaklasanUcretler() =>
      dosyalar
          .where((d) => !d.arsiv && d.taksitler.isNotEmpty)
          .map((d) => hesap(d.id))
          .where(
            (h) =>
                h.sonrakiTaksit != null && kalanGun(h.sonrakiTaksit!.vade) <= 7,
          )
          .toList()
        ..sort(
          (a, b) => a.sonrakiTaksit!.vade.compareTo(b.sonrakiTaksit!.vade),
        );

  void belgeKaydet(Belge b) {
    _koy(belgeler, b, (x) => x.id);
    _kaydet();
  }

  void belgeSil(String id) {
    final b = belge(id);
    if (b == null) return;
    belgeler.remove(b);
    for (final m in masraflar) {
      if (m.makbuzId == id) m.makbuzId = null;
    }
    BelgeDeposu.sil(b.dosyaAdi);
    _kaydet();
  }

  // ---- Müvekkil görüşmeleri ----
  void gorusmeKaydet(Gorusme g) {
    _koy(gorusmeler, g, (x) => x.id);
    _kaydet();
  }

  void gorusmeSil(String id) {
    gorusmeler.removeWhere((g) => g.id == id);
    _kaydet();
  }

  List<Gorusme> kisiGorusmeleri(String kisiId) =>
      gorusmeler.where((g) => g.kisiId == kisiId).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  List<Gorusme> dosyaGorusmeleri(String dosyaId) =>
      gorusmeler.where((g) => g.dosyaId == dosyaId).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  /// Şablon yoksa varsayılan soru şablonunu oluşturur.
  List<GorusmeSablonu> get sablonlar {
    if (gorusmeSablonlari.isEmpty) {
      gorusmeSablonlari.add(
        GorusmeSablonu(
          id: 'varsayilan',
          ad: 'İlk görüşme',
          sorular: List.of(varsayilanGorusmeSorulari),
        ),
      );
    }
    return gorusmeSablonlari;
  }

  void sablonKaydet(GorusmeSablonu s) {
    _koy(gorusmeSablonlari, s, (x) => x.id);
    _kaydet();
  }

  void sablonSil(String id) {
    gorusmeSablonlari.removeWhere((s) => s.id == id);
    _kaydet();
  }

  /// UETS'den gelen tebligat belgeleri (yeniden eskiye).
  List<Belge> get tebligatBelgeleri =>
      belgeler.where((b) => b.tebligatGrubu != null).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));

  void masrafKaydet(Masraf m) {
    _koy(masraflar, m, (x) => x.id);
    _kaydet();
  }

  void masrafSil(String id) {
    masraflar.removeWhere((m) => m.id == id);
    _kaydet();
  }

  void tahsilatKaydet(Tahsilat t) {
    _koy(tahsilatlar, t, (x) => x.id);
    _kaydet();
  }

  void tahsilatSil(String id) {
    tahsilatlar.removeWhere((t) => t.id == id);
    _kaydet();
  }

  void dosyaKaydet(Dosya d) {
    _koy(dosyalar, d, (x) => x.id);
    _kaydet();
  }

  void dosyaSil(String id) {
    dosyalar.removeWhere((d) => d.id == id);
    durusmalar.removeWhere((d) => d.dosyaId == id);
    isler.removeWhere((i) => i.dosyaId == id);
    notlar.removeWhere((n) => n.dosyaId == id);
    for (final b in belgeler.where((b) => b.dosyaId == id)) {
      BelgeDeposu.sil(b.dosyaAdi);
    }
    belgeler.removeWhere((b) => b.dosyaId == id);
    masraflar.removeWhere((m) => m.dosyaId == id);
    tahsilatlar.removeWhere((t) => t.dosyaId == id);
    for (final g in gorusmeler.where((g) => g.dosyaId == id)) {
      g.dosyaId = null; // görüşme kaydı müvekkilde kalır
    }
    _kaydet();
  }

  void durusmaKaydet(Durusma d) {
    _koy(durusmalar, d, (x) => x.id);
    _kaydet();
  }

  void durusmaSil(String id) {
    durusmalar.removeWhere((d) => d.id == id);
    _kaydet();
  }

  void isKaydet(Is i) {
    _koy(isler, i, (x) => x.id);
    _kaydet();
  }

  void isSil(String id) {
    isler.removeWhere((i) => i.id == id);
    _kaydet();
  }

  void kisiKaydet(Kisi k) {
    _koy(kisiler, k, (x) => x.id);
    _kaydet();
  }

  void kisiSil(String id) {
    kisiler.removeWhere((k) => k.id == id);
    for (final d in dosyalar) {
      d.muvekkilIds.remove(id);
      d.karsiTarafIds.remove(id);
      if (d.karsiVekilId == id) d.karsiVekilId = null;
    }
    for (final g in gorusmeler.where((g) => g.kisiId == id)) {
      g.kisiId = null;
    }
    _kaydet();
  }

  void notKaydet(Not n) {
    _koy(notlar, n, (x) => x.id);
    _kaydet();
  }

  void notSil(String id) {
    notlar.removeWhere((n) => n.id == id);
    _kaydet();
  }

  void hepsiniSil() {
    dosyalar.clear();
    durusmalar.clear();
    isler.clear();
    kisiler.clear();
    notlar.clear();
    for (final b in belgeler) {
      BelgeDeposu.sil(b.dosyaAdi);
    }
    belgeler.clear();
    masraflar.clear();
    tahsilatlar.clear();
    gorusmeler.clear();
    gorusmeSablonlari.clear();
    _kaydet();
  }

  /// Denemek için örnek veri (tarihler bugüne göre).
  void ornekVeriYukle() {
    final b = gunBasi(DateTime.now());
    DateTime g(int gun, [int saat = 0, int dk = 0]) =>
        DateTime(b.year, b.month, b.day + gun, saat, dk);

    final k1 = Kisi(
      id: yeniId(),
      ad: 'Ayşe Demir',
      telefon: '0532 000 00 01',
      eposta: 'ayse@example.com',
    );
    final k2 = Kisi(
      id: yeniId(),
      ad: 'Yıldız İnşaat A.Ş.',
      tuzel: true,
      telefon: '0212 000 00 02',
    );
    final k3 = Kisi(id: yeniId(), ad: 'Mehmet Kaya', rol: 'Karşı taraf');
    final k4 = Kisi(
      id: yeniId(),
      ad: 'Av. Zeynep Arslan',
      rol: 'Avukat',
      baroSicil: '12345',
      telefon: '0533 000 00 03',
    );
    final k5 = Kisi(id: yeniId(), ad: 'Ali Çelik', telefon: '0544 000 00 04');
    kisiler.addAll([k1, k2, k3, k4, k5]);

    final d1 = Dosya(
      id: yeniId(),
      esasNo: '2026/412 E.',
      mahkeme: 'İstanbul 5. Asliye Hukuk Mahkemesi',
      konu: 'Alacak',
      muvekkilIds: [k1.id],
      karsiTarafIds: [k3.id],
      karsiVekilId: k4.id,
      acilisTarihi: g(-200),
      davaDegeri: 250000,
      icNo: 'B-101',
      etiketler: ['öncelikli'],
    );
    final d2 = Dosya(
      id: yeniId(),
      esasNo: '2025/1187 E.',
      mahkeme: 'İstanbul 12. İş Mahkemesi',
      konu: 'İşe iade',
      muvekkilIds: [k5.id],
      karsiTarafIds: [k2.id],
      acilisTarihi: g(-400),
      icNo: 'B-087',
    );
    final d3 = Dosya(
      id: yeniId(),
      esasNo: '2026/77 E.',
      mahkeme: 'İstanbul Anadolu 3. Asliye Ceza Mahkemesi',
      tur: 'Ceza',
      konu: 'Dolandırıcılık',
      muvekkilIds: [k1.id],
      muvekkilSifati: 'Katılan',
      acilisTarihi: g(-90),
      icNo: 'B-115',
    );
    final d4 = Dosya(
      id: yeniId(),
      esasNo: '2026/3301 Esas',
      mahkeme: 'İstanbul 8. İcra Dairesi',
      tur: 'İcra',
      konu: 'Kira alacağı',
      muvekkilIds: [k2.id],
      muvekkilSifati: 'Alacaklı',
      karsiTarafIds: [k3.id],
      acilisTarihi: g(-30),
    );
    final d5 = Dosya(
      id: yeniId(),
      esasNo: '2024/955 E.',
      mahkeme: 'İstanbul 2. Asliye Ticaret Mahkemesi',
      konu: 'Tazminat',
      muvekkilIds: [k2.id],
      muvekkilSifati: 'Davalı',
      durum: 'İstinafta',
      acilisTarihi: g(-700),
    );
    dosyalar.addAll([d1, d2, d3, d4, d5]);

    durusmalar.addAll([
      Durusma(
        id: yeniId(),
        dosyaId: d1.id,
        tarih: g(0, 10, 30),
        salon: 'Çağlayan B Blok 4. kat',
        tur: 'Tahkikat',
      ),
      Durusma(
        id: yeniId(),
        dosyaId: d3.id,
        tarih: g(0, 14, 0),
        salon: 'Kartal Adliyesi',
        tur: 'Tahkikat',
      ),
      Durusma(
        id: yeniId(),
        dosyaId: d2.id,
        tarih: g(1, 9, 40),
        eDurusma: true,
        tur: 'Bilirkişi',
      ),
      Durusma(
        id: yeniId(),
        dosyaId: d2.id,
        tarih: g(-3, 11, 0),
        tur: 'Ön inceleme',
      ),
      Durusma(
        id: yeniId(),
        dosyaId: d1.id,
        tarih: g(-60, 10, 0),
        tur: 'Ön inceleme',
        sonuc: 'Tanık listesi için 2 hafta kesin süre verildi.',
        tamamlandi: true,
      ),
      Durusma(id: yeniId(), dosyaId: d3.id, tarih: g(12, 11, 15), tur: 'Karar'),
      Durusma(
        id: yeniId(),
        dosyaId: d1.id,
        tarih: g(35, 10, 30),
        tur: 'Tahkikat',
      ),
    ]);

    isler.addAll([
      Is(
        id: yeniId(),
        baslik: 'Bilirkişi raporuna itiraz',
        dosyaId: d2.id,
        tebligTarihi: g(-12),
        sureMiktar: 2,
        sureBirim: 'hafta',
        sonGun: g(2),
        kesin: true,
      ),
      Is(
        id: yeniId(),
        baslik: 'İstinaf cevap dilekçesi',
        dosyaId: d5.id,
        tebligTarihi: g(-10),
        sureMiktar: 2,
        sureBirim: 'hafta',
        sonGun: g(4),
        kesin: true,
      ),
      Is(
        id: yeniId(),
        baslik: 'Müvekkile duruşma özeti gönder',
        dosyaId: d1.id,
        sonGun: g(-1),
      ),
      Is(
        id: yeniId(),
        baslik: 'Tanık listesi sun',
        dosyaId: d1.id,
        sonGun: g(-46),
        kesin: true,
        tamamlandi: true,
      ),
      Is(id: yeniId(), baslik: 'Baro aidatını öde', sonGun: g(9)),
    ]);

    d1
      ..ucret = 60000
      ..taksitler = [
        Taksit(tutar: 20000, vade: g(-150)),
        Taksit(tutar: 20000, vade: g(-30)),
        Taksit(tutar: 20000, vade: g(5)),
      ];
    d2
      ..ucret = 45000
      ..taksitler = [
        Taksit(tutar: 15000, vade: g(-380)),
        Taksit(tutar: 30000, vade: g(-2)),
      ];
    masraflar.addAll([
      Masraf(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Harç',
        aciklama: 'Başvuru ve peşin harç',
        tutar: 4520.40,
        tarih: g(-200),
      ),
      Masraf(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Gider avansı',
        aciklama: 'Tebligat ve gider avansı',
        tutar: 1850,
        tarih: g(-200),
      ),
      Masraf(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Bilirkişi ücreti',
        aciklama: 'Bilirkişi ücreti avansı',
        tutar: 7500,
        tarih: g(-60),
      ),
      Masraf(
        id: yeniId(),
        dosyaId: d2.id,
        tur: 'Harç',
        aciklama: 'Başvuru harcı',
        tutar: 615.40,
        tarih: g(-400),
      ),
      Masraf(
        id: yeniId(),
        dosyaId: d2.id,
        tur: 'Yol / konaklama',
        aciklama: 'Keşif için yol',
        tutar: 900,
        tarih: g(-20),
      ),
    ]);
    tahsilatlar.addAll([
      Tahsilat(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Vekalet ücreti',
        tutar: 20000,
        tarih: g(-150),
      ),
      Tahsilat(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Vekalet ücreti',
        tutar: 10000,
        tarih: g(-25),
      ),
      Tahsilat(
        id: yeniId(),
        dosyaId: d1.id,
        tur: 'Masraf avansı',
        tutar: 8000,
        tarih: g(-200),
      ),
      Tahsilat(
        id: yeniId(),
        dosyaId: d2.id,
        tur: 'Vekalet ücreti',
        tutar: 15000,
        tarih: g(-380),
      ),
    ]);

    notlar.addAll([
      Not(
        id: yeniId(),
        dosyaId: d1.id,
        tarih: g(-60),
        metin: 'Karşı taraf vekili sulh için görüşmek istiyor.',
        sabit: true,
      ),
      Not(
        id: yeniId(),
        dosyaId: d2.id,
        tarih: g(-5),
        metin: 'Bilirkişi raporu müvekkil aleyhine; itiraz noktaları: fazla mesai hesabı.',
      ),
    ]);
    _kaydet();
  }
}

enum TaksitDurumu { odendi, kismen, bekliyor, gecikti }

class TaksitSatiri {
  final Taksit taksit;
  final double odenen;
  final TaksitDurumu durum;
  TaksitSatiri(this.taksit, this.odenen, this.durum);
  double get kalan => taksit.tutar - odenen;
}

/// Bir dosyanın para hesabı: masraflar, alınanlar, kalan alacak.
class DosyaHesabi {
  final Dosya? dosya;
  final List<Masraf> masraflar;
  final List<Tahsilat> tahsilatlar;
  DosyaHesabi(this.dosya, this.masraflar, this.tahsilatlar);

  double _top(Iterable<double> l) => l.fold(0.0, (a, b) => a + b);

  double get toplamMasraf => _top(masraflar.map((m) => m.tutar));
  double get yansitilanMasraf =>
      _top(masraflar.where((m) => m.muvekkileYansit).map((m) => m.tutar));
  double get alinanAvans => _top(
    tahsilatlar.where((t) => t.tur == 'Masraf avansı').map((t) => t.tutar),
  );

  /// Müvekkilden istenecek masraf (avans fazlaysa 0).
  double get istenecekMasraf =>
      (yansitilanMasraf - alinanAvans).clamp(0, double.infinity).toDouble();
  double get avansFazlasi =>
      (alinanAvans - yansitilanMasraf).clamp(0, double.infinity).toDouble();

  double get ucret => dosya?.ucret ?? 0;
  double get alinanUcret => _top(
    tahsilatlar.where((t) => t.tur == 'Vekalet ücreti').map((t) => t.tutar),
  );
  double get kalanUcret =>
      (ucret - alinanUcret).clamp(0, double.infinity).toDouble();

  double get toplamAlacak => istenecekMasraf + kalanUcret;

  List<TaksitSatiri> get taksitDurumlari {
    final l = [...?dosya?.taksitler]..sort((a, b) => a.vade.compareTo(b.vade));
    var kalan = alinanUcret;
    final bugun = gunBasi(DateTime.now());
    return l.map((t) {
      final odenen = kalan >= t.tutar ? t.tutar : (kalan > 0 ? kalan : 0.0);
      kalan -= odenen;
      final TaksitDurumu durum;
      if (odenen >= t.tutar - 0.009) {
        durum = TaksitDurumu.odendi;
      } else if (t.vade.isBefore(bugun)) {
        durum = TaksitDurumu.gecikti;
      } else if (odenen > 0) {
        durum = TaksitDurumu.kismen;
      } else {
        durum = TaksitDurumu.bekliyor;
      }
      return TaksitSatiri(t, odenen, durum);
    }).toList();
  }

  /// Henüz tamamı alınmamış ilk taksit.
  Taksit? get sonrakiTaksit => taksitDurumlari
      .where((s) => s.durum != TaksitDurumu.odendi)
      .firstOrNull
      ?.taksit;

  double get sonrakiTaksitKalan =>
      taksitDurumlari
          .where((s) => s.durum != TaksitDurumu.odendi)
          .firstOrNull
          ?.kalan ??
      0;
}
