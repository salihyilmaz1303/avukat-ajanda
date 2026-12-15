import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../bildirim.dart';
import '../esitleme/esitleyici.dart';
import '../guncelleme.dart';
import '../ortak.dart';
import '../tarih.dart';
import '../tema.dart';
import '../tercihler.dart';
import 'formlar.dart';
import 'kisiler.dart';
import 'tercih_ekranlari.dart';
import 'uets_ekrani.dart';

class AyarlarEkrani extends StatelessWidget {
  const AyarlarEkrani({super.key});

  void _mesaj(BuildContext context, String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _yedekAl(BuildContext context) async {
    final depo = context.depo;
    final ad =
        'avukat-ajanda-yedek-${DateTime.now().toIso8601String().substring(0, 10)}.json';
    try {
      final sonuc = await FilePicker.saveFile(
        dialogTitle: 'Yedeği kaydet',
        fileName: ad,
        bytes: utf8.encode(depo.jsonMetni()),
        mimeType: 'application/json',
      );
      if (sonuc != null && context.mounted) {
        _mesaj(context, 'Yedek kaydedildi.');
      }
    } catch (e) {
      if (context.mounted) _mesaj(context, 'Yedek kaydedilemedi: $e');
    }
  }

  Future<void> _geriYukle(BuildContext context) async {
    final depo = context.depo;
    try {
      final f = await FilePicker.pickFile(dialogTitle: 'Yedek dosyasını seçin');
      if (f == null || !context.mounted) return;
      if (!await onayla(
        context,
        'Yedekteki veriler mevcut verilerin yerine geçecek. Devam edilsin mi?',
        evet: 'Geri yükle',
      )) {
        return;
      }
      final metin = utf8.decode(await f.readAsBytes());
      depo.jsondanYukle(metin);
      if (context.mounted) _mesaj(context, 'Yedek geri yüklendi.');
    } catch (e) {
      if (context.mounted) {
        _mesaj(context, 'Bu dosya okunamadı. Doğru yedek dosyası mı?');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        children: [
          if (!context.genis)
            ListTile(
              leading: const Icon(Icons.contacts_outlined),
              title: const Text('Kişiler'),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const KisilerEkrani())),
            ),
          const BolumBasligi('Güncelleme'),
          const _GuncellemeAyari(),
          const BolumBasligi('Bildirimler'),
          const _BildirimAyari(),
          const BolumBasligi('Görünüm'),
          const GorunumAyarlari(),
          const BolumBasligi('UETS (e-tebligat)'),
          ListenableBuilder(
            listenable: Tercihler.ornek,
            builder: (context, _) => ListTile(
              leading: const Icon(Icons.link),
              title: const Text('UETS giriş adresi'),
              subtitle: Text(Tercihler.ornek.uetsAdresi),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final c = TextEditingController(
                  text: Tercihler.ornek.uetsAdresi,
                );
                final v = await showDialog<String>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('UETS giriş adresi'),
                    content: TextField(
                      controller: c,
                      decoration: kutu('Adres'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(d, Tercihler.varsayilanUets),
                        child: const Text('Varsayılan'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, c.text),
                        child: const Text('Kaydet'),
                      ),
                    ],
                  ),
                );
                if (v != null) Tercihler.ornek.uetsAdresiAyarla = v;
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('UETS\'den tebligat al'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const UetsEkrani())),
          ),
          const BolumBasligi('Eşitleme'),
          const _EsitlemeAyari(),
          const BolumBasligi('Yedek'),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Yedeği dosyaya kaydet'),
            subtitle: const Text(
              'Dosya, duruşma, süre, masraf ve kişiler tek dosyada (yüklenen PDF belgeler hariç)',
            ),
            onTap: () => _yedekAl(context),
          ),
          ListTile(
            leading: const Icon(Icons.upload_outlined),
            title: const Text('Yedekten geri yükle'),
            subtitle: const Text(
              'Başka cihazdaki yedeği buraya aktarmak için de kullanılabilir',
            ),
            onTap: () => _geriYukle(context),
          ),
          const BolumBasligi('Veri'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(
              '${depo.dosyalar.length} dosya, ${depo.durusmalar.length} duruşma, '
              '${depo.isler.length} iş, ${depo.kisiler.length} kişi',
            ),
            subtitle: depo.sonKayit == null
                ? null
                : Text('Son kayıt: ${gunSaatFmt(depo.sonKayit!)}'),
          ),
          ListTile(
            leading: const Icon(Icons.science_outlined),
            title: const Text('Örnek verileri ekle'),
            onTap: () {
              depo.ornekVeriYukle();
              _mesaj(context, 'Örnek veriler eklendi.');
            },
          ),
          ListTile(
            leading: const Icon(
              Icons.delete_forever_outlined,
              color: sureRengi,
            ),
            title: const Text(
              'Tüm verileri sil',
              style: TextStyle(color: sureRengi),
            ),
            onTap: () async {
              if (await onayla(
                    context,
                    'Bu cihazdaki tüm dosya, duruşma, iş ve kişiler silinecek. Emin misiniz?',
                  ) &&
                  context.mounted) {
                depo.hepsiniSil();
                _mesaj(context, 'Tüm veriler silindi.');
              }
            },
          ),
          const BolumBasligi('Hakkında'),
          ListTile(
            leading: const Icon(Icons.favorite_outline, color: Renkler.pembe),
            title: const Text('Avukat Ajanda hakkında'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const HakkindaEkrani())),
          ),
        ],
      ),
    );
  }
}

