import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../ortak.dart';
import '../store.dart';
import '../tarih.dart';
import 'zabit_sonuc.dart';

/// Ortak form iskeleti: üstte Kaydet, içerik kaydırılabilir ve ortalanmış.
class FormSayfasi extends StatelessWidget {
  final String baslik;
  final VoidCallback kaydet;
  final List<Widget> alanlar;
  final GlobalKey<FormState> formKey;
  final List<Widget>? eylemler;
  const FormSayfasi({
    super.key,
    required this.baslik,
    required this.kaydet,
    required this.alanlar,
    required this.formKey,
    this.eylemler,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(baslik),
        actions: [
          ...?eylemler,
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: kaydet,
              icon: const Icon(Icons.check),
              label: const Text('Kaydet'),
            ),
          ),
        ],
      ),
      body: Form(
        key: formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final a in alanlar) ...[a, bosluk],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? zorunlu(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Bu alan zorunlu' : null;

InputDecoration kutu(String etiket, {String? ipucu}) => InputDecoration(
  labelText: etiket,
  hintText: ipucu,
  border: const OutlineInputBorder(),
);

// ------------------------------------------------------------------ Dosya
class DosyaFormu extends StatefulWidget {
  final Dosya? dosya;
  final String? tur;
  const DosyaFormu({super.key, this.dosya, this.tur});
  @override
  State<DosyaFormu> createState() => _DosyaFormuState();
}

class _DosyaFormuState extends State<DosyaFormu> {
  final _key = GlobalKey<FormState>();
  late final Dosya d;
  late final TextEditingController esas, mahkeme, konu, deger, icNo, etiket;
  bool _mahkemeBagli = false;

  @override
  void initState() {
    super.initState();
    final m = widget.dosya;
    d = m == null
        ? Dosya(
            id: yeniId(),
            esasNo: '',
            mahkeme: '',
            tur: widget.tur ?? 'Hukuk',
            acilisTarihi: DateTime.now(),
          )
        : Dosya.fromJson(m.toJson());
    esas = TextEditingController(text: d.esasNo);
    mahkeme = TextEditingController(text: d.mahkeme);
    konu = TextEditingController(text: d.konu);
    deger = TextEditingController(
      text: d.davaDegeri == null ? '' : d.davaDegeri!.toStringAsFixed(0),
    );
    icNo = TextEditingController(text: d.icNo);
    etiket = TextEditingController(text: d.etiketler.join(', '));
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final depo = context.depo;
    final esasNo = esas.text.trim();
    final mah = mahkeme.text.trim();
    final cakisan =
        esasNo.isNotEmpty &&
        depo.dosyalar.any(
          (x) =>
              x.id != d.id &&
              x.esasNo.toLowerCase() == esasNo.toLowerCase() &&
              x.mahkeme.toLowerCase() == mah.toLowerCase(),
        );
    if (cakisan) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          persist: false,
          content: Text('Bu mahkemede aynı esas numaralı bir dosya zaten var.'),
        ),
      );
      return;
    }
    final hedef = widget.dosya ?? d;
    hedef
      ..esasNo = esasNo
      ..mahkeme = mah
      ..tur = d.tur
      ..konu = konu.text.trim()
      ..muvekkilIds = d.muvekkilIds
      ..muvekkilSifati = d.muvekkilSifati
      ..karsiTarafIds = d.karsiTarafIds
      ..karsiVekilId = d.karsiVekilId
      ..durum = d.durum
      ..acilisTarihi = d.acilisTarihi
      ..davaDegeri = double.tryParse(
        deger.text.replaceAll('.', '').replaceAll(',', '.'),
      )
      ..icNo = icNo.text.trim()
      ..etiketler = etiket.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList()
      ..arsiv = d.durum == 'Kapandı / Arşiv' ? true : d.arsiv;
    depo.dosyaKaydet(hedef);
    Navigator.pop(context, hedef);
  }

  bool get davasiz => davasizTurler.contains(d.tur);

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final mahkemeler = depo.dosyalar.map((e) => e.mahkeme).toSet().toList()
      ..sort();
    return FormSayfasi(
      formKey: _key,
      baslik: widget.dosya == null ? 'Yeni dosya' : 'Dosyayı düzenle',
      kaydet: _kaydet,
      alanlar: [
        Row(
          children: [
            Expanded(
              child: SecimAlani(
                etiket: 'Dosya türü',
                deger: d.tur,
                secenekler: dosyaTurleri,
                degisti: (v) => setState(() => d.tur = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SecimAlani(
                etiket: 'Durum',
                deger: d.durum,
                secenekler: dosyaDurumlari,
                degisti: (v) => setState(() => d.durum = v),
              ),
            ),
          ],
        ),
        if (davasiz)
          const Text(
            'Danışmanlık, sözleşme hazırlama gibi işlerde esas no ve mahkeme '
            'gerekmez; boş bırakabilirsiniz.',
            style: TextStyle(color: Colors.black54),
          ),
        TextFormField(
          controller: esas,
          decoration: kutu(
            davasiz ? 'Esas no (varsa)' : 'Esas no *',
            ipucu: 'Örn. 2026/123 E.',
          ),
          validator: davasiz ? null : zorunlu,
        ),
        Autocomplete<String>(
          initialValue: TextEditingValue(text: mahkeme.text),
          optionsBuilder: (v) => mahkemeler.where(
            (m) => m.toLowerCase().contains(v.text.toLowerCase()),
          ),
          onSelected: (v) => mahkeme.text = v,
          fieldViewBuilder: (c, ctrl, focus, submit) {
            if (!_mahkemeBagli) {
              _mahkemeBagli = true;
              ctrl.addListener(() => mahkeme.text = ctrl.text);
            }
            return TextFormField(
              controller: ctrl,
              focusNode: focus,
              decoration: kutu(
                davasiz ? 'Mahkeme / kurum (varsa)' : 'Mahkeme *',
                ipucu: 'Örn. İstanbul 5. Asliye Hukuk Mahkemesi',
              ),
              validator: davasiz ? null : zorunlu,
            );
          },
        ),
        TextFormField(
          controller: konu,
          decoration: davasiz
              ? kutu('İşin konusu *', ipucu: 'Örn. kira sözleşmesi hazırlama')
              : kutu('Dava konusu', ipucu: 'Örn. alacak, boşanma'),
          validator: davasiz
              ? (v) =>
                    (v == null || v.trim().isEmpty) &&
                        esas.text.trim().isEmpty &&
                        mahkeme.text.trim().isEmpty
                    ? 'İşin konusunu yazın'
                    : null
              : null,
        ),
        KisiSecici(
          etiket: 'Müvekkil(ler)',
          secili: d.muvekkilIds,
          varsayilanRol: 'Müvekkil',
          degisti: (l) => setState(() => d.muvekkilIds = l),
        ),
        SecimAlani(
          etiket: 'Müvekkil sıfatı',
          deger: d.muvekkilSifati,
          secenekler: muvekkilSifatlari,
          degisti: (v) => setState(() => d.muvekkilSifati = v),
        ),
        KisiSecici(
          etiket: 'Karşı taraf',
          secili: d.karsiTarafIds,
          varsayilanRol: 'Karşı taraf',
          degisti: (l) => setState(() => d.karsiTarafIds = l),
        ),
        KisiSecici(
          etiket: 'Karşı taraf vekili',
          secili: [?d.karsiVekilId],
          tekli: true,
          varsayilanRol: 'Avukat',
          degisti: (l) => setState(() => d.karsiVekilId = l.firstOrNull),
        ),
        TarihAlani(
          etiket: 'Açılış tarihi',
          deger: d.acilisTarihi,
          temizlenebilir: true,
          degisti: (v) => setState(() => d.acilisTarihi = v),
        ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: deger,
                keyboardType: TextInputType.number,
                decoration: kutu('Dava değeri (TL)'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: icNo,
                decoration: kutu('İç dosya no'),
              ),
            ),
          ],
        ),
        TextFormField(
          controller: etiket,
          decoration: kutu('Etiketler', ipucu: 'Virgülle ayırın'),
        ),
      ],
    );
  }
}

