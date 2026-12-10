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
  }) : muvekkilIds = muvekkilIds ?? [],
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
  int? sureMiktar;
  String sureBirim; // gün / hafta / ay
  DateTime sonGun;
  bool kesin;
  bool tamamlandi;

  Is({
    required this.id,
    required this.baslik,
    this.dosyaId,
    this.tebligTarihi,
    this.sureMiktar,
    this.sureBirim = 'gün',
    required this.sonGun,
    this.kesin = false,
    this.tamamlandi = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'baslik': baslik,
    'dosyaId': dosyaId,
    'tebligTarihi': _iso(tebligTarihi),
    'sureMiktar': sureMiktar,
    'sureBirim': sureBirim,
    'sonGun': _iso(sonGun),
    'kesin': kesin,
    'tamamlandi': tamamlandi,
  };

  factory Is.fromJson(Map<String, dynamic> j) => Is(
    id: j['id'],
    baslik: j['baslik'] ?? '',
    dosyaId: j['dosyaId'],
    tebligTarihi: _date(j['tebligTarihi']),
    sureMiktar: j['sureMiktar'],
    sureBirim: j['sureBirim'] ?? 'gün',
    sonGun: _date(j['sonGun'])!,
    kesin: j['kesin'] ?? false,
    tamamlandi: j['tamamlandi'] ?? false,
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
