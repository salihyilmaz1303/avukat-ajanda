import '../esitleme/birlestir.dart';
import '../models.dart';
import '../store.dart' show yeniId;
import '../tarih.dart';
import 'veri.dart';

/// Ofisteki erişim kurallarının tek yeri. Yöneticinin uygulaması çalışan
/// kutusuna yalnız [izdusum]'ün verdiğini yazar, çalışandan geleni yalnız
/// [uygula]'nın izin verdiği ölçüde işler.

/// Çalışanın hiç görmediği alan ve listeler (ücret anlaşması, tahsilat).
const gizliDosyaAlanlari = ['ucret', 'taksitler'];
const calisanListeleri = [
  'kisiler',
  'dosyalar',
  'durusmalar',
  'isler',
  'notlar',
  'belgeler',
  'masraflar',
  'gorusmeler',
  'gorusmeSablonlari',
];

List<Harita> kayitListesi(Harita veri, String tur) {
  final l = veri[tur];
  if (l is List<Harita>) return l;
  return veri[tur] = <Harita>[
    for (final e in (l as List?) ?? const []) Harita.from(e as Map),
  ];
}

Harita? kayitBul(Harita veri, String tur, String? id) =>
    kayitListesi(veri, tur).where((e) => e['id'] == id).firstOrNull;

Set<String> dosyaKisileri(Harita d) => {
  ...List<String>.from(d['muvekkilIds'] ?? const []),
  ...List<String>.from(d['karsiTarafIds'] ?? const []),
  if ((d['karsiVekilId'] ?? '') != '') d['karsiVekilId'] as String,
};

/// Yönetici kararını bekleyebilecek tebligat kaydı mı?
bool tebligatMi(Harita i) => i['uetsTarihi'] != null || i['kaynak'] != null;

class Kurallar {
  final Harita veri; // Depo JSON'u
  final OfisVerisi ofis;
  Kurallar(this.veri, this.ofis);

  bool _kisiGorur(String uye, String kisiId) {
    var bagli = false;
    for (final d in kayitListesi(veri, 'dosyalar')) {
      if (!dosyaKisileri(d).contains(kisiId)) continue;
      bagli = true;
      if (ofis.atanmis(d['id'], uye)) return true;
    }
    return !bagli && ofis.ekleyenler[kisiId] == uye;
  }

  bool gorebilir(String uye, String tur, Harita k) {
    final id = k['id'] as String;
    switch (tur) {
      case 'tahsilatlar':
        return false;
      case 'gorusmeSablonlari':
        return true;
      case 'kisiler':
        return _kisiGorur(uye, id);
      case 'dosyalar':
        return ofis.atanmis(id, uye);
      default:
        if (!calisanListeleri.contains(tur)) return false;
        final d = (k['dosyaId'] ?? '') as String;
        return d.isNotEmpty ? ofis.atanmis(d, uye) : ofis.ekleyenler[id] == uye;
    }
  }

  /// Çalışanın kutusuna yazılacak içerik.
  Harita izdusum(Uye u) {
    if (!u.aktif) return {'kapali': true};
    final gorunen = <String>{};
    final sonuc = <String, dynamic>{
      'ofisAdi': ofis.ad,
      'ben': u.id,
      for (final tur in calisanListeleri)
        tur: [
          for (final k in kayitListesi(veri, tur))
            if (gorebilir(u.id, tur, k)) _gizle(tur, k),
        ],
    };
    for (final d in sonuc['dosyalar'] as List) {
      gorunen.add((d as Map)['id'] as String);
    }
    sonuc['uyeler'] = [
      for (final x in ofis.uyeler) {'id': x.id, 'ad': x.ad, 'aktif': x.aktif},
    ];
    sonuc['atamalar'] = [
      for (final a in ofis.atamalar)
        if (gorunen.contains(a.dosyaId)) a.toJson(),
    ];
    sonuc['gorevler'] = [
      for (final g in ofis.gorevler)
        if (g.atanan == u.id) g.toJson(),
    ];
    sonuc['bildirimler'] = [
      for (final b in ofis.bildirimler)
        if (b.alici == u.id) b.toJson(),
    ];
    sonuc['islenenler'] = [
      for (final i in ofis.islenenler)
        if (i.id.startsWith('${u.id}|')) i.toJson(),
    ];
    return sonuc;
  }

