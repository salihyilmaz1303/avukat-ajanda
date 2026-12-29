import 'dart:io';

import 'package:avukat_takip/main.dart';
import 'package:avukat_takip/models.dart';
import 'package:avukat_takip/ofis/alan.dart';
import 'package:avukat_takip/ofis/calisan.dart';
import 'package:avukat_takip/ofis/merkez.dart';
import 'package:avukat_takip/ofis/ofis.dart';
import 'package:avukat_takip/ofis/veri.dart';
import 'package:avukat_takip/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Kutu implements BelgeKutusu {
  @override
  Future<Uint8List?> oku(String ad) async => null;
  @override
  Future<void> yaz(String ad, Uint8List v) async {}
}

/// GORUNTU ortam değişkeni bir klasörse ekran görüntüsü yazar.
final _goruntu = Platform.environment['GORUNTU'];

Future<void> _yazitipleri() async {
  if (_goruntu == null) return;
  final kok =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts';
  for (final (aile, ad) in [
    ('Roboto', 'Roboto-Regular.ttf'),
    ('Roboto', 'Roboto-Bold.ttf'),
    ('MaterialIcons', 'MaterialIcons-Regular.otf'),
  ]) {
    final b = File('$kok/$ad').readAsBytesSync();
    await (FontLoader(
      aile,
    )..addFont(Future.value(ByteData.sublistView(b)))).load();
  }
}

