import 'package:material_ui/material_ui.dart';

import '../belge_deposu.dart';
import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import 'formlar.dart';
import 'uets_ekrani.dart';

/// UETS'den çekilen tebligatlar: belgeler (tebligat + üst yazı) ve süreleri.
class TebligatlarimEkrani extends StatelessWidget {
  const TebligatlarimEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final gruplar = <String, List<Belge>>{};
    for (final b in depo.tebligatBelgeleri) {
      gruplar.putIfAbsent(b.tebligatGrubu!, () => []).add(b);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tebligatlarım'),
        actions: [
          IconButton(
            tooltip: 'UETS\'den çek',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const UetsEkrani())),
          ),
        ],
      ),
      body: gruplar.isEmpty
          ? const BosMesaj(
              'Henüz UETS\'den çekilmiş tebligat yok.\n\nUETS\'ye uygulama '
              'içinden girip "Açılmamışları çek"e basın ya da tebligatı açın; '
              'tebligat ve üst yazısı buraya kendiliğinden eklenir.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [for (final e in gruplar.entries) _GrupKarti(e.value)],
            ),
    );
  }
}

class _GrupKarti extends StatelessWidget {
  final List<Belge> belgeler;
  const _GrupKarti(this.belgeler);

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final isId = belgeler.map((b) => b.isId).whereType<String>().firstOrNull;
    final i = isId == null
        ? null
        : depo.isler.where((x) => x.id == isId).firstOrNull;
    final dosyaId =
        i?.dosyaId ??
        belgeler.map((b) => b.dosyaId).where((d) => d.isNotEmpty).firstOrNull;
    final sureli = i?.sureMiktar != null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  i?.tamamlandi == true
                      ? Icons.check_circle
                      : Icons.mark_email_read_outlined,
                  color: i?.tamamlandi == true ? Colors.green : durusmaRengi,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    i?.baslik ?? 'Tebligat',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                dosyaId == null
                    ? 'Dosya: bağlanmadı'
                    : 'Dosya: ${depo.dosyaBasligi(dosyaId)}',
                if (i?.uetsTarihi != null)
                  'UETS\'ye ulaşma: ${gunFmt(i!.uetsTarihi!)} → tebliğ: '
                      '${gunFmt(i.tebligTarihi ?? uetsTeblig(i.uetsTarihi!))}',
                if (i != null && i.uetsTarihi == null)
                  'Tebliğ tarihi girilmedi, son gün hesaplanmadı.'
                else if (i != null)
                  sureli
                      ? 'Süre: ${i.sureMiktar} ${i.sureBirim}'
                            '${i.kesin ? ' (kesin)' : ''} → son gün '
                            '${gunFmt(i.sonGun)} (${kalanGunMetni(i.sonGun)})'
                      : 'Süre bulunamadı: "Süreyi düzenle" ile girin.',
              ].join('\n'),
              style: TextStyle(
                height: 1.4,
                color: sureli ? null : Theme.of(context).colorScheme.error,
              ),
            ),
            if (i?.tarihNotu != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        i!.tarihNotu!,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    if (i.uetsTarihi != null)
                      TextButton(
                        onPressed: () {
                          i.tarihNotu = null;
                          depo.isKaydet(i);
                        },
                        child: const Text('Tarih doğru'),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            for (final b in belgeler)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  b.tur == 'Tebligat üst yazısı'
                      ? Icons.description_outlined
                      : Icons.picture_as_pdf_outlined,
                ),
                title: Text(b.ad, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${b.tur} · ${gunSaatFmt(b.tarih)}'),
                onTap: () async {
                  final h = await BelgeDeposu.ac(b.dosyaAdi);
                  if (h != null && context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(persist: false, content: Text(h)));
                  }
                },
              ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                if (i != null)
                  TextButton.icon(
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Süreyi düzenle'),
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute(builder: (_) => IsFormu(is_: i))),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.link),
                  label: Text(
                    dosyaId == null ? 'Dosyaya bağla' : 'Dosyayı değiştir',
                  ),
                  onPressed: () => _dosyayaBagla(context, depo, i, dosyaId),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Sil'),
                  onPressed: () async {
                    if (!await onayla(
                      context,
                      'Bu tebligatın belgeleri silinsin mi?'
                      '${i == null ? '' : ' Süre kaydı da silinir.'}',
                    )) {
                      return;
                    }
                    for (final b in belgeler) {
                      depo.belgeSil(b.id);
                    }
                    if (i != null) depo.isSil(i.id);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _dosyayaBagla(
    BuildContext context,
    Depo depo,
    Is? i,
    String? mevcut,
  ) async {
    String? secili = mevcut;
    final tamam = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hangi dosyaya ait?'),
        content: SizedBox(
          width: 480,
          child: DosyaSecici(
            secili: secili,
            bosOlabilir: true,
            degisti: (v) => secili = v,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (tamam != true) return;
    for (final b in belgeler) {
      b.dosyaId = secili ?? '';
    }
    if (i != null) {
      i.dosyaId = secili;
      depo.isKaydet(i);
    }
    depo.degisti();
  }
}