  static Harita _gizle(String tur, Harita k) => tur != 'dosyalar'
      ? k
      : {
          for (final e in k.entries)
            if (!gizliDosyaAlanlari.contains(e.key)) e.key: e.value,
        };

  // ---------------------------------------------------------- Yönetici

  void bildir(
    String alici,
    String tur,
    String metin, {
    String? isId,
    String? dosyaId,
    String? gorevId,
  }) {
    ofis.bildirimler.insert(
      0,
      OfisBildirimi(
        id: yeniId(),
        alici: alici,
        tur: tur,
        metin: metin,
        isId: isId,
        dosyaId: dosyaId,
        gorevId: gorevId,
        zaman: DateTime.now(),
      ),
    );
    if (ofis.bildirimler.length > 400) {
      ofis.bildirimler.removeRange(400, ofis.bildirimler.length);
    }
  }

  void hareket(String kim, String metin, {Harita? eski}) {
    ofis.hareketler.insert(
      0,
      Hareket(yeniId(), kim, metin, DateTime.now(), eski: eski),
    );
    if (ofis.hareketler.length > 500) {
      ofis.hareketler.removeRange(500, ofis.hareketler.length);
    }
  }

  static String baslik(String tur, Harita k) {
    String s(String a) => '${k[a] ?? ''}'.trim();
    final b = switch (tur) {
      'dosyalar' => [
        s('mahkeme'),
        s('esasNo'),
        if (s('esasNo').isEmpty) s('konu'),
      ].where((e) => e.isNotEmpty).join(' '),
      'kisiler' || 'belgeler' || 'gorusmeSablonlari' => s('ad'),
      'isler' || 'gorusmeler' => s('baslik'),
      'durusmalar' =>
        '${gunFmt(DateTime.tryParse(s('tarih')) ?? DateTime(2000))} duruşması',
      'notlar' =>
        s('metin').length > 60 ? '${s('metin').substring(0, 60)}…' : s('metin'),
      'masraflar' => '${s('tur')} ${s('aciklama')}'.trim(),
      _ => '',
    };
    return b.isEmpty ? (turAdlari[tur] ?? tur) : b;
  }

  static const turAdlari = {
    'dosyalar': 'dosya',
    'kisiler': 'kişi',
    'belgeler': 'belge',
    'isler': 'süre',
    'durusmalar': 'duruşma',
    'notlar': 'not',
    'masraflar': 'masraf',
    'gorusmeler': 'görüşme',
    'gorusmeSablonlari': 'görüşme şablonu',
  };

  void ata(String dosyaId, String uyeId, {bool haber = true}) {
    if (ofis.atanmis(dosyaId, uyeId)) return;
    ofis.atamalar.add(Atama(dosyaId, uyeId));
    final b = baslik(
      'dosyalar',
      kayitBul(veri, 'dosyalar', dosyaId) ?? const {},
    );
    if (haber) {
      bildir(uyeId, 'dosya', 'Size dosya atandı: $b', dosyaId: dosyaId);
    }
    hareket(yoneticiKimligi, '$b dosyası ${ofis.kisiAdi(uyeId)} için açıldı');
  }

  void atamaKaldir(String dosyaId, String uyeId) {
    ofis.atamalar.removeWhere((a) => a.dosyaId == dosyaId && a.uyeId == uyeId);
    final b = baslik(
      'dosyalar',
      kayitBul(veri, 'dosyalar', dosyaId) ?? const {},
    );
    hareket(
      yoneticiKimligi,
      '$b dosyası ${ofis.kisiAdi(uyeId)} için kapatıldı',
    );
  }

