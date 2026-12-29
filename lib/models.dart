// Veri modelleri. Tüm kayıtlar JSON olarak tek bir belgede saklanır;
// bu yapı ileride Google Drive eşitlemesine de doğrudan uyar.

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);
String? _iso(DateTime? d) => d?.toIso8601String();

const dosyaTurleri = [
  'Hukuk',
  'Ceza',
  'İdare',
  'İcra',
  'Arabuluculuk',
  'Danışmanlık',
  'Sözleşme hazırlama',
  'Diğer',
];

/// Mahkemesi ve esas numarası olmayabilecek iş türleri.
const davasizTurler = {
  'Danışmanlık',
  'Sözleşme hazırlama',
  'Arabuluculuk',
  'Diğer',
};
const dosyaDurumlari = [
  'Derdest',
  'Karar verildi',
  'İstinafta',
  'Temyizde',
  'Kesinleşti',
  'Kapandı / Arşiv',
];
const muvekkilSifatlari = [
  'Davacı',
  'Davalı',
  'Müşteki',
  'Sanık',
  'Katılan',
  'Alacaklı',
  'Borçlu',
  'Başvurucu',
  'Diğer',
];
const durusmaTurleri = [
  'Ön inceleme',
  'Tahkikat',
  'Keşif',
  'Bilirkişi',
  'Karar',
  'Diğer',
];
const belgeTurleri = [
  'Dava dilekçesi',
  'Cevap dilekçesi',
  'Cevaba cevap / ikinci cevap',
  'Tensip zaptı',
  'Ara karar',
  'Duruşma zaptı',
  'Bilirkişi raporu',
  'Gerekçeli karar',
  'İstinaf (BAM) kararı',
  'Yargıtay kararı',
  'Tebligat',
  'Tebligat üst yazısı',
  'Emsal karar',
  'Makbuz',
  'Diğer',
];
const masrafTurleri = [
  'Harç',
  'Gider avansı',
  'Bilirkişi ücreti',
  'Tebligat / posta',
  'Yol / konaklama',
  'Diğer',
];
const tahsilatTurleri = ['Vekalet ücreti', 'Masraf avansı'];
const kisiRolleri = [
  'Müvekkil',
  'Karşı taraf',
  'Avukat',
  'Bilirkişi',
  'Tanık',
  'Diğer',
];

class Dosya {
  String id;
  String esasNo;
  String mahkeme;
  String tur;
  String konu;
  List<String> muvekkilIds;
  String muvekkilSifati;
  List<String> karsiTarafIds;
  String? karsiVekilId;
  String durum;
  DateTime? acilisTarihi;
  double? davaDegeri;
  String icNo;
  List<String> etiketler;
  bool arsiv;
  double? ucret; // müvekkille anlaşılan vekalet ücreti
  List<Taksit> taksitler;

  Dosya({
    required this.id,
    required this.esasNo,
    required this.mahkeme,
    this.tur = 'Hukuk',
    this.konu = '',
    List<String>? muvekkilIds,
    this.muvekkilSifati = 'Davacı',
    List<String>? karsiTarafIds,
    this.karsiVekilId,
    this.durum = 'Derdest',
    this.acilisTarihi,
    this.davaDegeri,
    this.icNo = '',
    List<String>? etiketler,
    this.arsiv = false,
    this.ucret,
    List<Taksit>? taksitler,
  }) : taksitler = taksitler ?? [],
       muvekkilIds = muvekkilIds ?? [],
       karsiTarafIds = karsiTarafIds ?? [],
       etiketler = etiketler ?? [];

  /// Mahkemesi ve esas numarası olmayan iş (danışmanlık, sözleşme vb.).
  bool get davasiz => esasNo.trim().isEmpty && mahkeme.trim().isEmpty;

  /// Listelerde kalın yazılan ilk satır.
  String get ustBaslik =>
      esasNo.trim().isNotEmpty ? esasNo : (konu.trim().isNotEmpty ? konu : tur);

