import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../esitleme/giris.dart';
import '../../esitleme/google_hata.dart';
import '../../ofis/calisan.dart';
import '../../ofis/ofis.dart';
import '../../tema.dart';
import '../formlar.dart';

/// İlk açılışta: bireysel, yönetici ya da davetle katılan. Çalışan rolü elle
/// seçilemez, yalnız yöneticinin davetiyle gelir.
class KullanimSecimi extends StatelessWidget {
  const KullanimSecimi({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.balance, size: 56, color: Renkler.morMavi),
                const SizedBox(height: 12),
                Text(
                  'Avukat Ajanda\'yı nasıl kullanacaksınız?',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 20),
                _Secenek(
                  ikon: Icons.person_outline,
                  baslik: 'Bireysel',
                  metin: 'Dosyalarımı tek başıma takip ediyorum.',
                  onTap: Ofis.ornek.bireyselSec,
                ),
                _Secenek(
                  ikon: Icons.admin_panel_settings_outlined,
                  baslik: 'Yönetici',
                  metin:
                      'Ofisimi kuracağım. İşleri ben dağıtırım, herkes yalnız '
                      'kendisine atananı görür.',
                  onTap: () => kurumsalGiris(context, yonetici: true),
                ),
                _Secenek(
                  ikon: Icons.mail_outline,
                  baslik: 'Davetle katıl',
                  metin: 'Ofisimin yöneticisi bana davet mesajı gönderdi.',
                  onTap: () => kurumsalGiris(context, yonetici: false),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sonra Ayarlar\'dan değiştirebilirsiniz.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                if (gelistirici)
                  TextButton(
                    onPressed: () => Ofis.ornek.denemeyeGec('yonetici'),
                    child: const Text('Geliştirici: deneme ofisini aç'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Secenek extends StatelessWidget {
  final IconData ikon;
  final String baslik, metin;
  final VoidCallback onTap;
  const _Secenek({
    required this.ikon,
    required this.baslik,
    required this.metin,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: Icon(ikon, size: 36, color: Renkler.morMavi),
      title: Text(baslik, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(metin),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

Future<void> kurumsalGiris(BuildContext context, {required bool yonetici}) =>
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => KurumsalGiris(yonetici: yonetici)),
    );

/// Yönetici ofis kurar, çalışan davetle katılır.
class KurumsalGiris extends StatefulWidget {
  final bool yonetici;
  const KurumsalGiris({super.key, required this.yonetici});
  @override
  State<KurumsalGiris> createState() => _KurumsalGirisState();
}

class _KurumsalGirisState extends State<KurumsalGiris> {
  final ofisAdi = TextEditingController();
  final davet = TextEditingController();
  bool get yonetici => widget.yonetici;
  bool calisiyor = false;
  String? hata;

  Future<void> _yap(Future<void> Function() f) async {
    setState(() {
      calisiyor = true;
      hata = null;
    });
    try {
      await f();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) {
        setState(() => hata = googleHataMetni('Google hesabına', e));
      }
    } finally {
      if (mounted) setState(() => calisiyor = false);
    }
  }

  Future<void> _devam() async {
    if (!GoogleIzin.ofis.destekleniyor) {
      setState(() => hata = 'Bu cihazda Google ile giriş kullanılamıyor.');
      return;
    }
    if (yonetici) {
      final ad = ofisAdi.text.trim();
      if (ad.isEmpty) {
        setState(() => hata = 'Ofisin adını yazın.');
        return;
      }
      await _yap(() => Ofis.ornek.ofisKur(ad));
      return;
    }
    final d = Davet.oku(davet.text);
    if (d == null) {
      setState(
        () => hata =
            'Davet kodu bulunamadı. Yöneticinin gönderdiği mesajın tamamını '
            'yapıştırın.',
      );
      return;
    }
    await _yap(() => Ofis.ornek.ofiseKatil(d));
  }

  @override
  Widget build(BuildContext context) {
    final d = yonetici ? null : Davet.oku(davet.text);
    return Scaffold(
      appBar: AppBar(
        title: Text(yonetici ? 'Yönetici: ofis kur' : 'Davetle katıl'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (yonetici) ...[
                TextField(controller: ofisAdi, decoration: kutu('Ofisin adı')),
                const SizedBox(height: 12),
                const Text(
                  'Ofisin yöneticisi siz olursunuz. Ofis verisi giriş '
                  'yaptığınız Google hesabının Drive\'ında durur; başka bir '
                  'sunucuya gitmez. Uygulama Drive\'ınızdaki diğer dosyaları '
                  'göremez.\n\n'
                  'Bu hesapla daha önce ofis kurduysanız o ofis açılır.\n\n'
                  'Çalışanların gönderdikleri, uygulamanız bir cihazınızda '
                  'açıkken işlenir. Ofis bilgisayarında açık bırakmanız '
                  'yeterlidir.',
                ),
              ] else ...[
                TextField(
                  controller: davet,
                  minLines: 4,
                  maxLines: 8,
                  decoration: kutu('Yöneticinin gönderdiği davet mesajı'),
                  onChanged: (_) => setState(() {}),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Yapıştır'),
                    onPressed: () async {
                      final v = await Clipboard.getData('text/plain');
                      if (v?.text != null && mounted) {
                        setState(() => davet.text = v!.text!);
                      }
                    },
                  ),
                ),
                if (d != null)
                  Text(
                    '${d.ofisAdi} ofisine ${d.ad} olarak katılıyorsunuz.\n'
                    '${d.eposta} hesabıyla giriş yapın ve açılan sayfada '
                    'görünen 3 dosyanın hepsini seçip onaylayın.',
                  ),
              ],
              const SizedBox(height: 20),
              if (hata != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SelectableText(
                    hata!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: calisiyor ? null : _devam,
                icon: calisiyor
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(
                  calisiyor
                      ? 'Google onayı bekleniyor…'
                      : 'Google ile devam et',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
