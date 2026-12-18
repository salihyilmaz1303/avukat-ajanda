import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../ortak.dart';
import '../oto_yedek.dart';
import '../tarih.dart';

class OtoYedeklerEkrani extends StatefulWidget {
  const OtoYedeklerEkrani({super.key});
  @override
  State<OtoYedeklerEkrani> createState() => _OtoYedeklerEkraniState();
}

class _OtoYedeklerEkraniState extends State<OtoYedeklerEkrani> {
  late Future<List<YedekDosyasi>> _liste = OtoYedek.liste();

  Future<void> _geriYukle(YedekDosyasi y) async {
    final depo = context.depo;
    if (!await onayla(
          context,
          '${gunSaatFmt(y.tarih)} tarihli yedek geri yüklensin mi? '
          'Şu anki veriler önce ayrıca yedeklenir.',
        ) ||
        !mounted) {
      return;
    }
    try {
      final metin = await File(y.dosya.path).readAsString();
      await OtoYedek.al(depo, 'geri-yukleme-oncesi');
      depo.jsondanYukle(metin);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(persist: false, content: Text('Yedek geri yüklendi.')),
        );
        setState(() => _liste = OtoYedek.liste());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(persist: false, content: Text('Geri yüklenemedi: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Otomatik yedekler')),
      body: FutureBuilder<List<YedekDosyasi>>(
        future: _liste,
        builder: (context, s) {
          if (!s.hasData) return const SizedBox.shrink();
          final l = s.data!;
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Uygulama her gün ilk açılışta, her güncellemeden sonra ve '
                  'Drive ile ilk eşitlemeden önce verilerinizi bu cihazda '
                  'otomatik yedekler. En yeni ${OtoYedek.saklanacak} yedek tutulur.',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
              if (l.isEmpty) const BosMesaj('Henüz otomatik yedek yok.'),
              for (final y in l)
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(gunSaatFmt(y.tarih)),
                  subtitle: Text(OtoYedek.nedenMetni(y.neden)),
                  trailing: TextButton(
                    onPressed: () => _geriYukle(y),
                    child: const Text('Geri yükle'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
