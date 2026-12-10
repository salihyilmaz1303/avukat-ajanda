import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'ortak.dart';
import 'screens/ana_sayfa.dart';
import 'screens/ayarlar.dart';
import 'screens/dosyalar.dart';
import 'screens/kisiler.dart';
import 'screens/takvim.dart';
import 'screens/yapilacaklar.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'tr_TR';
  await initializeDateFormatting('tr_TR');
  final depo = Depo();
  await depo.yukle();
  runApp(AvukatAjanda(depo: depo));
}

class AvukatAjanda extends StatelessWidget {
  final Depo depo;
  const AvukatAjanda({super.key, required this.depo});

  @override
  Widget build(BuildContext context) {
    return DepoKapsam(
      depo: depo,
      child: MaterialApp(
        title: 'Avukat Ajanda',
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F3A5F)),
          useMaterial3: true,
        ),
        home: const Kabuk(),
      ),
    );
  }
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

/// Geniş ekranda (Windows) solda sabit menü, telefonda altta 4 sekme + Diğer.
class Kabuk extends StatefulWidget {
  const Kabuk({super.key});
  @override
  State<Kabuk> createState() => _KabukState();
}

class _KabukState extends State<Kabuk> {
  int secili = 0;

  @override
  Widget build(BuildContext context) {
    final genis = context.genis;
    if (genis) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: MediaQuery.sizeOf(context).width >= 1100,
              selectedIndex: secili,
              onDestinationSelected: (i) => setState(() => secili = i),
              labelType: MediaQuery.sizeOf(context).width >= 1100
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Icon(
                  Icons.balance,
                  size: 32,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              destinations: [
                for (final h in _hedefler)
                  NavigationRailDestination(
                    icon: Icon(h.ikon),
                    selectedIcon: Icon(h.seciliIkon),
                    label: Text(h.ad),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _hedefler[secili].ekran),
          ],
        ),
      );
    }
    // Telefonda Kişiler ayarlar sekmesinin içinden açılır.
    final mobil = [0, 1, 2, 3, 5];
    final idx = mobil.contains(secili) ? mobil.indexOf(secili) : 4;
    return Scaffold(
      body: _hedefler[mobil[idx]].ekran,
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => secili = mobil[i]),
        destinations: [
          for (final i in mobil)
            NavigationDestination(
              icon: Icon(_hedefler[i].ikon),
              selectedIcon: Icon(_hedefler[i].seciliIkon),
              label: i == 5 ? 'Diğer' : _hedefler[i].ad,
            ),
        ],
      ),
    );
  }
}
