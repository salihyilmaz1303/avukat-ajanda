import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../ortak.dart';
import 'formlar.dart';
import 'gorusmeler.dart';
import 'para.dart';

Future<void> _ac(BuildContext context, Uri uri) async {
  try {
    await launchUrl(uri);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(persist: false, content: Text('Bu cihazda açılamadı.')),
      );
    }
  }
}

class KisiSatiri extends StatelessWidget {
  final Kisi k;
  const KisiSatiri(this.k, {super.key});
  @override
  Widget build(BuildContext context) {
    final tel = k.telefon.replaceAll(RegExp(r'[^0-9+]'), '');
    return ListTile(
      leading: CircleAvatar(
        child: Icon(k.tuzel ? Icons.business : Icons.person),
      ),
      title: Text(k.ad),
      subtitle: Text([k.rol, if (k.telefon.isNotEmpty) k.telefon].join(' · ')),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => KisiDetay(kisiId: k.id))),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tel.isNotEmpty)
            IconButton(
              tooltip: 'Ara',
              icon: const Icon(Icons.call_outlined),
              onPressed: () => _ac(context, Uri(scheme: 'tel', path: tel)),
            ),
          if (k.eposta.isNotEmpty)
            IconButton(
              tooltip: 'E-posta',
              icon: const Icon(Icons.mail_outline),
              onPressed: () =>
                  _ac(context, Uri(scheme: 'mailto', path: k.eposta)),
            ),
        ],
      ),
    );
  }
}

class KisilerEkrani extends StatefulWidget {
  const KisilerEkrani({super.key});
  @override
  State<KisilerEkrani> createState() => _KisilerEkraniState();
}

class _KisilerEkraniState extends State<KisilerEkrani> {
  String arama = '';
  String? rol;

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final q = arama.toLowerCase();
    final liste =
        depo.kisiler
            .where(
              (k) =>
                  (rol == null || k.rol == rol) &&
                  (q.isEmpty ||
                      k.ad.toLowerCase().contains(q) ||
                      k.telefon.contains(q) ||
                      k.eposta.toLowerCase().contains(q)),
            )
            .toList()
          ..sort((a, b) => a.ad.compareTo(b.ad));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kişiler'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const GorusmelerEkrani())),
            icon: const Icon(Icons.record_voice_over_outlined),
            label: const Text('Görüşmeler'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const KisiFormu())),
        icon: const Icon(Icons.person_add),
        label: const Text('Yeni kişi'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Ad, telefon veya e-posta ara',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => arama = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (final r in [null, ...kisiRolleri])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(r ?? 'Tümü'),
                      selected: rol == r,
                      onSelected: (_) => setState(() => rol = r),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: BosMesaj('Kişi bulunamadı.'))
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: liste.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) => KisiSatiri(liste[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class KisiDetay extends StatelessWidget {
  final String kisiId;
  const KisiDetay({super.key, required this.kisiId});
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final k = depo.kisi(kisiId);
    if (k == null) return Scaffold(appBar: AppBar());
    final dosyalar = depo.kisininDosyalari(k.id);
    Widget satir(IconData ikon, String metin, [VoidCallback? onTap]) =>
        metin.isEmpty
        ? const SizedBox.shrink()
        : ListTile(leading: Icon(ikon), title: Text(metin), onTap: onTap);
    final tel = k.telefon.replaceAll(RegExp(r'[^0-9+]'), '');
    return Scaffold(
      appBar: AppBar(
        title: Text(k.ad),
        actions: [
          IconButton(
            tooltip: 'Düzenle',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => KisiFormu(kisi: k))),
          ),
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await onayla(
                    context,
                    '${k.ad} silinsin mi? Dosyalardaki bağlantısı da kaldırılır.',
                  ) &&
                  context.mounted) {
                Navigator.pop(context);
                depo.kisiSil(k.id);
              }
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(k.tuzel ? Icons.business : Icons.person),
            title: Text(k.rol),
            subtitle: Text(k.tuzel ? 'Tüzel kişi' : 'Gerçek kişi'),
          ),
          satir(
            Icons.call_outlined,
            k.telefon,
            () => _ac(context, Uri(scheme: 'tel', path: tel)),
          ),
          satir(
            Icons.mail_outline,
            k.eposta,
            () => _ac(context, Uri(scheme: 'mailto', path: k.eposta)),
          ),
          satir(Icons.home_outlined, k.adres),
          satir(Icons.badge_outlined, k.kimlikNo),
          satir(
            Icons.balance,
            k.baroSicil.isEmpty ? '' : 'Baro sicil: ${k.baroSicil}',
          ),
          satir(Icons.notes, k.not),
          if (depo.tamYetki && depo.muvekkilHesaplari(k.id).isNotEmpty) ...[
            const BolumBasligi('Hesap (tüm dosyaları)'),
            HesapOzeti.toplam(depo.muvekkilHesaplari(k.id)),
          ],
          BolumBasligi('Görüşmeler (${depo.kisiGorusmeleri(k.id).length})'),
          for (final g in depo.kisiGorusmeleri(k.id)) GorusmeSatiri(g),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => yeniGorusme(context, kisiId: k.id),
              icon: const Icon(Icons.add),
              label: const Text('Görüşme kaydı ekle'),
            ),
          ),
          BolumBasligi('Dosyaları (${dosyalar.length})'),
          if (dosyalar.isEmpty) const BosMesaj('Bağlı dosya yok.'),
          for (final d in dosyalar)
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(d.baslik),
              subtitle: Text(d.konu),
              trailing: DurumEtiketi(d.durum),
              onTap: () => dosyayiAc(context, d.id),
            ),
        ],
      ),
    );
  }
}