/// Kişi seçme: mevcut kişilerden seç ya da yeni ekle.
class KisiSecici extends StatelessWidget {
  final String etiket;
  final List<String> secili;
  final bool tekli;
  final String varsayilanRol;
  final ValueChanged<List<String>> degisti;
  const KisiSecici({
    super.key,
    required this.etiket,
    required this.secili,
    required this.degisti,
    this.tekli = false,
    this.varsayilanRol = 'Müvekkil',
  });

  Future<void> _ekle(BuildContext context) async {
    final depo = context.depo;
    final aday = depo.kisiler.where((k) => !secili.contains(k.id)).toList()
      ..sort((a, b) => a.ad.compareTo(b.ad));
    final sonuc = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('$etiket seç'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, '__yeni__'),
            child: const Row(
              children: [
                Icon(Icons.person_add, size: 20),
                SizedBox(width: 8),
                Text('Yeni kişi ekle'),
              ],
            ),
          ),
          const Divider(),
          for (final k in aday)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, k.id),
              child: Text('${k.ad}  ·  ${k.rol}'),
            ),
        ],
      ),
    );
    if (sonuc == null || !context.mounted) return;
    String? id = sonuc;
    if (sonuc == '__yeni__') {
      final k = await Navigator.of(context).push<Kisi>(
        MaterialPageRoute(
          builder: (_) => KisiFormu(varsayilanRol: varsayilanRol),
        ),
      );
      id = k?.id;
    }
    if (id == null) return;
    degisti(tekli ? [id] : [...secili, id]);
  }

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    return InputDecorator(
      decoration: kutu(etiket),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final id in secili)
            InputChip(
              label: Text(depo.kisi(id)?.ad ?? '?'),
              onDeleted: () => degisti(secili.where((x) => x != id).toList()),
            ),
          if (!tekli || secili.isEmpty)
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Ekle'),
              onPressed: () => _ekle(context),
            ),
        ],
      ),
    );
  }
}

