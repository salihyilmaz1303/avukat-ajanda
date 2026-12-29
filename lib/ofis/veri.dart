import 'dart:convert';

/// Ofis (kurumsal mod) verisi: üyeler, atamalar, işler, bildirimler.
/// Dosya, duruşma, süre gibi kayıtlar bireysel moddaki gibi Depo'da durur.

const yoneticiKimligi = 'yonetici';

typedef Harita = Map<String, dynamic>;

List<T> _oku<T>(Object? l, T Function(Harita) f) =>
    ((l as List?) ?? const []).map((e) => f(Harita.from(e as Map))).toList();

DateTime? _tarih(Object? v) => v == null ? null : DateTime.parse(v as String);

/// Çalışan. [gelen], [giden], [paket]: yöneticinin Drive'ında bu çalışana
/// ayrılmış üç dosyanın kimlikleri.
class Uye {
  String id, ad, eposta, gelen, giden, paket;
  bool aktif;
  Uye({
    required this.id,
    required this.ad,
    this.eposta = '',
    this.gelen = '',
    this.giden = '',
    this.paket = '',
    this.aktif = true,
  });
  Harita toJson() => {
    'id': id,
    'ad': ad,
    'eposta': eposta,
    'gelen': gelen,
    'giden': giden,
    'paket': paket,
    'aktif': aktif,
  };
  factory Uye.fromJson(Harita j) => Uye(
    id: j['id'],
    ad: j['ad'] ?? '',
    eposta: j['eposta'] ?? '',
    gelen: j['gelen'] ?? '',
    giden: j['giden'] ?? '',
    paket: j['paket'] ?? '',
    aktif: j['aktif'] ?? true,
  );
}

/// Bir dosyanın bir çalışana açık olması.
class Atama {
  final String dosyaId, uyeId;
  const Atama(this.dosyaId, this.uyeId);
  String get id => '$dosyaId|$uyeId';
  Harita toJson() => {'id': id, 'dosya': dosyaId, 'uye': uyeId};
  factory Atama.fromJson(Harita j) => Atama(j['dosya'], j['uye']);
}

enum GorevDurumu {
  yeni('Yeni'),
  yapiliyor('Yapılıyor'),
  kontrolde('Kontrol bekliyor'),
  iade('Düzeltme istendi'),
  tamamlandi('Tamamlandı');

  final String ad;
  const GorevDurumu(this.ad);
}

/// Yöneticinin bir çalışana verdiği iş (ör. dava dilekçesi yaz).
class Gorev {
  String id, baslik, aciklama, atanan, yanit;
  String? dosyaId;
  String? isId; // bağlı tebligat / süre
  DateTime? sonGun;
  GorevDurumu durum;
  DateTime olusturma;
  Gorev({
    required this.id,
    required this.baslik,
    required this.atanan,
    this.aciklama = '',
    this.yanit = '',
    this.dosyaId,
    this.isId,
    this.sonGun,
    this.durum = GorevDurumu.yeni,
    DateTime? olusturma,
  }) : olusturma = olusturma ?? DateTime.now();
  bool get bitti => durum == GorevDurumu.tamamlandi;
  Harita toJson() => {
    'id': id,
    'baslik': baslik,
    'aciklama': aciklama,
    'atanan': atanan,
    'yanit': yanit,
    'dosyaId': dosyaId,
    'isId': isId,
    'sonGun': sonGun?.toIso8601String(),
    'durum': durum.name,
    'olusturma': olusturma.toIso8601String(),
  };
  factory Gorev.fromJson(Harita j) => Gorev(
    id: j['id'],
    baslik: j['baslik'] ?? '',
    aciklama: j['aciklama'] ?? '',
    atanan: j['atanan'] ?? '',
    yanit: j['yanit'] ?? '',
    dosyaId: j['dosyaId'],
    isId: j['isId'],
    sonGun: _tarih(j['sonGun']),
    durum: GorevDurumu.values.asNameMap()[j['durum']] ?? GorevDurumu.yeni,
    olusturma: _tarih(j['olusturma']),
  );
}

