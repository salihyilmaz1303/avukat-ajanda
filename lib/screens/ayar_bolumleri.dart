import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../kilit.dart';
import '../surum.dart';
import '../tebligat/takipci.dart';
import '../tercihler.dart';
import 'formlar.dart';
import 'tebligatlarim.dart';
import 'uets_ekrani.dart';
import 'uyap_ekrani.dart';
import 'yardim.dart';

Future<String?> _adresSor(
  BuildContext context,
  String baslik,
  String mevcut,
  String varsayilan,
) {
  final c = TextEditingController(text: mevcut);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(baslik),
      content: SizedBox(
        width: 480,
        child: TextField(controller: c, decoration: kutu('Adres / ifade')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, varsayilan),
          child: const Text('Varsayılan'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}

void _git(BuildContext context, Widget w) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

/// Ayarlar → UETS (e-tebligat)
class UetsAyarlari extends StatelessWidget {
  const UetsAyarlari({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tercihler.ornek;
    final tk = TebligatTakipci.ornek;
    return ListenableBuilder(
      listenable: Listenable.merge([t, tk]),
      builder: (context, _) => Column(
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('UETS\'den tebligat al'),
            subtitle: const Text(
              'Uygulama içinde giriş yapın, tebligatları ve üst yazılarını '
              'tek tıkla çekin',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _git(context, const UetsEkrani()),
          ),
          ListTile(
            leading: const Icon(Icons.folder_special_outlined),
            title: const Text('Tebligatlarım'),
            subtitle: const Text('Çekilen tebligatlar, belgeleri ve süreleri'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _git(context, const TebligatlarimEkrani()),
          ),
          if (tk.epostaDestekli)
            SwitchListTile(
              secondary: const Icon(Icons.mail_outline),
              title: const Text('E-postadaki UETS bildirimlerini takip et'),
              subtitle: Text(
                tk.epostaHata ??
                    (t.epostaTakip && tk.epostaBagli
                        ? 'Gmail bağlı · uygulama açıkken 10 dakikada bir bakılır'
                        : 'Gmail hesabınıza yalnızca okuma izni verilir'),
              ),
              value: t.epostaTakip && tk.epostaBagli,
              onChanged: (v) => v ? tk.epostaBaglan() : tk.epostaKes(),
            )
          else if (!playSurumu)
            const ListTile(
              enabled: false,
              leading: Icon(Icons.mail_outline),
              title: Text('E-posta takibi'),
              subtitle: Text('Bu cihazda kullanılamıyor.'),
            ),
          if (tk.smsDestekli)
            SwitchListTile(
              secondary: const Icon(Icons.sms_outlined),
              title: const Text('SMS\'teki UETS bildirimlerini takip et'),
              subtitle: Text(
                tk.smsHata ??
                    'Yalnızca "UETS / tebligat" geçen mesajlara bakılır',
              ),
              value: t.smsTakip,
              onChanged: (v) => v ? tk.smsAc() : tk.smsKapat(),
            ),
          if (!playSurumu && (t.epostaTakip || t.smsTakip))
            ListTile(
              leading: tk.calisiyor
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              title: const Text('Şimdi kontrol et'),
              subtitle: Text(
                tk.sonKontrol == null
                    ? 'Henüz kontrol edilmedi'
                    : 'Son kontrol: ${TimeOfDay.fromDateTime(tk.sonKontrol!).format(context)}'
                          ' · ${tk.sonBulunan} yeni',
              ),
              onTap: tk.calisiyor ? null : tk.kontrolEt,
            ),
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: const Text('Otomatik yakalanan tebligatlar'),
            subtitle: const Text('Hatalı kayıtları buradan silebilirsiniz'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _git(context, const OtomatikTebligatlarEkrani()),
          ),
          ExpansionTile(
            leading: const Icon(Icons.tune),
            title: const Text('Gelişmiş'),
            children: [
              ListTile(
                title: const Text('UETS giriş adresi'),
                subtitle: Text(t.uetsAdresi),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  final v = await _adresSor(
                    context,
                    'UETS giriş adresi',
                    t.uetsAdresi,
                    Tercihler.varsayilanUets,
                  );
                  if (v != null) t.uetsAdresiAyarla = v;
                },
              ),
              ListTile(
                title: const Text('E-posta arama ifadesi'),
                subtitle: Text(t.epostaSorgusu),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  final v = await _adresSor(
                    context,
                    'Gmail arama ifadesi',
                    t.epostaSorgusu,
                    Tercihler.varsayilanEpostaSorgusu,
                  );
                  if (v != null) t.epostaSorgusuAyarla = v;
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ayarlar → UYAP
class UyapAyarlari extends StatelessWidget {
  const UyapAyarlari({super.key});
  @override
  Widget build(BuildContext context) {
    final t = Tercihler.ornek;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(
        children: [
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('UYAP\'tan dosya ve duruşma çek'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _git(context, const UyapEkrani()),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('UYAP Avukat Portalı adresi'),
            subtitle: Text(t.uyapAdresi),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              final v = await _adresSor(
                context,
                'UYAP adresi',
                t.uyapAdresi,
                Tercihler.varsayilanUyap,
              );
              if (v != null) t.uyapAdresiAyarla = v;
            },
          ),
        ],
      ),
    );
  }
}

/// Ayarlar → Güvenlik
class GuvenlikAyarlari extends StatefulWidget {
  const GuvenlikAyarlari({super.key});
  @override
  State<GuvenlikAyarlari> createState() => _GuvenlikAyarlariState();
}

class _GuvenlikAyarlariState extends State<GuvenlikAyarlari> {
  bool? _destek;

  @override
  void initState() {
    super.initState();
    kilitDestekleniyor().then((v) {
      if (mounted) setState(() => _destek = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Tercihler.ornek;
    final windows = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: Text(
              windows ? 'Windows Hello ile kilit' : 'Parmak izi ile kilit',
            ),
            subtitle: Text(
              _destek == false
                  ? 'Bu cihazda parmak izi / Windows Hello kurulu değil'
                  : 'Açılışta ve arka plandan dönünce doğrulama ister',
            ),
            value: t.kilit,
            onChanged: _destek != true
                ? null
                : (v) async {
                    final ok = await kimlikDogrula(
                      v
                          ? 'Kilidi açmak için doğrulayın'
                          : 'Kilidi kapatmak için doğrulayın',
                    );
                    if (ok) t.kilitAyarla = v;
                  },
          ),
          if (t.kilit)
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Arka plandan dönünce tekrar sor'),
              trailing: DropdownButton<int>(
                value: const [0, 1, 5, 15].contains(t.kilitDakika)
                    ? t.kilitDakika
                    : 1,
                onChanged: (v) => v == null ? null : t.kilitDakikaAyarla = v,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Hemen')),
                  DropdownMenuItem(value: 1, child: Text('1 dakika sonra')),
                  DropdownMenuItem(value: 5, child: Text('5 dakika sonra')),
                  DropdownMenuItem(value: 15, child: Text('15 dakika sonra')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Ayarlar → Yardım
class YardimAyarlari extends StatelessWidget {
  const YardimAyarlari({super.key});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.menu_book_outlined),
          title: const Text('Kullanım kılavuzu'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _git(context, const KilavuzEkrani()),
        ),
        ListTile(
          leading: const Icon(Icons.balance),
          title: const Text('Adalet Terazisi\'ne sor'),
          subtitle: const Text('Uygulamayla ilgili sorularınıza cevap verir'),
          onTap: () => teraziYardimcisiAc(context),
        ),
        ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: const Text('Yapay zekâ asistanı'),
          subtitle: const Text('Henüz kullanıma kapalı'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _git(context, const YapayZekaEkrani()),
        ),
      ],
    );
  }
}
