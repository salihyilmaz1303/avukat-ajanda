import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ortak.dart';
import '../tarih.dart';
import 'formlar.dart';
import 'uyap_ekrani.dart';

class DosyalarEkrani extends StatefulWidget {
  const DosyalarEkrani({super.key});
  @override
  State<DosyalarEkrani> createState() => _DosyalarEkraniState();
}

enum _Siralama { sonrakiDurusma, esasNo, mahkeme, acilis }

class _DosyalarEkraniState extends State<DosyalarEkrani> {
  String arama = '';
  String? durum;
  String? tur;
  bool arsiv = false;
  _Siralama siralama = _Siralama.sonrakiDurusma;

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final q = arama.toLowerCase();
    bool eslesir(Dosya d) {
      if (d.arsiv != arsiv) return false;
      if (durum != null && d.durum != durum) return false;
      if (tur != null && d.tur != tur) return false;
      if (q.isEmpty) return true;
      final metin = [
        d.esasNo,
        d.mahkeme,
        d.konu,
        d.icNo,
        depo.muvekkilAdlari(d),
        ...d.karsiTarafIds.map((i) => depo.kisi(i)?.ad ?? ''),
        ...d.etiketler,
      ].join(' ').toLowerCase();
      return metin.contains(q);
    }

    final liste = depo.dosyalar.where(eslesir).toList();
    final uzak = DateTime(2999);
    switch (siralama) {
      case _Siralama.sonrakiDurusma:
        liste.sort(
          (a, b) => (depo.sonrakiDurusma(a.id)?.tarih ?? uzak).compareTo(
            depo.sonrakiDurusma(b.id)?.tarih ?? uzak,
          ),
        );
      case _Siralama.esasNo:
        liste.sort((a, b) => a.esasNo.compareTo(b.esasNo));
      case _Siralama.mahkeme:
        liste.sort((a, b) => a.mahkeme.compareTo(b.mahkeme));
      case _Siralama.acilis:
        liste.sort(
          (a, b) => (b.acilisTarihi ?? DateTime(1900)).compareTo(
            a.acilisTarihi ?? DateTime(1900),
          ),
        );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(arsiv ? 'Arşiv' : 'Dosyalar'),
        actions: [
          IconButton(
            tooltip: 'UYAP\'tan dosya ve duruşma çek',
            icon: const Icon(Icons.account_balance_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const UyapEkrani())),
          ),
          PopupMenuButton<_Siralama>(
            tooltip: 'Sırala',
            icon: const Icon(Icons.sort),
            initialValue: siralama,
            onSelected: (v) => setState(() => siralama = v),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _Siralama.sonrakiDurusma,
                child: Text('Sonraki duruşmaya göre'),
              ),
              PopupMenuItem(
                value: _Siralama.esasNo,
                child: Text('Esas numarasına göre'),
              ),
              PopupMenuItem(
                value: _Siralama.mahkeme,
                child: Text('Mahkemeye göre'),
              ),
              PopupMenuItem(
                value: _Siralama.acilis,
                child: Text('En yeni açılan'),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: () => setState(() => arsiv = !arsiv),
            icon: Icon(arsiv ? Icons.folder_open : Icons.inventory_2_outlined),
            label: Text(arsiv ? 'Açık dosyalar' : 'Arşiv'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final d = await Navigator.of(
            context,
          ).push<Dosya>(MaterialPageRoute(builder: (_) => const DosyaFormu()));
          if (d != null && context.mounted) dosyayiAc(context, d.id);
        },
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('Yeni dosya'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Esas no, taraf adı, mahkeme, konu ara',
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
                for (final s in [
                  null,
                  ...dosyaDurumlari.where((s) => s != 'Kapandı / Arşiv'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s ?? 'Tüm durumlar'),
                      selected: durum == s,
                      onSelected: (_) => setState(() => durum = s),
                    ),
                  ),
                const SizedBox(width: 8),
                DropdownButton<String?>(
                  value: tur,
                  hint: const Text('Tür'),
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tüm türler'),
                    ),
                    for (final t in dosyaTurleri)
                      DropdownMenuItem<String?>(value: t, child: Text(t)),
                  ],
                  onChanged: (v) => setState(() => tur = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: liste.isEmpty
                ? Center(
                    child: BosMesaj(
                      depo.dosyalar.isEmpty
                          ? 'Henüz dosya yok. "Yeni dosya" ile başlayın.'
                          : 'Aramanıza uyan dosya yok.',
                    ),
                  )
                : context.genis
                ? _Tablo(liste)
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: liste.length,
                    itemBuilder: (_, i) => _Kart(liste[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Kart extends StatelessWidget {
  final Dosya d;
  const _Kart(this.d);
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final sonraki = depo.sonrakiDurusma(d.id);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => dosyayiAc(context, d.id),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: durumRengi(d.durum), width: 5),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.ustBaslik,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    DurumEtiketi(d.durum),
                  ],
                ),
                const SizedBox(height: 2),
                Text(d.altBaslik),
                const SizedBox(height: 4),
                Text(
                  [
                    depo.muvekkilAdlari(d),
                    d.konu,
                  ].where((e) => e.isNotEmpty).join(' · '),
                  style: const TextStyle(color: Colors.black54),
                ),
                if (sonraki != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.event, size: 16, color: durusmaRengi),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${gunSaatFmt(sonraki.tarih)} · ${kalanGunMetni(sonraki.tarih)}',
                          style: const TextStyle(color: durusmaRengi),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tablo extends StatelessWidget {
  final List<Dosya> liste;
  const _Tablo(this.liste);
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 88),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 28,
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text('Esas no')),
            DataColumn(label: Text('Mahkeme')),
            DataColumn(label: Text('Müvekkil')),
            DataColumn(label: Text('Konu')),
            DataColumn(label: Text('Durum')),
            DataColumn(label: Text('Sonraki duruşma')),
          ],
          rows: [
            for (final d in liste)
              DataRow(
                onSelectChanged: (_) => dosyayiAc(context, d.id),
                cells: [
                  DataCell(
                    Text(
                      d.ustBaslik,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  DataCell(_Hucre(d.altBaslik, 230)),
                  DataCell(_Hucre(depo.muvekkilAdlari(d), 150)),
                  DataCell(_Hucre(d.konu, 120)),
                  DataCell(DurumEtiketi(d.durum)),
                  DataCell(
                    Builder(
                      builder: (_) {
                        final s = depo.sonrakiDurusma(d.id);
                        return Text(s == null ? '—' : gunSaatFmt(s.tarih));
                      },
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Hucre extends StatelessWidget {
  final String metin;
  final double en;
  const _Hucre(this.metin, this.en);
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: en),
    child: Tooltip(
      message: metin,
      child: Text(metin, maxLines: 2, overflow: TextOverflow.ellipsis),
    ),
  );
}