/// Yöneticinin tebligat hakkındaki kararı. [atanan] boşsa dosyaya bakan
/// devam eder.
class Karar {
  final String id; // süre kaydının (Is) kimliği
  final String? atanan;
  final DateTime zaman;
  Karar(this.id, this.atanan, this.zaman);
  Harita toJson() => {
    'id': id,
    'atanan': atanan,
    'zaman': zaman.toIso8601String(),
  };
  factory Karar.fromJson(Harita j) =>
      Karar(j['id'], j['atanan'], _tarih(j['zaman'])!);
}

class OfisBildirimi {
  final String id, alici, tur, metin;
  final String? isId, dosyaId, gorevId;
  final DateTime zaman;
  OfisBildirimi({
    required this.id,
    required this.alici,
    required this.tur,
    required this.metin,
    this.isId,
    this.dosyaId,
    this.gorevId,
    required this.zaman,
  });
  Harita toJson() => {
    'id': id,
    'alici': alici,
    'tur': tur,
    'metin': metin,
    'isId': isId,
    'dosyaId': dosyaId,
    'gorevId': gorevId,
    'zaman': zaman.toIso8601String(),
  };
  factory OfisBildirimi.fromJson(Harita j) => OfisBildirimi(
    id: j['id'],
    alici: j['alici'] ?? '',
    tur: j['tur'] ?? '',
    metin: j['metin'] ?? '',
    isId: j['isId'],
    dosyaId: j['dosyaId'],
    gorevId: j['gorevId'],
    zaman: _tarih(j['zaman'])!,
  );
}

/// Kim ne yaptı (yalnız yönetici görür).
class Hareket {
  final String id, kim, metin;
  final DateTime zaman;
  final Harita? eski; // silinen kaydın son hâli
  Hareket(this.id, this.kim, this.metin, this.zaman, {this.eski});
  Harita toJson() => {
    'id': id,
    'kim': kim,
    'metin': metin,
    'zaman': zaman.toIso8601String(),
    if (eski != null) 'eski': eski,
  };
  factory Hareket.fromJson(Harita j) => Hareket(
    j['id'],
    j['kim'] ?? '',
    j['metin'] ?? '',
    _tarih(j['zaman'])!,
    eski: j['eski'] == null ? null : Harita.from(j['eski'] as Map),
  );
}

/// Bir dosyanın Drive klasörü ve klasörün açıldığı çalışanlar.
class Klasor {
  final String id; // dosya kimliği
  final String uzakId;
  final List<String> paylasilan;
  Klasor(this.id, this.uzakId, [List<String>? p]) : paylasilan = p ?? [];
  Harita toJson() => {'id': id, 'uzakId': uzakId, 'paylasilan': paylasilan};
  factory Klasor.fromJson(Harita j) =>
      Klasor(j['id'], j['uzakId'], List<String>.from(j['paylasilan'] ?? []));
}

/// Bir çalışan cihazından işlenen son değişiklik ve reddedilenler.
class Islenen {
  final String id; // uyeId|cihaz
  int sira;
  List<Harita> redler; // {sira, mesaj}
  Islenen(this.id, this.sira, [List<Harita>? r]) : redler = r ?? [];
  Harita toJson() => {'id': id, 'sira': sira, 'redler': redler};
  factory Islenen.fromJson(Harita j) =>
      Islenen(j['id'], j['sira'] ?? 0, _oku(j['redler'], (e) => e));
}

const ofisListeleri = [
  'uyeler',
  'atamalar',
  'gorevler',
  'kararlar',
  'bildirimler',
  'hareketler',
  'klasorler',
  'islenenler',
  'ekleyenler',
];

class OfisVerisi {
  String ad;
  String kokKlasor;
  final List<Uye> uyeler;
  final List<Atama> atamalar;
  final List<Gorev> gorevler;
  final List<Karar> kararlar;
  final List<OfisBildirimi> bildirimler;
  final List<Hareket> hareketler;
  final List<Klasor> klasorler;
  final List<Islenen> islenenler;

