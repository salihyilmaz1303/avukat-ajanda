import 'package:material_ui/material_ui.dart';

/// Uygulamanın renkleri. Yalnızca görünümü belirler.
class Renkler {
  static const lacivert = Color(0xFF283593);
  static const morMavi = Color(0xFF3F51B5);
  static const turkuaz = Color(0xFF00897B);
  static const turuncu = Color(0xFFF57C00);
  static const kirmizi = Color(0xFFD32F2F);
  static const yesil = Color(0xFF2E7D32);
  static const mor = Color(0xFF7B1FA2);
  static const pembe = Color(0xFFC2185B);
  static const gri = Color(0xFF546E7A);

  /// Menü öğelerinin kendi renkleri (Ana Sayfa, Takvim, Dosyalar,
  /// Yapılacaklar, Kişiler, Ayarlar).
  static const menu = [morMavi, turkuaz, turuncu, pembe, mor, gri, morMavi];

  static const railGradyan = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1A237E), Color(0xFF3949AB), Color(0xFF00897B)],
  );

  static LinearGradient gradyan(Color c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [c, Color.lerp(c, Colors.black, 0.25)!],
  );
}

ThemeData uygulamaTemasi() {
  final cs = ColorScheme.fromSeed(
    seedColor: Renkler.morMavi,
    secondary: Renkler.turkuaz,
    tertiary: Renkler.turuncu,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
  );
  return ThemeData(
    colorScheme: cs,
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFFF4F6FC),
    appBarTheme: AppBarTheme(
      backgroundColor: const Color(0xFFE8EAF8),
      foregroundColor: Renkler.lacivert,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: Renkler.lacivert,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1.5,
      shadowColor: Renkler.lacivert.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Renkler.turuncu,
      foregroundColor: Colors.white,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: Renkler.lacivert,
      unselectedLabelColor: Renkler.gri,
      indicatorColor: Renkler.turuncu,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    chipTheme: ChipThemeData(
      selectedColor: Renkler.morMavi.withValues(alpha: 0.18),
      side: BorderSide(color: Renkler.morMavi.withValues(alpha: 0.25)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 3,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: Colors.white.withValues(alpha: 0.22),
      selectedIconTheme: const IconThemeData(color: Colors.white),
      unselectedIconTheme: IconThemeData(
        color: Colors.white.withValues(alpha: 0.75),
      ),
      selectedLabelTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: Colors.white.withValues(alpha: 0.85),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: Renkler.lacivert.withValues(alpha: 0.08),
    ),
  );
}

/// Renkli, degrade arka planlı küçük özet kutusu.
class OzetKutusu extends StatelessWidget {
  final String baslik;
  final String deger;
  final IconData ikon;
  final Color renk;
  const OzetKutusu({
    super.key,
    required this.baslik,
    required this.deger,
    required this.ikon,
    required this.renk,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: Renkler.gradyan(renk),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: renk.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(ikon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    deger,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
