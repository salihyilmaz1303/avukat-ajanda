import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../animasyon.dart';
import '../ortak.dart';
import '../surum.dart';
import '../tema.dart';
import '../tercihler.dart';

String _saat(int s) => '${s.toString().padLeft(2, '0')}:00';

/// Sayı seçici satırı (– / +).
class _SayiSatiri extends StatelessWidget {
  final IconData ikon;
  final String baslik;
  final String Function(int) metin;
  final int deger, enAz, enCok;
  final ValueChanged<int> degisti;
  final bool etkin;
  const _SayiSatiri({
    required this.ikon,
    required this.baslik,
    required this.metin,
    required this.deger,
    required this.enAz,
    required this.enCok,
    required this.degisti,
    this.etkin = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: etkin,
      leading: Icon(ikon),
      title: Text(baslik),
      subtitle: Text(metin(deger)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: 'Azalt',
            icon: const Icon(Icons.remove),
            onPressed: etkin && deger > enAz ? () => degisti(deger - 1) : null,
          ),
          SizedBox(
            width: 34,
            child: Text(
              '$deger',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Artır',
            icon: const Icon(Icons.add),
            onPressed: etkin && deger < enCok ? () => degisti(deger + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _SaatSatiri extends StatelessWidget {
  final IconData ikon;
  final String baslik;
  final int saat;
  final ValueChanged<int> degisti;
  final bool etkin;
  const _SaatSatiri({
    required this.ikon,
    required this.baslik,
    required this.saat,
    required this.degisti,
    this.etkin = true,
  });
  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: etkin,
      leading: Icon(ikon),
      title: Text(baslik),
      trailing: DropdownButton<int>(
        value: saat,
        onChanged: etkin ? (v) => v == null ? null : degisti(v) : null,
        items: [
          for (var s = 6; s <= 22; s++)
            DropdownMenuItem(value: s, child: Text(_saat(s))),
        ],
      ),
    );
  }
}

/// Hangi bildirimin kaç gün önce ve hangi saatte geleceği.
class BildirimZamanlariEkrani extends StatelessWidget {
  final bool android;
  const BildirimZamanlariEkrani({super.key, required this.android});

  @override
  Widget build(BuildContext context) {
    final t = Tercihler.ornek;
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirim zamanları')),
      body: ListenableBuilder(
        listenable: t,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (!android)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  'Bilgisayarda bildirimler uygulama açıkken, günde bir kez '
                  'aşağıdaki saatten sonra gösterilir.',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            const BolumBasligi('Süreler', renk: isRengi),
            _SayiSatiri(
              ikon: Icons.timer_outlined,
              baslik: 'Son günden kaç gün önce başlasın',
              metin: (v) =>
                  v == 0 ? 'Yalnızca son gün' : 'Son güne $v gün kala başlar',
              deger: t.sureGunOnce,
              enAz: 0,
              enCok: 30,
              degisti: (v) => t.sureGunOnceAyarla = v,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.repeat),
              title: const Text('Her gün hatırlat'),
              subtitle: Text(
                t.sureHerGun
                    ? 'O günden son güne kadar her sabah'
                    : 'Yalnızca ilk gün, son 2 gün ve son gün',
              ),
              value: t.sureHerGun,
              onChanged: (v) => t.sureHerGunAyarla = v,
            ),
            _SaatSatiri(
              ikon: Icons.schedule,
              baslik: 'Bildirim saati',
              saat: t.bildirimSaati,
              degisti: (v) => t.bildirimSaatiAyarla = v,
            ),
            const BolumBasligi('Duruşmalar', renk: durusmaRengi),
            _SayiSatiri(
              ikon: Icons.gavel,
              baslik: 'Duruşmadan kaç gün önce',
              metin: (v) => v == 0
                  ? 'Önceden hatırlatma yok'
                  : v == 1
                  ? 'Bir gün önce akşam'
                  : '$v gün önce akşam',
              deger: t.durusmaGunOnce,
              enAz: 0,
              enCok: 7,
              degisti: (v) => t.durusmaGunOnceAyarla = v,
            ),
            _SaatSatiri(
              ikon: Icons.nightlight_outlined,
              baslik: 'Önceden hatırlatma saati',
              saat: t.durusmaAksamSaati,
              etkin: t.durusmaGunOnce > 0,
              degisti: (v) => t.durusmaAksamSaatiAyarla = v,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.wb_sunny_outlined),
              title: const Text('Duruşma sabahı 08:00\'de hatırlat'),
              value: t.durusmaSabah,
              onChanged: (v) => t.durusmaSabahAyarla = v,
            ),
            const BolumBasligi('Ücret taksitleri', renk: Renkler.yesil),
            SwitchListTile(
              secondary: const Icon(Icons.payments_outlined),
              title: const Text('Taksit vadelerini hatırlat'),
              value: t.odemeHatirlat,
              onChanged: (v) => t.odemeHatirlatAyarla = v,
            ),
            _SayiSatiri(
              ikon: Icons.event_note_outlined,
              baslik: 'Vadeden kaç gün önce',
              metin: (v) =>
                  v == 0 ? 'Yalnızca vade günü' : '$v gün önce ve vade günü',
              deger: t.odemeGunOnce,
              enAz: 0,
              enCok: 14,
              etkin: t.odemeHatirlat,
              degisti: (v) => t.odemeGunOnceAyarla = v,
            ),
          ],
        ),
      ),
    );
  }
}