  /// Kaydı ekleyen çalışan (kayıt → üye). Yöneticinin ekledikleri yazılmaz.
  final Map<String, String> ekleyenler;

  OfisVerisi({this.ad = '', this.kokKlasor = ''})
    : uyeler = [],
      atamalar = [],
      gorevler = [],
      kararlar = [],
      bildirimler = [],
      hareketler = [],
      klasorler = [],
      islenenler = [],
      ekleyenler = {};

  OfisVerisi.fromJson(Harita j)
    : ad = j['ofisAdi'] ?? '',
      kokKlasor = j['kokKlasor'] ?? '',
      uyeler = _oku(j['uyeler'], Uye.fromJson),
      atamalar = _oku(j['atamalar'], Atama.fromJson),
      gorevler = _oku(j['gorevler'], Gorev.fromJson),
      kararlar = _oku(j['kararlar'], Karar.fromJson),
      bildirimler = _oku(j['bildirimler'], OfisBildirimi.fromJson),
      hareketler = _oku(j['hareketler'], Hareket.fromJson),
      klasorler = _oku(j['klasorler'], Klasor.fromJson),
      islenenler = _oku(j['islenenler'], Islenen.fromJson),
      ekleyenler = {
        for (final e in _oku(j['ekleyenler'], (e) => e))
          e['id'] as String: e['uye'] as String,
      };

  Harita toJson() => {
    'ofisAdi': ad,
    'kokKlasor': kokKlasor,
    'uyeler': [for (final e in uyeler) e.toJson()],
    'atamalar': [for (final e in atamalar) e.toJson()],
    'gorevler': [for (final e in gorevler) e.toJson()],
    'kararlar': [for (final e in kararlar) e.toJson()],
    'bildirimler': [for (final e in bildirimler) e.toJson()],
    'hareketler': [for (final e in hareketler) e.toJson()],
    'klasorler': [for (final e in klasorler) e.toJson()],
    'islenenler': [for (final e in islenenler) e.toJson()],
    'ekleyenler': [
      for (final e in ekleyenler.entries) {'id': e.key, 'uye': e.value},
    ],
  };

  Uye? uye(String? id) => uyeler.where((u) => u.id == id).firstOrNull;
  String kisiAdi(String? id) =>
      id == yoneticiKimligi ? 'Yönetici' : uye(id)?.ad ?? 'Bilinmeyen kişi';
  bool atanmis(String? dosyaId, String uyeId) =>
      atamalar.any((a) => a.dosyaId == dosyaId && a.uyeId == uyeId);
  List<Uye> dosyayaBakanlar(String? dosyaId) => [
    for (final u in uyeler)
      if (u.aktif && atanmis(dosyaId, u.id)) u,
  ];
  Karar? karar(String isId) => kararlar.where((k) => k.id == isId).firstOrNull;
}

/// Bir çalışan cihazının yaptığı tek değişiklik.
class Degisiklik {
  final int sira;
  final String tur; // kayıt listesi adı ya da 'gorev'
  final String id;
  final String islem; // 'ekle' | 'degistir' | 'sil'
  final Harita alanlar; // yeni değerler
  final Harita onceki; // değişen alanların eski değerleri
  Degisiklik(
    this.sira,
    this.tur,
    this.id,
    this.islem, {
    this.alanlar = const {},
    this.onceki = const {},
  });
  Harita toJson() => {
    'sira': sira,
    'tur': tur,
    'id': id,
    'islem': islem,
    'alanlar': alanlar,
    'onceki': onceki,
  };
  factory Degisiklik.fromJson(Harita j) => Degisiklik(
    j['sira'] as int,
    j['tur'] as String,
    j['id'] as String,
    j['islem'] as String,
    alanlar: Harita.from((j['alanlar'] as Map?) ?? const {}),
    onceki: Harita.from((j['onceki'] as Map?) ?? const {}),
  );
}

bool ayniDeger(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
Harita kopya(Harita j) => jsonDecode(jsonEncode(j)) as Harita;
