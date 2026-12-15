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
  'Diğer',
];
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

  Belge({
    required this.id,
    required this.dosyaId,
    required this.ad,
    required this.tur,
    required this.tarih,
    required this.dosyaAdi,
    this.boyut = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dosyaId': dosyaId,
    'ad': ad,
    'tur': tur,
    'tarih': _iso(tarih),
    'dosyaAdi': dosyaAdi,
    'boyut': boyut,
  };

  factory Belge.fromJson(Map<String, dynamic> j) => Belge(
    id: j['id'],
    dosyaId: j['dosyaId'],
    ad: j['ad'] ?? '',
    tur: j['tur'] ?? 'Diğer',
    tarih: _date(j['tarih'])!,
    dosyaAdi: j['dosyaAdi'] ?? '',
    boyut: j['boyut'] ?? 0,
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
  });

  bool get otomatik => kaynak != null;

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