/// Dosya seçme alanı (duruşma ve iş formlarında).
class DosyaSecici extends StatelessWidget {
  final String? secili;
  final bool bosOlabilir;
  final ValueChanged<String?> degisti;
  const DosyaSecici({
    super.key,
    required this.secili,
    required this.degisti,
    this.bosOlabilir = false,
  });
  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final liste =
        depo.dosyalar.where((d) => !d.arsiv || d.id == secili).toList()
          ..sort((a, b) => a.mahkeme.compareTo(b.mahkeme));
    return DropdownButtonFormField<String?>(
      initialValue: secili,
      isExpanded: true,
      decoration: kutu(bosOlabilir ? 'Dosya' : 'Dosya *'),
      validator: (v) => (!bosOlabilir && v == null) ? 'Dosya seçin' : null,
      items: [
        if (bosOlabilir)
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('Dosyasız (genel iş)'),
          ),
        for (final d in liste)
          DropdownMenuItem<String?>(
            value: d.id,
            child: Text(d.baslik, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: degisti,
    );
  }
}

// ---------------------------------------------------------------- Duruşma
class DurusmaFormu extends StatefulWidget {
  final Durusma? durusma;
  final String? dosyaId;
  final DateTime? gun;
  const DurusmaFormu({super.key, this.durusma, this.dosyaId, this.gun});
  @override
  State<DurusmaFormu> createState() => _DurusmaFormuState();
}

class _DurusmaFormuState extends State<DurusmaFormu> {
  final _key = GlobalKey<FormState>();
  late final Durusma d;
  late final TextEditingController salon, sonuc;