  void gorevKaydet(Gorev g) {
    if (g.dosyaId != null) ata(g.dosyaId!, g.atanan, haber: false);
    final i = ofis.gorevler.indexWhere((x) => x.id == g.id);
    if (i < 0) {
      ofis.gorevler.insert(0, g);
    } else {
      ofis.gorevler[i] = g;
    }
    bildir(
      g.atanan,
      'gorev',
      '${i < 0 ? 'Yeni iş' : 'İş güncellendi'}: ${g.baslik}',
      gorevId: g.id,
      dosyaId: g.dosyaId,
      isId: g.isId,
    );
    hareket(
      yoneticiKimligi,
      '"${g.baslik}" işi ${ofis.kisiAdi(g.atanan)} kişisine verildi',
    );
  }

  void gorevDurumu(Gorev g, GorevDurumu d, {String? yanit}) {
    g.durum = d;
    if (yanit != null) g.yanit = yanit;
    bildir(
      g.atanan,
      'gorev',
      '${switch (d) {
        GorevDurumu.tamamlandi => 'İş onaylandı',
        GorevDurumu.iade => 'Düzeltme istendi',
        _ => 'İş yeniden açıldı',
      }}: ${g.baslik}',
      gorevId: g.id,
      dosyaId: g.dosyaId,
    );
    hareket(yoneticiKimligi, '"${g.baslik}": ${d.ad}');
  }

  /// [uyeId] boşsa dosyaya bakan devam eder; doluysa dosya ona da açılır,
  /// önceki bakanların erişimi sürer.
  void tebligatKarari(String isId, String? uyeId) {
    final i = kayitBul(veri, 'isler', isId)!;
    final dosyaId = i['dosyaId'] as String?;
    final b = baslik('isler', i);
    if (uyeId != null) {
      if ((dosyaId ?? '').isEmpty) {
        throw StateError('Önce tebligatı bir dosyaya bağlayın.');
      }
      ata(dosyaId!, uyeId, haber: false);
      bildir(
        uyeId,
        'tebligat',
        'Size tebligat atandı: $b',
        isId: isId,
        dosyaId: dosyaId,
      );
    } else {
      for (final u in ofis.dosyayaBakanlar(dosyaId)) {
        bildir(
          u.id,
          'tebligat',
          'Bu tebligatla siz ilgileniyorsunuz: $b',
          isId: isId,
          dosyaId: dosyaId,
        );
      }
    }
    ofis.kararlar
      ..removeWhere((k) => k.id == isId)
      ..add(Karar(isId, uyeId, DateTime.now()));
    hareket(
      yoneticiKimligi,
      uyeId == null
          ? '"$b" tebligatında dosyaya bakan devam ediyor'
          : '"$b" tebligatı ${ofis.kisiAdi(uyeId)} kişisine atandı',
    );
  }

  /// Ayrılan kişinin dosya ve bitmemiş işlerini başkasına geçirir.
  int devret(String eski, String yeni) {
    final dosyalar = [
      for (final a in ofis.atamalar)
        if (a.uyeId == eski) a.dosyaId,
    ];
    for (final d in dosyalar) {
      if (!ofis.atanmis(d, yeni)) ofis.atamalar.add(Atama(d, yeni));
    }
    ofis.atamalar.removeWhere((a) => a.uyeId == eski);
    for (final g in ofis.gorevler) {
      if (g.atanan == eski && !g.bitti) g.atanan = yeni;
    }
    // Dosyasız kayıtlar da yeni kişiye geçer.
    for (final e in ofis.ekleyenler.entries.toList()) {
      if (e.value == eski) ofis.ekleyenler[e.key] = yeni;
    }
    bildir(yeni, 'dosya', '${dosyalar.length} dosya size devredildi.');
    hareket(
      yoneticiKimligi,
      '${ofis.kisiAdi(eski)} kişisinin ${dosyalar.length} dosyası '
      '${ofis.kisiAdi(yeni)} kişisine devredildi',
    );
    return dosyalar.length;
  }

  /// Yöneticide silinmiş kayıtlara ait ofis bilgilerini temizler.
  void temizle() {
    final dosyalar = {
      for (final d in kayitListesi(veri, 'dosyalar')) d['id'] as String,
    };
    ofis.atamalar.removeWhere((a) => !dosyalar.contains(a.dosyaId));
    for (final g in ofis.gorevler) {
      if (g.dosyaId != null && !dosyalar.contains(g.dosyaId)) {
        g.dosyaId = null;
        g.isId = null;
      }
    }
    final hepsi = {
      for (final t in calisanListeleri)
        for (final k in kayitListesi(veri, t)) k['id'] as String,
    };
    ofis.ekleyenler.removeWhere((k, _) => !hepsi.contains(k));
    ofis.kararlar.removeWhere((k) => !hepsi.contains(k.id));
  }

  // ----------------------------------------------------------- Çalışan

  /// Bir çalışan cihazından gelen değişiklikleri sırayla işler. Reddedilenler
  /// nedeniyle birlikte çalışana geri bildirilir. İşlenen varsa true döner.
  bool uygula(Uye u, String cihaz, List<Degisiklik> liste) {
    if (!u.aktif) return false;
    final anahtar = '${u.id}|$cihaz';
    var isl = ofis.islenenler.where((i) => i.id == anahtar).firstOrNull;
    final yeniler = liste.where((d) => d.sira > (isl?.sira ?? 0)).toList()
      ..sort((a, b) => a.sira.compareTo(b.sira));
    if (yeniler.isEmpty) return false;
    if (isl == null) ofis.islenenler.add(isl = Islenen(anahtar, 0));
    for (final d in yeniler) {
      String? red;
      try {
        red = d.tur == 'gorev' ? _gorevIsle(u, d) : _isle(u, d);
      } catch (_) {
        red = 'Kayıt okunamadı.';
      }
      isl.sira = d.sira;
      if (red != null) {
        isl.redler.add({'sira': d.sira, 'mesaj': red});
        if (isl.redler.length > 30) isl.redler.removeAt(0);
      }
    }
    return true;
  }

  String? _gorevIsle(Uye u, Degisiklik d) {
    final g = ofis.gorevler
        .where((g) => g.id == d.id && g.atanan == u.id)
        .firstOrNull;
    if (g == null) return 'İş bulunamadı.';
    final durum = GorevDurumu.values.asNameMap()[d.alanlar['durum']];
    if (g.bitti ||
        (durum != GorevDurumu.yapiliyor && durum != GorevDurumu.kontrolde)) {
      return 'İşi yalnız yönetici onaylayabilir ya da iade edebilir.';
    }
    g.durum = durum!;
    if (d.alanlar['yanit'] is String) g.yanit = d.alanlar['yanit'];
    final m = durum == GorevDurumu.yapiliyor
        ? '${u.ad} işe başladı: ${g.baslik}'
        : '${u.ad} işi kontrole gönderdi: ${g.baslik}';
    bildir(
      yoneticiKimligi,
      'gorev',
      m,
      gorevId: g.id,
      dosyaId: g.dosyaId,
      isId: g.isId,
    );
    hareket(u.id, m);
    return null;
  }

  String? _isle(Uye u, Degisiklik d) {
    if (!calisanListeleri.contains(d.tur) || d.id.isEmpty) {
      return 'Bu bilgiyi yalnız yönetici yazabilir.';
    }
    final liste = kayitListesi(veri, d.tur);
    final i = liste.indexWhere((k) => k['id'] == d.id);
    final eski = i < 0 ? null : liste[i];
    if (eski != null && !gorebilir(u.id, d.tur, eski)) {
      return 'Bu kayda erişiminiz yok.';
    }
    final ad = turAdlari[d.tur];

    if (d.islem == 'sil') {
      if (eski == null) return null;
      final b = baslik(d.tur, eski);
      final bagliKisi =
          d.tur == 'kisiler' &&
          kayitListesi(
            veri,
            'dosyalar',
          ).any((x) => dosyaKisileri(x).contains(d.id));
      if (d.tur == 'dosyalar' ||
          d.tur == 'gorusmeSablonlari' ||
          ofis.ekleyenler[d.id] != u.id ||
          bagliKisi) {
        return '"$b" kaydını yalnız yönetici silebilir.';
      }
      liste.removeAt(i);
      hareket(u.id, '${u.ad} $ad sildi: $b', eski: eski);
      if (d.tur == 'isler') {
        bildir(
          yoneticiKimligi,
          'son_gun',
          '${u.ad} bir süre kaydını sildi: $b',
          dosyaId: eski['dosyaId'],
        );
      }
      return null;
    }

    if (eski == null && d.islem != 'ekle') {
      return 'Yönetici bu kaydı silmiş; değişiklik işlenmedi.';
    }
    final yeni = eski == null ? <String, dynamic>{'id': d.id} : kopya(eski);
    var korundu = false;
    for (final e in d.alanlar.entries) {
      if (e.key == 'id' || e.key == 'uzakId') continue;
      if (d.tur == 'dosyalar' && gizliDosyaAlanlari.contains(e.key)) continue;
      if (eski != null &&
          !ayniDeger(eski[e.key], d.onceki[e.key]) &&
          !ayniDeger(eski[e.key], e.value)) {
        korundu = true; // yönetici aynı alanı bu arada değiştirmiş
        continue;
      }
      yeni[e.key] = e.value;
    }

    if (d.tur != 'dosyalar' &&
        d.tur != 'kisiler' &&
        d.tur != 'gorusmeSablonlari') {
      final y = (yeni['dosyaId'] ?? '') as String;
      final o = (eski?['dosyaId'] ?? '') as String;
      if (y != o || eski == null) {
        if (y.isNotEmpty && !ofis.atanmis(y, u.id)) {
          return 'Kaydın bağlandığı dosya size atanmamış.';
        }
        if (o.isNotEmpty && y.isEmpty && ofis.ekleyenler[d.id] != u.id) {
          return 'Bu kaydı dosyadan yalnız yönetici çıkarabilir.';
        }
      }
    }
    if (d.tur == 'dosyalar') {
      final onceki = eski == null ? <String>{} : dosyaKisileri(eski);
      for (final k in dosyaKisileri(yeni)) {
        if (!onceki.contains(k) && !_kisiGorur(u.id, k)) {
          return 'Dosyadaki bir kişiye erişiminiz yok.';
        }
      }
    }
    if (d.tur == 'belgeler') {
      final a = '${yeni['dosyaAdi']}';
      if (eski != null && a != eski['dosyaAdi']) {
        return 'Belgenin dosya adı değiştirilemez.';
      }
      // Ad yöneticinin diskinde kullanılır: klasör ayıracı kabul edilmez.
      if (!RegExp(r'^[\wçğıöşüÇĞİÖŞÜ-]+(\.\w+)?$').hasMatch(a) ||
          (eski == null && liste.any((k) => k['dosyaAdi'] == a))) {
        return 'Belge kabul edilmedi.';
      }
    }
    _bicimDenetle(d.tur, yeni);

    final b = baslik(d.tur, yeni);
    if (eski == null) {
      liste.add(yeni);
      ofis.ekleyenler[d.id] = u.id;
      hareket(u.id, '${u.ad} $ad ekledi: $b');
      if (d.tur == 'dosyalar') {
        ofis.atamalar.add(Atama(d.id, u.id));
        final ayni = liste.any(
          (x) =>
              x['id'] != d.id &&
              _sade(x['esasNo']).isNotEmpty &&
              _sade(x['esasNo']) == _sade(yeni['esasNo']) &&
              _sade(x['mahkeme']) == _sade(yeni['mahkeme']),
        );
        bildir(
          yoneticiKimligi,
          'dosya',
          '${u.ad} dosya ekledi: $b'
              '${ayni ? '. Dikkat: aynı esas no ile ofiste başka bir kayıt var.' : ''}',
          dosyaId: d.id,
        );
      }
      if (d.tur == 'isler' && tebligatMi(yeni)) {
        bildir(
          yoneticiKimligi,
          'tebligat',
          '${u.ad} tebligat çekti: $b',
          isId: d.id,
          dosyaId: yeni['dosyaId'],
        );
      }
    } else {
      liste[i] = yeni;
      hareket(u.id, '${u.ad} $ad değiştirdi: $b');
      if (d.tur == 'isler' && !ayniDeger(eski['sonGun'], yeni['sonGun'])) {
        String g(Object? v) => gunFmt(DateTime.parse('$v'));
        bildir(
          yoneticiKimligi,
          'son_gun',
          '${u.ad} son günü değiştirdi: $b '
              '(${g(eski['sonGun'])} → ${g(yeni['sonGun'])})',
          isId: d.id,
          dosyaId: yeni['dosyaId'],
        );
      }
    }
    return korundu
        ? '"$b": yönetici aynı bilgiyi değiştirmiş, onun yazdığı korundu.'
        : null;
  }

  static String _sade(Object? s) =>
      '${s ?? ''}'.toLowerCase().replaceAll(RegExp(r'[^0-9a-zçğıöşü/]'), '');

  /// Bozuk kayıt yöneticinin verisini okunamaz hâle getirmesin.
  static void _bicimDenetle(String tur, Harita k) {
    final Object _ = switch (tur) {
      'kisiler' => Kisi.fromJson(k).toJson(),
      'dosyalar' => Dosya.fromJson(k).toJson(),
      'durusmalar' => Durusma.fromJson(k).toJson(),
      'isler' => Is.fromJson(k).toJson(),
      'notlar' => Not.fromJson(k).toJson(),
      'belgeler' => Belge.fromJson(k).toJson(),
      'masraflar' => Masraf.fromJson(k).toJson(),
      'gorusmeler' => Gorusme.fromJson(k).toJson(),
      _ => GorusmeSablonu.fromJson(k).toJson(),
    };
  }
}

