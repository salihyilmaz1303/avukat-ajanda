import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'ofis/ofis.dart';
import 'screens/dosya_detay.dart';
import 'store.dart';
import 'tarih.dart';

/// Depoya ağaç içinden erişim; depo değişince bağlı ekranlar yenilenir.
class DepoKapsam extends InheritedNotifier<Depo> {
  const DepoKapsam({super.key, required Depo depo, required super.child})
    : super(notifier: depo);

  static Depo of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DepoKapsam>()!.notifier!;
}

/// Ofis bilgisi (atama, iş, bildirim) değişince bağlı ekranlar yenilenir.
class OfisKapsam extends InheritedNotifier<Ofis> {
  OfisKapsam({super.key, required super.child}) : super(notifier: Ofis.ornek);
}

extension DepoX on BuildContext {
  Depo get depo => DepoKapsam.of(this);
  Ofis get ofis {
    dependOnInheritedWidgetOfExactType<OfisKapsam>();
    return Ofis.ornek;
  }

  bool get genis => MediaQuery.sizeOf(this).width >= 840;
}

Color durumRengi(String durum) {
  switch (durum) {
    case 'Derdest':
      return const Color(0xFF1565C0);
    case 'Karar verildi':
      return const Color(0xFF6A1B9A);
    case 'İstinafta':
    case 'Temyizde':
      return const Color(0xFFE65100);
    case 'Kesinleşti':
      return const Color(0xFF2E7D32);
    default:
      return const Color(0xFF616161);
  }
}

class DurumEtiketi extends StatelessWidget {
  final String durum;
  const DurumEtiketi(this.durum, {super.key});
  @override
  Widget build(BuildContext context) {
    final r = durumRengi(durum);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: r.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        durum,
        style: TextStyle(color: r, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

const durusmaRengi = Color(0xFF1565C0);
const sureRengi = Color(0xFFC62828);
const isRengi = Color(0xFFEF6C00);

Color isRenk(Is i) {
  if (i.tamamlandi) return Colors.grey;
  if (kalanGun(i.sonGun) < 0) return sureRengi;
  return i.kesin ? sureRengi : isRengi;
}

void dosyayiAc(BuildContext context, String? dosyaId) {
  if (dosyaId == null || context.depo.dosya(dosyaId) == null) return;
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => DosyaDetay(dosyaId: dosyaId)));
}

class DurusmaSatiri extends StatelessWidget {
  final Durusma durusma;
  final bool tarihGoster;
  final VoidCallback? onTap;
  final Widget? trailing;
  const DurusmaSatiri(
    this.durusma, {
    super.key,
    this.tarihGoster = false,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final d = durusma;
    final dosya = depo.dosya(d.dosyaId);
    final alt = [
      if (dosya != null && depo.muvekkilAdlari(dosya).isNotEmpty)
        depo.muvekkilAdlari(dosya),
      d.tur,
      if (d.eDurusma) 'E-duruşma',
      if (d.salon.isNotEmpty) d.salon,
    ].join(' · ');
    return ListTile(
      onTap: onTap ?? () => dosyayiAc(context, d.dosyaId),
      leading: Container(
        width: 56,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: (d.tamamlandi ? Colors.grey : durusmaRengi).withValues(
            alpha: 0.1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                saatFmt(d.tarih),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: d.tamamlandi ? Colors.grey : durusmaRengi,
                ),
              ),
              if (tarihGoster)
                Text(
                  '${d.tarih.day}.${d.tarih.month.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 11),
                ),
            ],
          ),
        ),
      ),
      title: Text(
        depo.dosyaBasligi(d.dosyaId),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(alt, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: trailing,
    );
  }
}

class IsSatiri extends StatelessWidget {
  final Is is_;
  final bool dosyaGoster;
  final VoidCallback? onTap;
  const IsSatiri(this.is_, {super.key, this.dosyaGoster = true, this.onTap});