  @override
  void initState() {
    super.initState();
    final g = widget.gun;
    d = widget.durusma != null
        ? Durusma.fromJson(widget.durusma!.toJson())
        : Durusma(
            id: yeniId(),
            dosyaId: widget.dosyaId ?? '',
            tarih: g == null
                ? DateTime(
                    DateTime.now().year,
                    DateTime.now().month,
                    DateTime.now().day + 1,
                    9,
                    30,
                  )
                : DateTime(g.year, g.month, g.day, 9, 30),
          );
    salon = TextEditingController(text: d.salon);
    sonuc = TextEditingController(text: d.sonuc);
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final hedef = widget.durusma ?? d;
    hedef
      ..dosyaId = d.dosyaId
      ..tarih = d.tarih
      ..salon = salon.text.trim()
      ..eDurusma = d.eDurusma
      ..tur = d.tur
      ..sonuc = sonuc.text.trim()
      ..tamamlandi = d.tamamlandi;
    context.depo.durusmaKaydet(hedef);
    Navigator.pop(context, hedef);
  }

  @override
  Widget build(BuildContext context) {
    return FormSayfasi(
      formKey: _key,
      baslik: widget.durusma == null ? 'Yeni duruşma' : 'Duruşmayı düzenle',
      kaydet: _kaydet,
      eylemler: [
        if (widget.durusma != null)
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await onayla(context, 'Bu duruşma silinsin mi?') &&
                  context.mounted) {
                context.depo.durusmaSil(widget.durusma!.id);
                Navigator.pop(context);
              }
            },
          ),
      ],
      alanlar: [
        DosyaSecici(
          secili: d.dosyaId.isEmpty ? null : d.dosyaId,
          degisti: (v) => setState(() => d.dosyaId = v ?? ''),
        ),
        TarihAlani(
          etiket: 'Tarih ve saat *',
          deger: d.tarih,
          saatli: true,
          degisti: (v) => setState(() => d.tarih = v ?? d.tarih),
        ),
        if (!isGunuMu(d.tarih))
          const Text(
            'Uyarı: seçilen gün hafta sonu ya da resmi tatil.',
            style: TextStyle(color: sureRengi),
          ),
        SecimAlani(
          etiket: 'Duruşma türü',
          deger: d.tur,
          secenekler: durusmaTurleri,
          degisti: (v) => setState(() => d.tur = v),
        ),
        TextFormField(controller: salon, decoration: kutu('Salon / yer')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('E-duruşma'),
          value: d.eDurusma,
          onChanged: (v) => setState(() => d.eDurusma = v),
        ),
        if (widget.durusma != null) ...[
          TextFormField(
            controller: sonuc,
            maxLines: 4,
            decoration: kutu('Sonuç / ara karar'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tamamlandı'),
            value: d.tamamlandi,
            onChanged: (v) => setState(() => d.tamamlandi = v),
          ),
        ],
      ],
    );
  }
}

/// Duruşma sonrası: ara karar, sonraki duruşma ve verilen süre tek formda.
class SonucFormu extends StatefulWidget {
  final Durusma durusma;
  const SonucFormu({super.key, required this.durusma});
  @override
  State<SonucFormu> createState() => _SonucFormuState();
}