/// Görünüm ve kullanım tercihleri.
class GorunumAyarlari extends StatelessWidget {
  const GorunumAyarlari({super.key});

  static final _olcekler = <double, String>{
    0.9: 'Küçük',
    1.0: 'Normal',
    1.15: 'Büyük',
    1.3: 'Çok büyük',
  };
  static const _sekmeler = ['Ana Sayfa', 'Takvim', 'Dosyalar', 'Yapılacaklar'];

  @override
  Widget build(BuildContext context) {
    final t = Tercihler.ornek;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.beach_access_outlined),
            title: const Text('Adli tatilde süreleri uzat'),
            subtitle: const Text(
              'Son gün 20 Temmuz–31 Ağustos arasına düşerse hukukta 7 Eylül\'e '
              '(HMK 104), cezada 3 Eylül\'e (CMK 331) uzatılır; resmî tatil ve '
              'bayramlar her zaman atlanır',
            ),
            value: t.adliTatil,
            onChanged: (v) => t.adliTatilAyarla = v,
          ),
          ListTile(
            leading: const Icon(Icons.format_size),
            title: const Text('Yazı boyutu'),
            trailing: DropdownButton<double>(
              value: _olcekler.containsKey(t.yaziOlcegi) ? t.yaziOlcegi : 1.0,
              onChanged: (v) => v == null ? null : t.yaziOlcegiAyarla = v,
              items: [
                for (final e in _olcekler.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: const Text('Açılış ekranı'),
            trailing: DropdownButton<int>(
              value: t.acilisSekmesi,
              onChanged: (v) => v == null ? null : t.acilisSekmesiAyarla = v,
              items: [
                for (var i = 0; i < _sekmeler.length; i++)
                  DropdownMenuItem(value: i, child: Text(_sekmeler[i])),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.date_range_outlined),
            title: const Text('Ana sayfada yaklaşan süreler'),
            trailing: DropdownButton<int>(
              value: const [3, 7, 14, 30].contains(t.yaklasanGun)
                  ? t.yaklasanGun
                  : 7,
              onChanged: (v) => v == null ? null : t.yaklasanGunAyarla = v,
              items: [
                for (final g in const [3, 7, 14, 30])
                  DropdownMenuItem(value: g, child: Text('$g gün')),
              ],
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.animation),
            title: const Text('Animasyonlar'),
            subtitle: const Text('Açılış ekranı ve sallanan terazi'),
            value: t.animasyonlar,
            onChanged: (v) => t.animasyonlarAyarla = v,
          ),
        ],
      ),
    );
  }
}

class HakkindaEkrani extends StatelessWidget {
  const HakkindaEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hakkında')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Center(
            child: TeraziAnimasyonu(boyut: 110, renk: Renkler.morMavi),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Avukat Ajanda',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: Renkler.lacivert,
              ),
            ),
          ),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, s) => Center(
              child: Text(
                s.hasData ? 'Sürüm ${s.data!.version}' : '',
                style: const TextStyle(color: Colors.black54),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFCE4EC), Color(0xFFF8BBD0)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              children: [
                Icon(Icons.favorite, color: Renkler.pembe, size: 40),
                SizedBox(height: 10),
                Text(
                  'Bu uygulama, çok sevdiğim karıma ithaf edilmiştir.\n'
                  'Seni çok seviyorum.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF880E4F),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Duruşmalar, süreler, dosyalar, belgeler ve masraflar tek yerde. '
            'Süre hesabı hafta sonu ve resmi tatilleri atlar, adli tatili '
            'uyarır; hesap yalnızca öneridir. Dini bayram tarihleri 2026-2027 '
            'için girilmiştir.',
            style: TextStyle(height: 1.4),
          ),
          const SizedBox(height: 12),
          const Text(
            'Verileriniz cihazınızda ve isterseniz kendi Google Drive '
            'hesabınızda saklanır; başka bir sunucuya gönderilmez.',
            style: TextStyle(height: 1.4, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          const Text(
            'Avukat Ajanda bağımsız bir uygulamadır; UYAP, UETS, PTT, Adalet '
            'Bakanlığı veya başka bir kamu kurumunun resmî uygulaması değildir '
            've bu kurumları temsil etmez. Bilgiler sizin giriş yaptığınız '
            'resmî sitelerden (avukatbeta.uyap.gov.tr, ptt.etebligat.gov.tr) '
            've herkese açık karar arama sitelerinden alınır.',
            style: TextStyle(height: 1.4, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(gizlilikAdresi),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.privacy_tip_outlined),
              label: const Text('Gizlilik politikası'),
            ),
          ),
        ],
      ),
    );
  }
}
