import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../animasyon.dart';
import '../kilavuz.dart';
import '../ortak.dart';
import '../tema.dart';
import 'ayarlar.dart';
import 'dosyalar.dart';
import 'formlar.dart';
import 'gorusmeler.dart';
import 'tebligatlarim.dart';
import 'tercih_ekranlari.dart';
import 'uets_ekrani.dart';
import 'uyap_ekrani.dart';
import 'yedekler_ekrani.dart';

/// Kılavuz maddelerindeki "beni oraya götür" hedefleri.
void hedefAc(BuildContext context, String hedef) {
  final Widget? sayfa = switch (hedef) {
    'dosyalar' => const DosyalarEkrani(),
    'tebligat' => const IsFormu(tebligat: true),
    'uets' => const UetsEkrani(),
    'uyap' => const UyapEkrani(),
    'otomatik' => const OtomatikTebligatlarEkrani(),
    'tebligatlarim' => const TebligatlarimEkrani(),
    'gorusmeler' => const GorusmelerEkrani(),
    'bildirim' => BildirimZamanlariEkrani(
      android: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    ),
    'yedekler' => const OtoYedeklerEkrani(),
    'ayarlar' => const AyarlarEkrani(),
    'kilavuz' => const KilavuzEkrani(),
    'yapayzeka' => const YapayZekaEkrani(),
    _ => null,
  };
  if (sayfa != null) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => sayfa));
  }
}

class KilavuzEkrani extends StatefulWidget {
  const KilavuzEkrani({super.key});
  @override
  State<KilavuzEkrani> createState() => _KilavuzEkraniState();
}

class _KilavuzEkraniState extends State<KilavuzEkrani> {
  String ara = '';