class _SonucFormuState extends State<SonucFormu> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController sonuc;
  final sureBaslik = TextEditingController();
  final sureMiktar = TextEditingController();
  DateTime? sonraki;
  bool sureVar = false;
  String birim = 'hafta';
  bool kesin = true;

  @override
  void initState() {
    super.initState();
    sonuc = TextEditingController(text: widget.durusma.sonuc);
  }

  SureSonucu? get _hesap {
    final m = int.tryParse(sureMiktar.text);
    if (!sureVar || m == null) return null;
    return sureHesapla(
      widget.durusma.tarih,
      m,
      birim,
      ceza: context.depo.dosya(widget.durusma.dosyaId)?.tur == 'Ceza',
    );
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final depo = context.depo;
    final d = widget.durusma;
    d
      ..sonuc = sonuc.text.trim()
      ..tamamlandi = true;
    if (sonraki != null) {
      depo.durusmalar.add(
        Durusma(
          id: yeniId(),
          dosyaId: d.dosyaId,
          tarih: sonraki!,
          salon: d.salon,
          eDurusma: d.eDurusma,
        ),
      );
    }
    final h = _hesap;
    if (h != null) {
      depo.isler.add(
        Is(
          id: yeniId(),
          baslik: sureBaslik.text.trim(),
          dosyaId: d.dosyaId,
          tebligTarihi: gunBasi(d.tarih),
          sureMiktar: int.parse(sureMiktar.text),
          sureBirim: birim,
          sonGun: h.sonGun,
          kesin: kesin,
        ),
      );
    }
    depo.durusmaKaydet(d);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final h = _hesap;
    return FormSayfasi(
      formKey: _key,
      baslik: 'Duruşma sonucu',
      kaydet: _kaydet,
      alanlar: [
        Text(
          '${context.depo.dosyaBasligi(widget.durusma.dosyaId)}\n'
          '${gunSaatFmt(widget.durusma.tarih)} duruşması',
        ),
        ZabitKutusu(
          dosyaId: widget.durusma.dosyaId,
          durusma: widget.durusma,
          bitti: () {
            if (mounted && widget.durusma.tamamlandi) Navigator.pop(context);
          },
        ),
        TextFormField(
          controller: sonuc,
          maxLines: 5,
          autofocus: true,
          decoration: kutu('Ne oldu? Ara karar'),
        ),
        TarihAlani(
          etiket: 'Sonraki duruşma',
          deger: sonraki,
          saatli: true,
          temizlenebilir: true,
          degisti: (v) => setState(() => sonraki = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kararda süre verildi'),
          value: sureVar,
          onChanged: (v) => setState(() => sureVar = v),
        ),
        if (sureVar) ...[
          TextFormField(
            controller: sureBaslik,
            decoration: kutu('Yapılacak iş *', ipucu: 'Örn. Tanık listesi sun'),
            validator: (v) => sureVar ? zorunlu(v) : null,
          ),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: sureMiktar,
                  keyboardType: TextInputType.number,
                  decoration: kutu('Süre *'),
                  validator: (v) => sureVar && int.tryParse(v ?? '') == null
                      ? 'Sayı girin'
                      : null,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SecimAlani(
                  etiket: 'Birim',
                  deger: birim,
                  secenekler: const ['gün', 'hafta', 'ay'],
                  degisti: (v) => setState(() => birim = v),
                ),
              ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kesin süre'),
            value: kesin,
            onChanged: (v) => setState(() => kesin = v ?? false),
          ),
          if (h != null) SureBilgisi(h),
        ],
      ],
    );
  }
}