class _BildirimAyari extends StatefulWidget {
  const _BildirimAyari();
  @override
  State<_BildirimAyari> createState() => _BildirimAyariState();
}

class _BildirimAyariState extends State<_BildirimAyari> {
  bool? acik;

  @override
  void initState() {
    super.initState();
    Bildirimler.ornek.acikMi().then((v) {
      if (mounted) setState(() => acik = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = Bildirimler.ornek;
    if (!b.destekleniyor) {
      return const ListTile(
        enabled: false,
        leading: Icon(Icons.notifications_off_outlined),
        title: Text(
          'Bildirimler yalnızca Windows ve Android uygulamasında çalışır',
        ),
      );
    }
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: const Text('Süre ve duruşma hatırlatmaları'),
          subtitle: const Text('Süreler, duruşmalar ve ücret taksitleri'),
          value: acik ?? true,
          onChanged: (v) async {
            setState(() => acik = v);
            await b.acikAyarla(v);
          },
        ),
        ListTile(
          enabled: acik ?? true,
          leading: const Icon(Icons.tune),
          title: const Text('Bildirim zamanları'),
          subtitle: const Text('Hangi bildirim kaç gün önce, hangi saatte'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => BildirimZamanlariEkrani(android: b.android),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.notification_add_outlined),
          title: const Text('Deneme bildirimi gönder'),
          onTap: () async {
            final ok = await b.deneme(context.depo);
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Bildirim gönderilemedi. Bildirim izni verilmiş mi?',
                  ),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}

class _GuncellemeAyari extends StatefulWidget {
  const _GuncellemeAyari();
  @override
  State<_GuncellemeAyari> createState() => _GuncellemeAyariState();
}

class _GuncellemeAyariState extends State<_GuncellemeAyari> {
  String surum = '';
  bool bakiliyor = false;

  @override
  void initState() {
    super.initState();
    Guncelleme.mevcutSurum()
        .then((v) {
          if (mounted) setState(() => surum = v);
        })
        .catchError((_) {});
  }

  Future<void> _denetle() async {
    setState(() => bakiliyor = true);
    try {
      final s = await Guncelleme.denetle(elle: true);
      if (!mounted) return;
      if (s == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('En güncel sürümü kullanıyorsunuz.')),
        );
      } else {
        await Guncelleme.sor(context, s);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Güncelleme sunucusuna ulaşılamadı. İnternet bağlantınızı kontrol edin.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => bakiliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.system_update_outlined),
      title: const Text('Güncellemeleri denetle'),
      subtitle: Text(
        surum.isEmpty
            ? 'Uygulama her açılışta yeni sürüm olup olmadığına bakar'
            : 'Kurulu sürüm: $surum · her açılışta denetlenir',
      ),
      trailing: bakiliyor
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      enabled: Guncelleme.destekleniyor && !bakiliyor,
      onTap: _denetle,
    );
  }
}

class _EsitlemeAyari extends StatelessWidget {
  const _EsitlemeAyari();

  @override
  Widget build(BuildContext context) {
    final e = Esitleyici.ornek;
    return ListenableBuilder(
      listenable: e,
      builder: (context, _) {
        if (!e.destekleniyor) {
          return const ListTile(
            enabled: false,
            leading: Icon(Icons.cloud_off_outlined),
            title: Text('Google Drive ile eşitle'),
            subtitle: Text('Bu cihazda kullanılamıyor.'),
          );
        }
        final durum = e.calisiyor
            ? 'Eşitleniyor…'
            : e.hata ??
                  (e.sonEsitleme == null
                      ? 'Henüz eşitlenmedi'
                      : 'Son eşitleme: ${gunSaatFmt(e.sonEsitleme!)}');
        if (!e.bagli) {
          return ListTile(
            leading: const Icon(Icons.cloud_sync_outlined),
            title: Text(
              e.baglanmaGerekli
                  ? 'Google Drive bağlantısını yenile'
                  : 'Google Drive ile eşitle',
            ),
            subtitle: Text(
              e.hata ??
                  'Telefon ve bilgisayardaki veriler (PDF belgeler dahil) '
                      'Drive\'ınızdaki uygulamaya özel gizli klasör üzerinden '
                      'eşitlenir. Her iki cihazda da bağlayın.',
            ),
            trailing: FilledButton(
              onPressed: e.baglan,
              child: const Text('Bağlan'),
            ),
          );
        }
        return Column(
          children: [
            ListTile(
              leading: Icon(
                e.hata == null ? Icons.cloud_done_outlined : Icons.sync_problem,
                color: e.hata == null
                    ? const Color(0xFF2E7D32)
                    : const Color(0xFFC62828),
              ),
              title: const Text('Google Drive ile eşitleniyor'),
              subtitle: Text(
                '$durum\nDeğişiklikler birkaç saniye içinde gönderilir; '
                'diğer cihazdakiler açılışta ve birkaç dakikada bir alınır.',
              ),
              isThreeLine: true,
              trailing: e.calisiyor
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Şimdi eşitle',
                      icon: const Icon(Icons.sync),
                      onPressed: e.esitle,
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: TextButton(
                  onPressed: () async {
                    if (await onayla(
                      context,
                      'Bu cihazın Drive bağlantısı kesilsin mi? '
                      'Bu cihazdaki ve Drive\'daki veriler silinmez.',
                    )) {
                      await e.kes();
                    }
                  },
                  child: const Text('Bağlantıyı kes'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
