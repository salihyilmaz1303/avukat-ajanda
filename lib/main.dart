import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'animasyon.dart';
import 'bildirim.dart';
import 'esitleme/esitleyici.dart';
import 'guncelleme.dart';
import 'kilit.dart';
import 'ofis/ofis.dart';
import 'ortak.dart';
import 'oto_yedek.dart';
import 'screens/ana_sayfa.dart';
import 'screens/ayarlar.dart';
import 'screens/dosya_detay.dart';
import 'screens/dosyalar.dart';
import 'screens/formlar.dart';
import 'screens/kisiler.dart';
import 'screens/ofis/kullanim_secimi.dart';
import 'screens/ofis/ofis_ekrani.dart';
import 'screens/takvim.dart';
import 'screens/yapilacaklar.dart';
import 'screens/yardim.dart';
import 'store.dart';
import 'tebligat/takipci.dart';
import 'tebligat/uets_belge.dart';
import 'tema.dart';
import 'tercihler.dart';
import 'widget_ozet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'tr_TR';
  await initializeDateFormatting('tr_TR');
  await Tercihler.ornek.yukle();
  final depo = Depo();
  await depo.yukle();
  try {
    await Ofis.ornek.baslat(depo);
  } catch (e) {
    debugPrint('Ofis: $e');
  }
  runApp(
    AvukatAjanda(depo: depo, acilisAnimasyonu: Tercihler.ornek.animasyonlar),
  );
  final b = Bildirimler.ornek;
  b.dokunuldu = (p) => bildirimAc(depo, p);
  Ofis.ornek.bildirimGoster = b.ofisBildirimi;
  await b.baslat(depo);
  final ilk = b.baslangicPayload;
  if (ilk != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => bildirimAc(depo, ilk));
  }
  if (!Ofis.ornek.kurumsal) {
    await OtoYedek.acilista(depo);
    // Yedekten sonra: önceki sürümün yanlış aldığı tebliğ tarihlerini düzelt
    try {
      await eskiTebligatlariOnar(depo);
    } catch (_) {}
  }
  WidgetOzeti.baslat(depo);
  try {
    await Esitleyici.ornek.baslat(depo);
  } catch (_) {}
  try {
    final tk = TebligatTakipci.ornek;
    tk.yeniKayitlar = (l) => b.tebligatGeldi(depo, l);
    await tk.baslat(depo);
  } catch (_) {}
}

final gezgin = GlobalKey<NavigatorState>();

/// Bildirime dokununca ilgili ekranı açar.
void bildirimAc(Depo depo, String payload) {
  final nav = gezgin.currentState;
  if (nav == null) return;
  final ayr = payload.indexOf(':');
  final tur = ayr < 0 ? payload : payload.substring(0, ayr);
  final id = ayr < 0 ? '' : payload.substring(ayr + 1);
  if (tur == 'is') {
    final i = depo.isler.where((x) => x.id == id).firstOrNull;
    if (i == null) return;
    nav.push(MaterialPageRoute(builder: (_) => IsFormu(is_: i)));
  } else if (tur == 'dosya' && depo.dosya(id) != null) {
    nav.push(MaterialPageRoute(builder: (_) => DosyaDetay(dosyaId: id)));
  } else if (tur == 'ofis' && Ofis.ornek.kurumsal) {
    nav.push(MaterialPageRoute(builder: (_) => const OfisEkrani()));
  } else if (tur == 'yapilacaklar') {
    nav.push(MaterialPageRoute(builder: (_) => const YapilacaklarEkrani()));
  }
}

class AvukatAjanda extends StatelessWidget {
  final Depo depo;
  final bool acilisAnimasyonu;
  const AvukatAjanda({
    super.key,
    required this.depo,
    this.acilisAnimasyonu = false,
  });

  @override
  Widget build(BuildContext context) {
    return DepoKapsam(
      depo: depo,
      child: OfisKapsam(
        child: MaterialApp(
          title: 'Avukat Ajanda',
          navigatorKey: gezgin,
          debugShowCheckedModeBanner: false,
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: uygulamaTemasi(),
          builder: (context, child) => ListenableBuilder(
            listenable: Tercihler.ornek,
            builder: (context, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(Tercihler.ornek.yaziOlcegi),
              ),
              child: KilitSarmal(child: child!),
            ),
          ),
          home: AcilisSarmal(goster: acilisAnimasyonu, child: const _Giris()),
        ),
      ),
    );
  }
}