  /// İkinci satır (mahkeme ya da iş türü).
  String get altBaslik => mahkeme.trim().isNotEmpty ? mahkeme : tur;

  /// Tek satırlık başlık.
  String get baslik => davasiz
      ? [tur, if (konu.trim().isNotEmpty) konu].join(': ')
      : '$mahkeme $esasNo'.trim();

  Map<String, dynamic> toJson() => {
    'id': id,
    'esasNo': esasNo,
    'mahkeme': mahkeme,
    'tur': tur,
    'konu': konu,
    'muvekkilIds': muvekkilIds,
    'muvekkilSifati': muvekkilSifati,
    'karsiTarafIds': karsiTarafIds,
    'karsiVekilId': karsiVekilId,
    'durum': durum,
    'acilisTarihi': _iso(acilisTarihi),
    'davaDegeri': davaDegeri,
    'icNo': icNo,
    'etiketler': etiketler,
    'arsiv': arsiv,
    'ucret': ucret,
    'taksitler': taksitler.map((t) => t.toJson()).toList(),
  };

  factory Dosya.fromJson(Map<String, dynamic> j) => Dosya(
    id: j['id'],
    esasNo: j['esasNo'] ?? '',
    mahkeme: j['mahkeme'] ?? '',
    tur: j['tur'] ?? 'Hukuk',
    konu: j['konu'] ?? '',
    muvekkilIds: List<String>.from(j['muvekkilIds'] ?? const []),
    muvekkilSifati: j['muvekkilSifati'] ?? 'Davacı',
    karsiTarafIds: List<String>.from(j['karsiTarafIds'] ?? const []),
    karsiVekilId: j['karsiVekilId'],
    durum: j['durum'] ?? 'Derdest',
    acilisTarihi: _date(j['acilisTarihi']),
    davaDegeri: (j['davaDegeri'] as num?)?.toDouble(),
    icNo: j['icNo'] ?? '',
    etiketler: List<String>.from(j['etiketler'] ?? const []),
    arsiv: j['arsiv'] ?? false,
    ucret: (j['ucret'] as num?)?.toDouble(),
    taksitler: ((j['taksitler'] as List?) ?? const [])
        .map((e) => Taksit.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class Taksit {
  double tutar;
  DateTime vade;
  Taksit({required this.tutar, required this.vade});
  Map<String, dynamic> toJson() => {'tutar': tutar, 'vade': _iso(vade)};
  factory Taksit.fromJson(Map<String, dynamic> j) =>
      Taksit(tutar: (j['tutar'] as num).toDouble(), vade: _date(j['vade'])!);
}

class Belge {
  String id;
  String dosyaId;
  String ad;
  String tur;
  DateTime tarih;
  String dosyaAdi; // uygulama klasöründeki dosya adı
  int boyut;
  // UETS'den gelen tebligat belgeleri için: aynı tebligatın belgeleri
  // (tebligat + üst yazı) aynı gruptadır; bağlı süre kaydı.
  String? tebligatGrubu;
  String? isId;
  String? uzakId; // ofis: yöneticinin Drive'ındaki dosya
  // UYAP'taki evrakın kalıcı kimliği (aynı evrak tekrar indirilmesin)
  String? kaynakNo;

  Belge({
    required this.id,
    required this.dosyaId,
    required this.ad,
    required this.tur,
    required this.tarih,
    required this.dosyaAdi,
    this.boyut = 0,
    this.tebligatGrubu,
    this.isId,
    this.uzakId,
    this.kaynakNo,
  });

  /// Dosyaya bağlanmamış belge (dosyaId boş).
  bool get dosyasiz => dosyaId.isEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'ad': ad,
    'tur': tur,
    'tarih': _iso(tarih),
    'dosyaAdi': dosyaAdi,
    'boyut': boyut,
    if (tebligatGrubu != null) 'tebligatGrubu': tebligatGrubu,
    if (isId != null) 'isId': isId,
    if (uzakId != null) 'uzakId': uzakId,
    if (kaynakNo != null) 'kaynakNo': kaynakNo,
  };

  factory Belge.fromJson(Map<String, dynamic> j) => Belge(
    id: j['id'],
    dosyaId: j['dosyaId'],
    ad: j['ad'] ?? '',
    tur: j['tur'] ?? 'Diğer',
    tarih: _date(j['tarih'])!,
    dosyaAdi: j['dosyaAdi'] ?? '',
    boyut: j['boyut'] ?? 0,
    tebligatGrubu: j['tebligatGrubu'],
    isId: j['isId'],
    uzakId: j['uzakId'],
    kaynakNo: j['kaynakNo'],
  );
}

class Masraf {
  String id;
  String dosyaId;
  String tur;
  String aciklama;
  double tutar;
  DateTime tarih;
  String? makbuzId; // Belge id
  bool muvekkileYansit;

  Masraf({
    required this.id,
    required this.dosyaId,
    this.tur = 'Harç',
    this.aciklama = '',
    required this.tutar,
    required this.tarih,
    this.makbuzId,
    this.muvekkileYansit = true,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'tur': tur,
    'aciklama': aciklama,
    'tutar': tutar,
    'tarih': _iso(tarih),
    'makbuzId': makbuzId,
    'muvekkileYansit': muvekkileYansit,
  };

  factory Masraf.fromJson(Map<String, dynamic> j) => Masraf(
    id: j['id'],
    dosyaId: j['dosyaId'],
    tur: j['tur'] ?? 'Diğer',
    aciklama: j['aciklama'] ?? '',
    tutar: (j['tutar'] as num).toDouble(),
    tarih: _date(j['tarih'])!,
    makbuzId: j['makbuzId'],
    muvekkileYansit: j['muvekkileYansit'] ?? true,
  );
}

/// Müvekkilden alınan para.
class Tahsilat {
  String id;
  String dosyaId;
  String tur; // Vekalet ücreti / Masraf avansı
  double tutar;
  DateTime tarih;
  String aciklama;

  Tahsilat({
    required this.id,
    required this.dosyaId,
    this.tur = 'Vekalet ücreti',
    required this.tutar,
    required this.tarih,
    this.aciklama = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'tur': tur,
    'tutar': tutar,
    'tarih': _iso(tarih),
    'aciklama': aciklama,
  };

  factory Tahsilat.fromJson(Map<String, dynamic> j) => Tahsilat(
    id: j['id'],
    dosyaId: j['dosyaId'],
    tur: j['tur'] ?? 'Vekalet ücreti',
    tutar: (j['tutar'] as num).toDouble(),
    tarih: _date(j['tarih'])!,
    aciklama: j['aciklama'] ?? '',
  );
}

class Durusma {
  String id;
  String dosyaId;
  DateTime tarih;
  String salon;
  bool eDurusma;
  String tur;
  String sonuc;
  bool tamamlandi;

  Durusma({
    required this.id,
    required this.dosyaId,
    required this.tarih,
    this.salon = '',
    this.eDurusma = false,
    this.tur = 'Tahkikat',
    this.sonuc = '',
    this.tamamlandi = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'tarih': _iso(tarih),
    'salon': salon,
    'eDurusma': eDurusma,
    'tur': tur,
    'sonuc': sonuc,
    'tamamlandi': tamamlandi,
  };

  factory Durusma.fromJson(Map<String, dynamic> j) => Durusma(
    id: j['id'],
    dosyaId: j['dosyaId'],
    tarih: _date(j['tarih'])!,
    salon: j['salon'] ?? '',
    eDurusma: j['eDurusma'] ?? false,
    tur: j['tur'] ?? 'Tahkikat',
    sonuc: j['sonuc'] ?? '',
    tamamlandi: j['tamamlandi'] ?? false,
  );
}

/// Süre / yapılacak iş.
class Is {
  String id;
  String baslik;
  String? dosyaId;
  DateTime? tebligTarihi;
  DateTime? uetsTarihi; // e-tebligatın UETS'ye ulaştığı gün
  int? sureMiktar;
  String sureBirim; // gün / hafta / ay
  DateTime sonGun;
  bool kesin;
  bool tamamlandi;
  // Otomatik yakalanan tebligatlar için: 'e-posta', 'sms', 'uets' (+ ile)
  String? kaynak;
  String? kaynakMetni;
  // Tebliğ tarihinin nereden geldiği: 'uets', 'belge', 'liste', 'elle',
  // 'bilinmiyor' (0.3.22 ve öncesinde null)
  String? tarihKaynagi;
  // Avukatın kontrol etmesi gereken tarih uyarısı
  String? tarihNotu;

  Is({
    required this.id,
    required this.baslik,
    this.dosyaId,
    this.tebligTarihi,
    this.uetsTarihi,
    this.sureMiktar,
    this.sureBirim = 'gün',
    required this.sonGun,
    this.kesin = false,
    this.tamamlandi = false,
    this.kaynak,
    this.kaynakMetni,
    this.tarihKaynagi,
    this.tarihNotu,
  });

  bool get otomatik => kaynak != null;

  /// Tebliğ tarihi okunamadı: son gün henüz güvenilir değil, gösterilmez.
  bool get tarihBilinmiyor =>
      tarihKaynagi == 'bilinmiyor' && uetsTarihi == null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'baslik': baslik,
    'dosyaId': dosyaId,
    'tebligTarihi': _iso(tebligTarihi),
    'uetsTarihi': _iso(uetsTarihi),
    'sureMiktar': sureMiktar,
    'sureBirim': sureBirim,
    'sonGun': _iso(sonGun),
    'kesin': kesin,
    'tamamlandi': tamamlandi,
    if (kaynak != null) 'kaynak': kaynak,
    if (kaynakMetni != null) 'kaynakMetni': kaynakMetni,
    if (tarihKaynagi != null) 'tarihKaynagi': tarihKaynagi,
    if (tarihNotu != null) 'tarihNotu': tarihNotu,
  };

  factory Is.fromJson(Map<String, dynamic> j) => Is(
    id: j['id'],
    baslik: j['baslik'] ?? '',
    dosyaId: j['dosyaId'],
    tebligTarihi: _date(j['tebligTarihi']),
    uetsTarihi: _date(j['uetsTarihi']),
    sureMiktar: j['sureMiktar'],
    sureBirim: j['sureBirim'] ?? 'gün',
    sonGun: _date(j['sonGun'])!,
    kesin: j['kesin'] ?? false,
    tamamlandi: j['tamamlandi'] ?? false,
    kaynak: j['kaynak'],
    kaynakMetni: j['kaynakMetni'],
    tarihKaynagi: j['tarihKaynagi'],
    tarihNotu: j['tarihNotu'],
  );
}

class Kisi {
  String id;
  String ad;
  bool tuzel;
  String rol;
  String kimlikNo;
  String telefon;
  String eposta;
  String adres;
  String baroSicil;
  String not;

  Kisi({
    required this.id,
    required this.ad,
    this.tuzel = false,
    this.rol = 'Müvekkil',
    this.kimlikNo = '',
    this.telefon = '',
    this.eposta = '',
    this.adres = '',
    this.baroSicil = '',
    this.not = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'ad': ad,
    'tuzel': tuzel,
    'rol': rol,
    'kimlikNo': kimlikNo,
    'telefon': telefon,
    'eposta': eposta,
    'adres': adres,
    'baroSicil': baroSicil,
    'not': not,
  };

  factory Kisi.fromJson(Map<String, dynamic> j) => Kisi(
    id: j['id'],
    ad: j['ad'] ?? '',
    tuzel: j['tuzel'] ?? false,
    rol: j['rol'] ?? 'Müvekkil',
    kimlikNo: j['kimlikNo'] ?? '',
    telefon: j['telefon'] ?? '',
    eposta: j['eposta'] ?? '',
    adres: j['adres'] ?? '',
    baroSicil: j['baroSicil'] ?? '',
    not: j['not'] ?? '',
  );
}

class Not {
  String id;
  String dosyaId;
  String? durusmaId;
  DateTime tarih;
  String metin;
  bool sabit;

  Not({
    required this.id,
    required this.dosyaId,
    this.durusmaId,
    required this.tarih,
    required this.metin,
    this.sabit = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'durusmaId': durusmaId,
    'tarih': _iso(tarih),
    'metin': metin,
    'sabit': sabit,
  };

  factory Not.fromJson(Map<String, dynamic> j) => Not(
    id: j['id'],
    dosyaId: j['dosyaId'],
    durusmaId: j['durusmaId'],
    tarih: _date(j['tarih'])!,
    metin: j['metin'] ?? '',
    sabit: j['sabit'] ?? false,
  );
}

/// Müvekkil görüşme kaydı: soru-cevap listesi.
class Gorusme {
  String id;
  DateTime tarih;
  String? kisiId; // müvekkil
  String? dosyaId;
  String baslik;
  List<SoruCevap> sorular;
  String not;

  Gorusme({
    required this.id,
    required this.tarih,
    this.kisiId,
    this.dosyaId,
    this.baslik = '',
    List<SoruCevap>? sorular,
    this.not = '',
  }) : sorular = sorular ?? [];

  Map<String, dynamic> toJson() => {
    'id': id,
    'tarih': _iso(tarih),
    'kisiId': kisiId,
    'dosyaId': dosyaId,
    'baslik': baslik,
    'sorular': sorular.map((e) => e.toJson()).toList(),
    'not': not,
  };

  factory Gorusme.fromJson(Map<String, dynamic> j) => Gorusme(
    id: j['id'],
    tarih: _date(j['tarih']) ?? DateTime.now(),
    kisiId: j['kisiId'],
    dosyaId: j['dosyaId'],
    baslik: j['baslik'] ?? '',
    sorular: ((j['sorular'] as List?) ?? const [])
        .map((e) => SoruCevap.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    not: j['not'] ?? '',
  );
}

class SoruCevap {
  String soru;
  String cevap;
  SoruCevap({required this.soru, this.cevap = ''});
  Map<String, dynamic> toJson() => {'soru': soru, 'cevap': cevap};
  factory SoruCevap.fromJson(Map<String, dynamic> j) =>
      SoruCevap(soru: j['soru'] ?? '', cevap: j['cevap'] ?? '');
}

/// Avukatın düzenleyebildiği görüşme soru şablonu.
class GorusmeSablonu {
  String id;
  String ad;
  List<String> sorular;
  GorusmeSablonu({required this.id, required this.ad, List<String>? sorular})
    : sorular = sorular ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'ad': ad, 'sorular': sorular};
  factory GorusmeSablonu.fromJson(Map<String, dynamic> j) => GorusmeSablonu(
    id: j['id'],
    ad: j['ad'] ?? '',
    sorular: List<String>.from(j['sorular'] ?? const []),
  );
}

const varsayilanGorusmeSorulari = [
  'Müvekkilin adı soyadı, T.C. kimlik no ve iletişim bilgileri',
  'Karşı taraf kim? (ad, adres, varsa vekili)',
  'Olay nedir? Kısaca ne oldu?',
  'Olay ne zaman ve nerede oldu?',
  'Elinizde hangi belgeler var? (sözleşme, yazışma, fatura, fotoğraf)',
  'Tanık var mı? Kimler?',
  'Daha önce bu konuda dava, icra takibi ya da şikâyet oldu mu?',
  'Size bir tebligat ya da ihtarname geldi mi? Ne zaman?',
  'Talebiniz ve beklentiniz nedir?',
  'Uyuşmazlığın parasal değeri nedir?',
  'Arabuluculuğa başvuruldu mu?',
  'Ücret ve masraf konusunda konuşulanlar',
];