  @override
  Widget build(BuildContext context) {
    final l = ara.trim().isEmpty ? kilavuz : kilavuzAra(ara, adet: 6);
    return Scaffold(
      appBar: AppBar(title: const Text('Kullanım kılavuzu')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Ne yapmak istiyorsunuz? (ör. zabıt, UETS, masraf)',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => ara = v),
            ),
          ),
          if (l.isEmpty) const BosMesaj('Bu konuda bir madde bulunamadı.'),
          for (final m in l)
            ExpansionTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(m.baslik),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.metin, style: const TextStyle(height: 1.4)),
                if (m.hedef != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => hedefAc(context, m.hedef!),
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(m.hedefEtiketi ?? 'Git'),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Ekranın köşesindeki minik terazi; dokununca yardımcı açılır.
class MiniTeraziDugmesi extends StatelessWidget {
  const MiniTeraziDugmesi({super.key});
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Adalet Terazisi: uygulama hakkında sorun',
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => teraziYardimcisiAc(context),
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: TeraziAnimasyonu(
              boyut: 30,
              renk: Renkler.morMavi,
              hareketli: false,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> teraziYardimcisiAc(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      const FractionallySizedBox(heightFactor: 0.85, child: TeraziYardimcisi()),
);

class _Mesaj {
  final bool benden;
  final String metin;
  final List<KilavuzMaddesi> maddeler;
  _Mesaj(this.benden, this.metin, [this.maddeler = const []]);
}

class TeraziYardimcisi extends StatefulWidget {
  const TeraziYardimcisi({super.key});
  @override
  State<TeraziYardimcisi> createState() => _TeraziYardimcisiState();
}

class _TeraziYardimcisiState extends State<TeraziYardimcisi> {
  final _c = TextEditingController();
  final _kaydir = ScrollController();
  final _mesajlar = <_Mesaj>[
    _Mesaj(
      false,
      'Merhaba! Ben Adalet Terazisi. Uygulamayla ilgili ne merak '
      'ediyorsanız sorun; size yolu göstereyim.',
    ),
  ];

  static const _oneriler = [
    'Zaptı nasıl yüklerim?',
    'UETS tebligatları nasıl çekilir?',
    'Telefon ve bilgisayar eşitlemesi',
    'Masraf ve ücret takibi',
    'Bildirim zamanlarını değiştir',
    'Yedeğe nasıl dönerim?',
  ];

  void _sor(String soru) {
    if (soru.trim().isEmpty) return;
    final l = kilavuzAra(soru);
    setState(() {
      _mesajlar.add(_Mesaj(true, soru.trim()));
      if (l.isEmpty) {
        _mesajlar.add(
          _Mesaj(
            false,
            'Bunu tam anlayamadım. Sorunuzu başka kelimelerle yazabilir '
            'ya da kullanım kılavuzuna bakabilirsiniz.',
          ),
        );
      } else {
        _mesajlar.add(_Mesaj(false, '', l));
      }
    });
    _c.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_kaydir.hasClients) {
        _kaydir.animateTo(
          _kaydir.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          decoration: const BoxDecoration(gradient: Renkler.railGradyan),
          child: Row(
            children: [
              const TeraziAnimasyonu(boyut: 40, renk: Colors.white),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Adalet Terazisi',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Kullanım kılavuzu',
                color: Colors.white,
                icon: const Icon(Icons.menu_book_outlined),
                onPressed: () => hedefAc(context, 'kilavuz'),
              ),
              IconButton(
                tooltip: 'Kapat',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _kaydir,
            padding: const EdgeInsets.all(12),
            children: [
              for (final m in _mesajlar) _balon(m),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final o in _oneriler)
                    ActionChip(label: Text(o), onPressed: () => _sor(o)),
                ],
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              4,
              12,
              8 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _c,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _sor,
                    decoration: const InputDecoration(
                      hintText: 'Sorunuzu yazın…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Sor',
                  icon: const Icon(Icons.send),
                  onPressed: () => _sor(_c.text),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _balon(_Mesaj m) {
    final renk = m.benden ? Renkler.morMavi : const Color(0xFFEDEFF7);
    final yazi = m.benden ? Colors.white : Colors.black87;
    return Align(
      alignment: m.benden ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: renk,
          borderRadius: BorderRadius.circular(14),
        ),
        child: m.maddeler.isEmpty
            ? Text(m.metin, style: TextStyle(color: yazi, height: 1.35))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < m.maddeler.length; i++) ...[
                    if (i == 1)
                      const Padding(
                        padding: EdgeInsets.only(top: 10, bottom: 4),
                        child: Text(
                          'İlgili olabilir:',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    if (i == 0) ...[
                      Text(
                        m.maddeler[0].baslik,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        m.maddeler[0].metin,
                        style: const TextStyle(height: 1.35),
                      ),
                      if (m.maddeler[0].hedef != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () =>
                                hedefAc(context, m.maddeler[0].hedef!),
                            icon: const Icon(Icons.arrow_forward),
                            label: Text(
                              m.maddeler[0].hedefEtiketi ?? 'Beni oraya götür',
                            ),
                          ),
                        ),
                    ] else
                      InkWell(
                        onTap: () => _sor(m.maddeler[i].baslik),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '• ${m.maddeler[i].baslik}',
                            style: const TextStyle(color: Renkler.morMavi),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}

class YapayZekaEkrani extends StatelessWidget {
  const YapayZekaEkrani({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yapay zekâ asistanı')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.auto_awesome, size: 64, color: Renkler.mor),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Henüz kullanıma kapalı',
                style: TextStyle(
                  color: Color(0xFFE65100),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Bu bölümde ileride ücretsiz yapay zekâ modelleriyle çalışan bir '
            'asistan olacak: dilekçe taslağı, karar özeti, dosyanızla ilgili '
            'sorular gibi işlerde yardımcı olacak.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.4),
          ),
          const SizedBox(height: 20),
          const TextField(
            enabled: false,
            decoration: InputDecoration(
              hintText: 'Yakında burada yapay zekâya soru sorabileceksiniz',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => teraziYardimcisiAc(context),
            icon: const Icon(Icons.balance),
            label: const Text('Şimdilik Adalet Terazisi\'ne sorun'),
          ),
        ],
      ),
    );
  }
}