/// Seçim yapılmadıysa ilk soru, yapıldıysa uygulama. Kullanım türü değişince
/// sekmeler baştan kurulur.
class _Giris extends StatelessWidget {
  const _Giris();
  @override
  Widget build(BuildContext context) => context.ofis.secimGerekli
      ? const KullanimSecimi()
      : Kabuk(key: ValueKey(context.ofis.surum));
}

class _Hedef {
  final String ad;
  final IconData ikon;
  final IconData seciliIkon;
  final Widget ekran;
  const _Hedef(this.ad, this.ikon, this.seciliIkon, this.ekran);
}

const _hedefler = [
  _Hedef('Ana Sayfa', Icons.today_outlined, Icons.today, AnaSayfa()),
  _Hedef(
    'Takvim',
    Icons.calendar_month_outlined,
    Icons.calendar_month,
    TakvimEkrani(),
  ),
  _Hedef('Dosyalar', Icons.folder_outlined, Icons.folder, DosyalarEkrani()),
  _Hedef(
    'Yapılacaklar',
    Icons.checklist_outlined,
    Icons.checklist,
    YapilacaklarEkrani(),
  ),
  _Hedef('Kişiler', Icons.contacts_outlined, Icons.contacts, KisilerEkrani()),
  _Hedef('Ayarlar', Icons.settings_outlined, Icons.settings, AyarlarEkrani()),
];

/// Yalnız kurumsal modda görünen sekme (sıra: [_ofisSirasi]).
const _ofisSirasi = 6;
_Hedef _hedef(int i) => i < _ofisSirasi
    ? _hedefler[i]
    : _Hedef(
        Ofis.ornek.yonetici ? 'Yönetici' : 'İşlerim',
        Icons.groups_outlined,
        Icons.groups,
        const OfisEkrani(),
      );

/// Geniş ekranda (Windows) solda sabit menü, telefonda altta 4 sekme + Diğer.
class Kabuk extends StatefulWidget {
  const Kabuk({super.key});
  @override
  State<Kabuk> createState() => _KabukState();
}

class _KabukState extends State<Kabuk> {
  int secili = Ofis.ornek.kurumsal
      ? _ofisSirasi
      : Tercihler.ornek.acilisSekmesi;

  @override
  void initState() {
    super.initState();
    if (Guncelleme.destekleniyor) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) Guncelleme.acilistaDenetle(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final genis = context.genis;
    final kurumsal = Ofis.ornek.kurumsal;
    if (genis) {
      final sira = [if (kurumsal) _ofisSirasi, 0, 1, 2, 3, 4, 5];
      return Scaffold(
        body: Row(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(gradient: Renkler.railGradyan),
              child: NavigationRail(
                extended: MediaQuery.sizeOf(context).width >= 1100,
                selectedIndex: sira.indexOf(secili),
                onDestinationSelected: (i) => setState(() => secili = sira[i]),
                labelType: MediaQuery.sizeOf(context).width >= 1100
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.balance,
                          size: 30,
                          color: Colors.white,
                        ),
                      ),
                      if (MediaQuery.sizeOf(context).width >= 1100) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Avukat Ajanda',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                trailing: const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: MiniTeraziDugmesi(),
                ),
                destinations: [
                  for (final h in sira.map(_hedef))
                    NavigationRailDestination(
                      icon: Icon(h.ikon),
                      selectedIcon: Icon(h.seciliIkon),
                      label: Text(h.ad),
                    ),
                ],
              ),
            ),
            Expanded(child: _hedef(secili).ekran),
          ],
        ),
      );
    }
    // Telefonda Kişiler ayarlar sekmesinin içinden açılır.
    // Ofiste Yapılacaklar da Diğer'den açılır.
    final mobil = kurumsal ? [_ofisSirasi, 0, 1, 2, 5] : [0, 1, 2, 3, 5];
    final idx = mobil.contains(secili) ? mobil.indexOf(secili) : 4;
    return Scaffold(
      body: Stack(
        children: [
          _hedef(mobil[idx]).ekran,
          const Positioned(left: 12, bottom: 12, child: MiniTeraziDugmesi()),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        indicatorColor: Renkler.menu[mobil[idx]].withValues(alpha: 0.18),
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => secili = mobil[i]),
        destinations: [
          for (final i in mobil)
            NavigationDestination(
              icon: Icon(_hedef(i).ikon, color: Renkler.menu[i]),
              selectedIcon: Icon(_hedef(i).seciliIkon, color: Renkler.menu[i]),
              label: i == 5 ? 'Diğer' : _hedef(i).ad,
            ),
        ],
      ),
    );
  }
}