  @override
  Widget build(BuildContext context) {
    final depo = context.depo;
    final i = is_;
    final renk = isRenk(i);
    return ListTile(
      onTap: onTap,
      leading: Checkbox(
        value: i.tamamlandi,
        onChanged: (v) {
          i.tamamlandi = v ?? false;
          depo.degisti();
        },
      ),
      title: Row(
        children: [
          if (i.kesin)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(Icons.gavel, size: 16, color: renk),
            ),
          Expanded(
            child: Text(
              i.baslik,
              style: TextStyle(
                decoration: i.tamamlandi ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
      subtitle: Text(
        [
          if (i.tarihBilinmiyor)
            'Tebliğ tarihini girin'
          else
            'Son gün ${gunFmt(i.sonGun)}',
          if (i.tarihNotu != null) 'Tarihi kontrol edin',
          if (i.kesin) 'Kesin süre',
          if (dosyaGoster && i.dosyaId != null) depo.dosyaBasligi(i.dosyaId),
        ].join(' · '),
      ),
      trailing: i.tamamlandi
          ? null
          : Text(
              kalanGunMetni(i.sonGun),
              style: TextStyle(color: renk, fontWeight: FontWeight.w600),
            ),
    );
  }
}

class BolumBasligi extends StatelessWidget {
  final String metin;
  final Color? renk;
  final Widget? sag;
  const BolumBasligi(this.metin, {super.key, this.renk, this.sag});
  @override
  Widget build(BuildContext context) {
    final r = renk ?? const Color(0xFF3F51B5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 8, 6),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: r,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Text(
              metin,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: r, fontWeight: FontWeight.w800),
            ),
          ),
          ?sag,
        ],
      ),
    );
  }
}

class BosMesaj extends StatelessWidget {
  final String metin;
  const BosMesaj(this.metin, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text(metin, style: const TextStyle(color: Colors.grey)),
  );
}

Future<bool> onayla(
  BuildContext context,
  String soru, {
  String evet = 'Sil',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(soru),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(evet),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<DateTime?> tarihSec(BuildContext context, DateTime? ilk) =>
    showDatePicker(
      context: context,
      initialDate: ilk ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

Future<DateTime?> tarihSaatSec(BuildContext context, DateTime? ilk) async {
  final t = await tarihSec(context, ilk);
  if (t == null || !context.mounted) return null;
  final s = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(ilk ?? DateTime(2000, 1, 1, 9, 30)),
  );
  if (s == null) return null;
  return DateTime(t.year, t.month, t.day, s.hour, s.minute);
}

/// Form içinde tıklanınca tarih seçtiren alan.
class TarihAlani extends StatelessWidget {
  final String etiket;
  final DateTime? deger;
  final bool saatli;
  final ValueChanged<DateTime?> degisti;
  final bool temizlenebilir;
  const TarihAlani({
    super.key,
    required this.etiket,
    required this.deger,
    required this.degisti,
    this.saatli = false,
    this.temizlenebilir = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final r = saatli
            ? await tarihSaatSec(context, deger)
            : await tarihSec(context, deger);
        if (r != null) degisti(r);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiket,
          border: const OutlineInputBorder(),
          suffixIcon: temizlenebilir && deger != null
              ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () => degisti(null),
                )
              : Icon(saatli ? Icons.schedule : Icons.calendar_today),
        ),
        child: Text(
          deger == null
              ? 'Seçilmedi'
              : (saatli ? gunSaatFmt(deger!) : gunFmt(deger!)),
        ),
      ),
    );
  }
}

/// Liste içinden seçim alanı.
class SecimAlani extends StatelessWidget {
  final String etiket;
  final String deger;
  final List<String> secenekler;
  final ValueChanged<String> degisti;
  const SecimAlani({
    super.key,
    required this.etiket,
    required this.deger,
    required this.secenekler,
    required this.degisti,
  });
  @override
  Widget build(BuildContext context) {
    final liste = secenekler.contains(deger)
        ? secenekler
        : [deger, ...secenekler];
    return DropdownButtonFormField<String>(
      initialValue: deger,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: etiket,
        border: const OutlineInputBorder(),
      ),
      items: liste
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(s, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) degisti(v);
      },
    );
  }
}

const bosluk = SizedBox(height: 12);