class SureBilgisi extends StatelessWidget {
  final SureSonucu h;
  const SureBilgisi(this.h, {super.key});
  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hesaplanan son gün: ${gunFmt(h.sonGun)} (${gunAdiFmt(h.sonGun)})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (h.kaydirildi)
              Text(
                '${gunFmt(h.hamSonGun)} tatile denk geldiği için ilk iş gününe kaydırıldı.',
              ),
            if (h.uzatma != null)
              Text(
                '${gunFmt(h.hamSonGun)} adli tatile denk geldiği için '
                'uzatıldı (${h.uzatma}). Acele işlerde adli tatil süreyi '
                'uzatmaz; öyleyse son günü elle düzeltin.',
                style: const TextStyle(color: sureRengi),
              )
            else if (h.adliTatil)
              const Text(
                'Dikkat: son gün adli tatil dönemine denk geliyor.',
                style: TextStyle(color: sureRengi),
              ),
            const Text(
              'Hesap öneridir, lütfen kontrol edin.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- Süre / iş
class IsFormu extends StatefulWidget {
  final Is? is_;
  final String? dosyaId;
  final bool tebligat;
  final DateTime? uetsTarihi; // UETS'den okunan ulaşma tarihi
  final String? baslikOnerisi;
  const IsFormu({
    super.key,
    this.is_,
    this.dosyaId,
    this.tebligat = false,
    this.uetsTarihi,
    this.baslikOnerisi,
  });
  @override
  State<IsFormu> createState() => _IsFormuState();
}

class _IsFormuState extends State<IsFormu> {
  final _key = GlobalKey<FormState>();
  late final Is i;
  late final TextEditingController baslik, miktar;
  bool elle = false;
  bool eTebligat = false;

  static const _hazirSureler = [
    ('Cevap dilekçesi', 2, 'hafta', true),
    ('Cevaba cevap dilekçesi', 2, 'hafta', true),
    ('İkinci cevap dilekçesi', 2, 'hafta', true),
    ('Bilirkişi raporuna itiraz', 2, 'hafta', true),
    ('İstinaf başvurusu', 2, 'hafta', true),
    ('İstinafa cevap', 2, 'hafta', true),
    ('Temyiz başvurusu', 1, 'ay', true),
    ('Ara karar gereği', 2, 'hafta', true),
    ('İcra takibine itiraz', 7, 'gün', true),
    ('İdari dava açma', 60, 'gün', true),
  ];

  @override
  void initState() {
    super.initState();
    eTebligat = widget.tebligat || widget.is_?.uetsTarihi != null;
    i = widget.is_ != null
        ? Is.fromJson(widget.is_!.toJson())
        : Is(
            id: yeniId(),
            baslik: '',
            dosyaId: widget.dosyaId,
            sonGun: gunBasi(DateTime.now()).add(const Duration(days: 7)),
          );
    if (widget.is_ == null && widget.uetsTarihi != null) {
      i.uetsTarihi = widget.uetsTarihi;
      i.tebligTarihi = uetsTeblig(widget.uetsTarihi!);
    }
    if (widget.is_ == null && widget.baslikOnerisi != null) {
      i.baslik = widget.baslikOnerisi!;
    }
    baslik = TextEditingController(text: i.baslik);
    miktar = TextEditingController(text: i.sureMiktar?.toString() ?? '');
    elle = widget.is_ != null;
  }

  SureSonucu? get _hesap {
    final m = int.tryParse(miktar.text);
    if (i.tebligTarihi == null || m == null) return null;
    return sureHesapla(
      i.tebligTarihi!,
      m,
      i.sureBirim,
      ceza: context.depo.dosya(i.dosyaId)?.tur == 'Ceza',
    );
  }

  void _yenidenHesapla() {
    final h = _hesap;
    if (h != null && !elle) i.sonGun = h.sonGun;
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final hedef = widget.is_ ?? i;
    hedef
      ..baslik = baslik.text.trim()
      ..dosyaId = i.dosyaId
      ..tarihKaynagi = eTebligat && i.uetsTarihi != null
          ? 'elle'
          : hedef.tarihKaynagi
      ..tarihNotu = null
      ..tebligTarihi = i.tebligTarihi
      ..uetsTarihi = eTebligat ? i.uetsTarihi : null
      ..sureMiktar = int.tryParse(miktar.text)
      ..sureBirim = i.sureBirim
      ..sonGun = i.sonGun
      ..kesin = i.kesin
      ..tamamlandi = i.tamamlandi;
    context.depo.isKaydet(hedef);
    Navigator.pop(context, hedef);
  }

  @override
  Widget build(BuildContext context) {
    final h = _hesap;
    return FormSayfasi(
      formKey: _key,
      baslik: widget.is_ != null
          ? 'Süre / işi düzenle'
          : widget.tebligat
          ? 'Tebligat geldi'
          : 'Yeni süre / iş',
      kaydet: _kaydet,
      eylemler: [
        if (widget.is_ != null)
          IconButton(
            tooltip: 'Sil',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await onayla(context, 'Bu iş silinsin mi?') &&
                  context.mounted) {
                context.depo.isSil(widget.is_!.id);
                Navigator.pop(context);
              }
            },
          ),
      ],
      alanlar: [
        if (i.tarihNotu != null)
          Text(
            i.tarihNotu!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        TextFormField(
          controller: baslik,
          decoration: kutu('Başlık *', ipucu: 'Örn. Cevap dilekçesi'),
          validator: zorunlu,
        ),
        DosyaSecici(
          secili: i.dosyaId,
          bosOlabilir: true,
          degisti: (v) => setState(() => i.dosyaId = v),
        ),
        if (widget.is_ == null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                for (final h in _hazirSureler)
                  ActionChip(
                    label: Text('${h.$1} · ${h.$2} ${h.$3}'),
                    onPressed: () => setState(() {
                      baslik.text = h.$1;
                      miktar.text = '${h.$2}';
                      i.sureBirim = h.$3;
                      i.kesin = h.$4;
                      elle = false;
                      _yenidenHesapla();
                    }),
                  ),
              ],
            ),
          ),
        Text(
          widget.tebligat ? 'Tebligat ve süre' : 'Süre hesabı (isteğe bağlı)',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Elektronik tebligat (UETS)'),
          subtitle: const Text(
            'Tebliğ, UETS\'ye ulaştığı günü izleyen 5. günün sonunda yapılmış sayılır',
          ),
          value: eTebligat,
          onChanged: (v) => setState(() {
            eTebligat = v;
            if (v && i.uetsTarihi != null) {
              i.tebligTarihi = uetsTeblig(i.uetsTarihi!);
            }
            elle = false;
            _yenidenHesapla();
          }),
        ),
        if (eTebligat) ...[
          TarihAlani(
            etiket: 'UETS\'ye ulaştığı tarih',
            deger: i.uetsTarihi,
            temizlenebilir: true,
            degisti: (v) => setState(() {
              i.uetsTarihi = v;
              i.tebligTarihi = v == null ? null : uetsTeblig(v);
              elle = false;
              _yenidenHesapla();
            }),
          ),
          if (i.tebligTarihi != null)
            Text(
              'Tebliğ tarihi: ${gunFmt(i.tebligTarihi!)} (${gunAdiFmt(i.tebligTarihi!)})',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
        ] else
          TarihAlani(
            etiket: 'Tebliğ / başlangıç tarihi',
            deger: i.tebligTarihi,
            temizlenebilir: true,
            degisti: (v) => setState(() {
              i.tebligTarihi = v;
              elle = false;
              _yenidenHesapla();
            }),
          ),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: miktar,
                keyboardType: TextInputType.number,
                decoration: kutu('Süre'),
                onChanged: (_) => setState(() {
                  elle = false;
                  _yenidenHesapla();
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SecimAlani(
                etiket: 'Birim',
                deger: i.sureBirim,
                secenekler: const ['gün', 'hafta', 'ay'],
                degisti: (v) => setState(() {
                  i.sureBirim = v;
                  elle = false;
                  _yenidenHesapla();
                }),
              ),
            ),
          ],
        ),
        if (h != null) SureBilgisi(h),
        TarihAlani(
          etiket: 'Son gün *',
          deger: i.sonGun,
          degisti: (v) => setState(() {
            if (v != null) i.sonGun = v;
            elle = true;
          }),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kesin süre'),
          subtitle: const Text('Kesin süreler kırmızı gösterilir'),
          value: i.kesin,
          onChanged: (v) => setState(() => i.kesin = v ?? false),
        ),
        if (widget.is_ != null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tamamlandı'),
            value: i.tamamlandi,
            onChanged: (v) => setState(() => i.tamamlandi = v ?? false),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------- Kişi
class KisiFormu extends StatefulWidget {
  final Kisi? kisi;
  final String varsayilanRol;
  const KisiFormu({super.key, this.kisi, this.varsayilanRol = 'Müvekkil'});
  @override
  State<KisiFormu> createState() => _KisiFormuState();
}

class _KisiFormuState extends State<KisiFormu> {
  final _key = GlobalKey<FormState>();
  late final Kisi k;
  late final TextEditingController ad, kimlik, tel, eposta, adres, baro, not;

  @override
  void initState() {
    super.initState();
    k = widget.kisi != null
        ? Kisi.fromJson(widget.kisi!.toJson())
        : Kisi(id: yeniId(), ad: '', rol: widget.varsayilanRol);
    ad = TextEditingController(text: k.ad);
    kimlik = TextEditingController(text: k.kimlikNo);
    tel = TextEditingController(text: k.telefon);
    eposta = TextEditingController(text: k.eposta);
    adres = TextEditingController(text: k.adres);
    baro = TextEditingController(text: k.baroSicil);
    not = TextEditingController(text: k.not);
  }

  void _kaydet() {
    if (!_key.currentState!.validate()) return;
    final hedef = widget.kisi ?? k;
    hedef
      ..ad = ad.text.trim()
      ..tuzel = k.tuzel
      ..rol = k.rol
      ..kimlikNo = kimlik.text.trim()
      ..telefon = tel.text.trim()
      ..eposta = eposta.text.trim()
      ..adres = adres.text.trim()
      ..baroSicil = baro.text.trim()
      ..not = not.text.trim();
    context.depo.kisiKaydet(hedef);
    Navigator.pop(context, hedef);
  }

  @override
  Widget build(BuildContext context) {
    return FormSayfasi(
      formKey: _key,
      baslik: widget.kisi == null ? 'Yeni kişi' : 'Kişiyi düzenle',
      kaydet: _kaydet,
      alanlar: [
        TextFormField(
          controller: ad,
          decoration: kutu('Ad soyad / unvan *'),
          validator: zorunlu,
        ),
        Row(
          children: [
            Expanded(
              child: SecimAlani(
                etiket: 'Rol',
                deger: k.rol,
                secenekler: kisiRolleri,
                degisti: (v) => setState(() => k.rol = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SecimAlani(
                etiket: 'Tür',
                deger: k.tuzel ? 'Tüzel kişi' : 'Gerçek kişi',
                secenekler: const ['Gerçek kişi', 'Tüzel kişi'],
                degisti: (v) => setState(() => k.tuzel = v == 'Tüzel kişi'),
              ),
            ),
          ],
        ),
        TextFormField(
          controller: tel,
          keyboardType: TextInputType.phone,
          decoration: kutu('Telefon'),
        ),
        TextFormField(
          controller: eposta,
          keyboardType: TextInputType.emailAddress,
          decoration: kutu('E-posta'),
        ),
        TextFormField(
          controller: adres,
          maxLines: 2,
          decoration: kutu('Adres'),
        ),
        TextFormField(
          controller: kimlik,
          decoration: kutu(k.tuzel ? 'Vergi no' : 'TC kimlik no'),
        ),
        if (k.rol == 'Avukat')
          TextFormField(controller: baro, decoration: kutu('Baro sicil no')),
        TextFormField(controller: not, maxLines: 3, decoration: kutu('Not')),
      ],
    );
  }
}

// -------------------------------------------------------------------- Not
Future<void> notDuzenle(
  BuildContext context,
  String dosyaId, {
  Not? not,
}) async {
  final ctrl = TextEditingController(text: not?.metin ?? '');
  var sabit = not?.sabit ?? false;
  final kaydet = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(not == null ? 'Not ekle' : 'Notu düzenle'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLines: 6,
                decoration: kutu('Not'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dosyanın en üstünde göster'),
                value: sabit,
                onChanged: (v) => set(() => sabit = v ?? false),
              ),
            ],
          ),
        ),
        actions: [
          if (not != null)
            TextButton(
              onPressed: () {
                context.depo.notSil(not.id);
                Navigator.pop(c, false);
              },
              child: const Text('Sil'),
            ),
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
    ),
  );
  if (kaydet != true || ctrl.text.trim().isEmpty || !context.mounted) return;
  final n =
      not ??
      Not(id: yeniId(), dosyaId: dosyaId, tarih: DateTime.now(), metin: '');
  n
    ..metin = ctrl.text.trim()
    ..sabit = sabit;
  context.depo.notKaydet(n);
}