Future<void> cek(WidgetTester t, String ad) async {
  if (_goruntu == null) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(Uri.file('$_goruntu/$ad.png')),
  );
}

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'tr_TR';
    await initializeDateFormatting('tr_TR');
    await _yazitipleri();
  });

  late BellekDrive d;
  late Merkez m;
  late Uye elif, kaan;

  Future<void> kur() async {
    SharedPreferences.setMockInitialValues({});
    d = BellekDrive('p@x');
    m = Merkez(
      depo: Depo()..ornekVeriYukle(),
      alan: d.hesap('p@x'),
      anahtar: 'm',
      belgeler: _Kutu(),
    );
    await m.yukle();
    await m.kur('Yılmaz Hukuk');
    elif = await m.uyeEkle('Av. Elif Kara', 'elif@x');
    kaan = await m.uyeEkle('Stj. Kaan Ak', 'kaan@x');
    final id = m.depo.dosyalar.first.id;
    await m.islem((k) => k.ata(id, elif.id));
    await m.dongu();
  }

  Future<Calisan> calisan(Uye u) async {
    final c = Calisan(
      depo: Depo()..tamYetki = false,
      alan: d.hesap(u.eposta),
      anahtar: u.id,
      kutu: Davet.oku(Davet.kod('Yılmaz Hukuk', u))!,
      belgeler: _Kutu(),
    );
    await c.yukle();
    await c.dongu();
    return c;
  }

  Future<void> ac(WidgetTester t, Size boyut, Depo depo) async {
    t.view.physicalSize = boyut;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(AvukatAjanda(depo: depo));
    await t.pumpAndSettle();
  }

  tearDown(() => Ofis.ornek.testKur(t: KullanimTuru.bireysel, depo: Depo()));

  const telefon = Size(400, 850), masaustu = Size(1280, 800);

  testWidgets('ilk açılışta tür sorulur, bireysel seçilince açılır', (t) async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo();
    Ofis.ornek.testKur(t: KullanimTuru.bireysel, depo: depo, secim: true);
    await ac(t, telefon, depo);
    expect(find.textContaining('nasıl kullanacaksınız'), findsOneWidget);
    expect(find.textContaining('Geliştirici'), findsNothing);
    await cek(t, 'secim');
    expect(find.text('Kurumsal'), findsNothing);
    await t.tap(find.text('Yönetici'));
    await t.pumpAndSettle();
    expect(find.text('Ofisin adı'), findsOneWidget);
    expect(find.textContaining('davet mesajı'), findsNothing);
    await cek(t, 'yonetici_giris');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Davetle katıl'));
    await t.pumpAndSettle();
    expect(find.text('Ofisin adı'), findsNothing);
    expect(find.textContaining('davet mesajı'), findsOneWidget);
    await cek(t, 'davet_giris');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Bireysel'));
    await t.pumpAndSettle();
    expect(find.text('Bugün'), findsWidgets);
    expect(find.text('İşlerim'), findsNothing);
    final p = await SharedPreferences.getInstance();
    expect(p.getString('kullanim_turu'), 'bireysel');
  });

  test('kayıtları olan eski kullanıcıya sorulmaz', () async {
    SharedPreferences.setMockInitialValues({});
    final depo = Depo()..ornekVeriYukle();
    await Ofis.ornek.baslat(depo);
    expect(Ofis.ornek.secimGerekli, isFalse);
    expect(Ofis.ornek.kurumsal, isFalse);
  });

  for (final boyut in [telefon, masaustu]) {
    testWidgets('yönetici tebligatı kişiye atar $boyut', (t) async {
      await kur();
      final c = await calisan(elif);
      c.depo.isKaydet(
        Is(
          id: 'teb',
          baslik: 'Gerekçeli karar tebliği',
          dosyaId: c.depo.dosyalar.single.id,
          uetsTarihi: DateTime.now(),
          tebligTarihi: DateTime.now(),
          sureMiktar: 2,
          sureBirim: 'hafta',
          kesin: true,
          sonGun: DateTime.now().add(const Duration(days: 14)),
        ),
      );
      await c.dongu();
      await m.dongu();
      Ofis.ornek.testKur(t: KullanimTuru.yonetici, m: m, depo: m.depo);
      await ac(t, boyut, m.depo);
      expect(find.text('Yönetici Paneli'), findsOneWidget);
      expect(find.text('Gerekçeli karar tebliği'), findsOneWidget);
      expect(find.textContaining('Çeken: Av. Elif Kara'), findsOneWidget);
      final e = boyut == telefon ? 'tel' : 'pc';
      await cek(t, 'panel_$e');
      await t.tap(find.text('Kişiye ata'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Kime?'));
      await t.pumpAndSettle();
      await t.tap(find.text('Stj. Kaan Ak').last);
      await t.pumpAndSettle();
      await t.tap(find.text('İstinaf dilekçesi yaz'));
      await t.pumpAndSettle();
      await cek(t, 'ata_$e');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(m.ofis.karar('teb')!.atanan, kaan.id);
      final g = m.ofis.gorevler.single;
      expect((g.atanan, g.isId), (kaan.id, 'teb'));
      expect(
        find.textContaining('Karar bekleyen tebligat yok'),
        findsOneWidget,
      );
      for (final s in ['İşler', 'Dosyalar', 'Ekip', 'Hareketler']) {
        final tab = find.descendant(
          of: find.byType(TabBar),
          matching: find.textContaining(s),
        );
        await t.ensureVisible(tab);
        await t.tap(tab);
        await t.pumpAndSettle();
        await cek(t, '${s}_$e');
      }
      await t.pump(const Duration(seconds: 5)); // eşitleme zamanlayıcısı
      await t.pumpAndSettle();
      final k = await calisan(kaan);
      expect(k.depo.isler.map((i) => i.id), contains('teb'));
      expect(k.ofis.gorevler.single.baslik, 'İstinaf dilekçesi yaz');
    });

    testWidgets('çalışan ekranı ücret ve silme göstermez $boyut', (t) async {
      await kur();
      await m.islem(
        (k) => k.gorevKaydet(
          Gorev(
            id: 'g',
            baslik: 'Dava dilekçesi yaz',
            atanan: elif.id,
            dosyaId: m.depo.dosyalar.first.id,
          ),
        ),
      );
      await m.dongu();
      final c = await calisan(elif);
      Ofis.ornek.testKur(t: KullanimTuru.calisan, c: c, depo: c.depo);
      await ac(t, boyut, c.depo);
      final e = boyut == telefon ? 'tel' : 'pc';
      expect(find.text('Yönetici Paneli'), findsNothing);
      await cek(t, 'islerim_$e');
      await t.tap(find.text('Dava dilekçesi yaz'));
      await t.pumpAndSettle();
      expect(find.text('Onayla ve tamamla'), findsNothing);
      await t.enterText(find.byType(TextField).last, 'Taslak ekli');
      await t.tap(find.text('Kontrole gönder'));
      await t.pumpAndSettle();
      await cek(t, 'is_$e');
      await t.tap(find.text(c.depo.dosyalar.single.baslik));
      await t.pumpAndSettle();
      await cek(t, 'dosya_$e');
      expect(find.text('Masraflar'), findsOneWidget);
      await t.ensureVisible(find.text('Masraflar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Masraflar'));
      await t.pumpAndSettle();
      expect(find.text('Alınan ödeme ekle'), findsNothing);
      expect(find.textContaining('Ücret anlaşması'), findsNothing);
      await t.tap(find.byType(PopupMenuButton<String>).last);
      await t.pumpAndSettle();
      expect(find.text('Dosyayı sil'), findsNothing);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await m.dongu();
      expect(m.ofis.gorevler.single.durum, GorevDurumu.kontrolde);
      expect(m.ofis.gorevler.single.yanit, 'Taslak ekli');
    });
  }
}