/// İki kayıt durumu arasındaki farkı değişiklik listesine çevirir.
List<Degisiklik> farkCikar(Harita once, Harita sonra, int sonSira) {
  final l = <Degisiklik>[];
  var sira = sonSira;
  // Kişiler dosyalardan, dosyalar bağlı kayıtlardan önce gitsin.
  for (final tur in calisanListeleri) {
    final o = {for (final k in kayitListesi(once, tur)) k['id'] as String: k};
    for (final k in kayitListesi(sonra, tur)) {
      final e = o[k['id']];
      if (e == null) {
        l.add(Degisiklik(++sira, tur, k['id'], 'ekle', alanlar: kopya(k)));
        continue;
      }
      final alan = <String, dynamic>{}, onceki = <String, dynamic>{};
      for (final a in {...k.keys, ...e.keys}) {
        if (!ayniDeger(k[a], e[a])) {
          alan[a] = k[a];
          onceki[a] = e[a];
        }
      }
      if (alan.isNotEmpty) {
        l.add(
          Degisiklik(
            ++sira,
            tur,
            k['id'],
            'degistir',
            alanlar: kopya(alan),
            onceki: kopya(onceki),
          ),
        );
      }
    }
  }
  for (final tur in calisanListeleri.reversed) {
    final s = {for (final k in kayitListesi(sonra, tur)) k['id']};
    for (final k in kayitListesi(once, tur)) {
      if (!s.contains(k['id'])) {
        l.add(Degisiklik(++sira, tur, k['id'], 'sil'));
      }
    }
  }
  return l;
}

/// Henüz işlenmemiş değişiklikleri çalışanın kendi ekranına yansıtır.
Harita ustuneUygula(Harita taban, List<Degisiklik> liste) {
  final v = kopya({for (final k in kayitListeleri) k: taban[k] ?? const []});
  for (final d in liste) {
    if (!calisanListeleri.contains(d.tur)) continue;
    final l = kayitListesi(v, d.tur);
    final i = l.indexWhere((k) => k['id'] == d.id);
    if (d.islem == 'sil') {
      if (i >= 0) l.removeAt(i);
    } else if (i >= 0) {
      l[i] = {...l[i], ...d.alanlar};
    } else if (d.islem == 'ekle') {
      l.add({...d.alanlar, 'id': d.id});
    }
  }
  return v;
}
