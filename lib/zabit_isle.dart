import 'models.dart';
import 'store.dart';
import 'tarih.dart';
import 'zabit.dart';

/// Zaptın uygulamaya işlenmesinin sonucu.
class ZabitKaydi {
  final ZabitSonucu cozum;
  final Durusma? durusma; // zaptın ait olduğu duruşma
  final DateTime baslangic; // sürelerin başladığı gün
  final List<(ZabitMaddesi, Is)> eklenenIsler;
  final Durusma? eklenenDurusma;
  final Durusma? mevcutSonraki; // sonraki duruşma zaten kayıtlıysa
  ZabitKaydi({
    required this.cozum,
    required this.durusma,
    required this.baslangic,
    required this.eklenenIsler,
    required this.eklenenDurusma,
    required this.mevcutSonraki,
  });
}

/// Zaptın ait olduğu duruşmayı bulur: metinde geçen bir tarihe denk gelen
/// duruşma, yoksa bugüne kadarki en son duruşma.
Durusma? zabitDurusmasi(Depo depo, String dosyaId, ZabitSonucu s) {
  final liste = depo.dosyaDurusmalari(dosyaId);
  final yarin = gunBasi(DateTime.now()).add(const Duration(days: 1));
  for (final t in s.gecenTarihler) {
    if (s.sonrakiDurusma != null && ayniGun(t, s.sonrakiDurusma!)) continue;
    final d = liste.where((d) => ayniGun(d.tarih, t)).firstOrNull;
    if (d != null) return d;
  }
  return liste.where((d) => d.tarih.isBefore(yarin)).lastOrNull;
}

/// Zaptı çözümleyip işleri ve sonraki duruşmayı takvime kaydeder.
ZabitKaydi zabitIsle(Depo depo, Dosya dosya, String metin, {Durusma? durusma}) {
  final s = zabitCozumle(metin, muvekkilSifati: dosya.muvekkilSifati);
  durusma ??= zabitDurusmasi(depo, dosya.id, s);

  // Sürelerin başlangıcı: duruşma günü; yoksa zaptın ilk tarihi; yoksa bugün.
  final ilkTarih = s.gecenTarihler
      .where(
        (t) =>
            !t.isAfter(DateTime.now()) &&
            (s.sonrakiDurusma == null || !ayniGun(t, s.sonrakiDurusma!)),
      )
      .firstOrNull;
  final baslangic = gunBasi(durusma?.tarih ?? ilkTarih ?? DateTime.now());

  final eklenen = <(ZabitMaddesi, Is)>[];
  for (final m in s.bizeIsler) {
    final DateTime sonGun;
    if (m.miktar != null) {
      sonGun = sureHesapla(baslangic, m.miktar!, m.birim).sonGun;
    } else if (s.sonrakiDurusma != null) {
      // Süresiz iş: sonraki duruşmadan bir gün önceye.
      sonGun = gunBasi(s.sonrakiDurusma!).subtract(const Duration(days: 1));
    } else {
      sonGun = baslangic.add(const Duration(days: 7));
    }
    var baslik = m.baslik;
    if (m.tebligden) baslik = '$baslik (ara karar tebliğinden itibaren)';
    final zatenVar = depo.isler.any(
      (i) =>
          i.dosyaId == dosya.id &&
          i.baslik == baslik &&
          ayniGun(i.sonGun, sonGun),
    );
    if (zatenVar) continue;
    final yeni = Is(
      id: yeniId(),
      baslik: baslik,
      dosyaId: dosya.id,
      tebligTarihi: baslangic,
      sureMiktar: m.miktar,
      sureBirim: m.birim,
      sonGun: sonGun,
      kesin: m.kesin,
    );
    depo.isler.add(yeni);
    eklenen.add((m, yeni));
  }

  Durusma? eklenenDurusma;
  Durusma? mevcutSonraki;
  final st = s.sonrakiDurusma;
  if (st != null) {
    mevcutSonraki = depo
        .dosyaDurusmalari(dosya.id)
        .where((d) => ayniGun(d.tarih, st))
        .firstOrNull;
    if (mevcutSonraki == null) {
      eklenenDurusma = Durusma(
        id: yeniId(),
        dosyaId: dosya.id,
        tarih: st,
        salon: durusma?.salon ?? '',
        eDurusma: durusma?.eDurusma ?? false,
        tur: durusma?.tur ?? 'Tahkikat',
      );
      depo.durusmalar.add(eklenenDurusma);
    }
  }

  if (durusma != null) {
    if (durusma.sonuc.trim().isEmpty) {
      durusma.sonuc = s.araKarar.length > 2000
          ? '${s.araKarar.substring(0, 2000)}…'
          : s.araKarar;
    }
    durusma.tamamlandi = true;
  }
  depo.degisti();

  return ZabitKaydi(
    cozum: s,
    durusma: durusma,
    baslangic: baslangic,
    eklenenIsler: eklenen,
    eklenenDurusma: eklenenDurusma,
    mevcutSonraki: mevcutSonraki,
  );
}
