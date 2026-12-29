import 'package:material_ui/material_ui.dart';

import '../../ofis/ofis.dart';
import '../../ofis/veri.dart';
import '../../ortak.dart';
import 'kullanim_secimi.dart';

/// Ayarlar → Kullanım türü
class KullanimAyarlari extends StatefulWidget {
  const KullanimAyarlari({super.key});
  @override
  State<KullanimAyarlari> createState() => _KullanimAyarlariState();
}

class _KullanimAyarlariState extends State<KullanimAyarlari> {
  KullanimTuru? onceki;
  int bireyselSayi = 0;

  @override
  void initState() {
    super.initState();
    _bak();
  }

  Future<void> _bak() async {
    final o = await Ofis.ornek.oncekiOfis();
    final n = Ofis.ornek.yonetici && !Ofis.ornek.denemede
        ? await Ofis.ornek.bireyselDosyaSayisi()
        : 0;
    if (mounted) {
      setState(() {
        onceki = o;
        bireyselSayi = n;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = Ofis.ornek;
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) => Column(
        children: [
          if (!o.kurumsal) ...[
            const ListTile(
              leading: Icon(Icons.person_outline),
              title: Text('Bireysel kullanım'),
            ),
            if (onceki != null)
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('Ofise dön'),
                onTap: () => o.ofiseDon(onceki!),
              ),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(
                onceki == null
                    ? 'Yönetici olarak ofis kur'
                    : 'Yönetici olarak başka ofis kur',
              ),
              subtitle: const Text(
                'Bireysel kayıtlarınız ayrı durur, silinmez.',
              ),
              onTap: () => kurumsalGiris(context, yonetici: true),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: const Text('Davetle katıl'),
              subtitle: const Text('Yöneticinizin gönderdiği davet mesajıyla'),
              onTap: () => kurumsalGiris(context, yonetici: false),
            ),
          ] else ...[
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(o.veri.ad.isEmpty ? 'Ofis' : o.veri.ad),
              subtitle: Text(o.yonetici ? 'Yönetici' : o.benimAdim),
            ),
            if (o.yonetici && bireyselSayi > 0)
              ListTile(
                leading: const Icon(Icons.drive_file_move_outlined),
                title: const Text('Bireysel kayıtlarımı ofise kopyala'),
                subtitle: Text(
                  '$bireyselSayi dosya, belgeleriyle birlikte. Siz atayana '
                  'kadar çalışanlar görmez.',
                ),
                onTap: () async {
                  final m = ScaffoldMessenger.of(context);
                  final n = await o.bireyseliAktar();
                  m.showSnackBar(
                    SnackBar(
                      persist: false,
                      content: Text('$n dosya ofise kopyalandı.'),
                    ),
                  );
                },
              ),
            if (!o.denemede) ...[
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Bireysel kayıtlarıma geç'),
                subtitle: const Text(
                  'Ofis kayıtları durur, geri dönebilirsiniz',
                ),
                onTap: o.bireyseleDon,
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Ofisten bu cihazda çık'),
                onTap: () async {
                  if (await onayla(
                    context,
                    'Ofis kayıtları bu cihazdan silinir. '
                    '${o.yonetici ? 'Drive\'ınızdaki ofis verisi durur; aynı hesapla yeniden girebilirsiniz.' : 'Henüz gönderilmemiş değişiklikleriniz kaybolur.'}',
                    evet: 'Çık',
                  )) {
                    await o.ofistenCik();
                  }
                },
              ),
            ],
          ],
          if (gelistirici) const _GelistiriciAyarlari(),
        ],
      ),
    );
  }
}

class _GelistiriciAyarlari extends StatelessWidget {
  const _GelistiriciAyarlari();
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.all(12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'Geliştirici: kimin gözüyle göreyim?',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 4),
          Text(
            'Deneme ofisi bu cihazda, uydurma verilerle çalışır; Google '
            'girişi istemez ve gerçek kayıtlarınıza dokunmaz.',
          ),
          SizedBox(height: 8),
          KimlikSecici(),
        ],
      ),
    ),
  );
}

/// Yalnız geliştirici derlemesinde kullanılır.
class KimlikSecici extends StatelessWidget {
  const KimlikSecici({super.key});
  @override
  Widget build(BuildContext context) {
    final o = Ofis.ornek;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        ChoiceChip(
          label: const Text('Bireysel'),
          selected: !o.kurumsal,
          onSelected: (_) => o.denemede ? o.denemedenCik() : o.bireyseleDon(),
        ),
        ChoiceChip(
          label: const Text('Deneme: yönetici'),
          selected: o.denemeKimligi == yoneticiKimligi,
          onSelected: (_) => o.denemeyeGec(yoneticiKimligi),
        ),
        for (final u in o.denemeUyeleri)
          ChoiceChip(
            label: Text('Deneme: ${u.ad.replaceAll(' (deneme)', '')}'),
            selected: o.denemeKimligi == u.id,
            onSelected: (_) => o.denemeyeGec(u.id),
          ),
      ],
    );
  }
}
