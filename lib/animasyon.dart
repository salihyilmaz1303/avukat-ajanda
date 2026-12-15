import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tema.dart';
import 'tercihler.dart';

/// Kefeleri bir o yana bir bu yana sallanan adalet terazisi.
/// Animasyonlar kapalıysa sabit bir terazi gösterir.
class TeraziAnimasyonu extends StatefulWidget {
  final double boyut;
  final Color? renk;
  final bool hareketli;
  const TeraziAnimasyonu({
    super.key,
    this.boyut = 64,
    this.renk,
    this.hareketli = true,
  });

  @override
  State<TeraziAnimasyonu> createState() => _TeraziAnimasyonuState();
}

class _TeraziAnimasyonuState extends State<TeraziAnimasyonu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.hareketli && Tercihler.ornek.animasyonlar) {
      _c.repeat(reverse: true);
    } else {
      _c.value = 0.5;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renk = widget.renk ?? Renkler.morMavi;
    return SizedBox.square(
      dimension: widget.boyut,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: _TeraziCizici(
            // -1 .. 1 arası, yumuşak geçişli
            Curves.easeInOut.transform(_c.value) * 2 - 1,
            renk,
          ),
        ),
      ),
    );
  }
}

class _TeraziCizici extends CustomPainter {
  final double egim; // -1..1
  final Color renk;
  _TeraziCizici(this.egim, this.renk);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final kalin = Paint()
      ..color = renk
      ..strokeWidth = w * 0.05
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final ince = Paint()
      ..color = renk
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    final dolu = Paint()..color = renk;

    final tepe = Offset(w / 2, h * 0.2);
    // Direk ve kaide
    canvas.drawLine(tepe, Offset(w / 2, h * 0.86), kalin);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w / 2, h * 0.9),
          width: w * 0.42,
          height: h * 0.07,
        ),
        Radius.circular(h * 0.03),
      ),
      dolu,
    );
    canvas.drawCircle(tepe, w * 0.055, dolu);

    // Kiriş
    final aci = egim * 12 * math.pi / 180;
    final yari = w * 0.38;
    final dx = math.cos(aci) * yari, dy = math.sin(aci) * yari;
    final sol = Offset(tepe.dx - dx, tepe.dy - dy);
    final sag = Offset(tepe.dx + dx, tepe.dy + dy);
    canvas.drawLine(sol, sag, kalin);

    // Kefeler (ipler hep dikey kalır)
    for (final uc in [sol, sag]) {
      final ipBoy = h * 0.32;
      final kefe = Offset(uc.dx, uc.dy + ipBoy);
      final genis = w * 0.17;
      canvas.drawLine(uc, Offset(kefe.dx - genis, kefe.dy), ince);
      canvas.drawLine(uc, Offset(kefe.dx + genis, kefe.dy), ince);
      final yol = Path()
        ..moveTo(kefe.dx - genis, kefe.dy)
        ..quadraticBezierTo(
          kefe.dx,
          kefe.dy + h * 0.13,
          kefe.dx + genis,
          kefe.dy,
        )
        ..close();
      canvas.drawPath(yol, dolu);
    }
  }

  @override
  bool shouldRepaint(_TeraziCizici o) => o.egim != egim || o.renk != renk;
}

/// "… yükleniyor" gibi bekleme pencereleri için terazili gösterge.
class TeraziBekleme extends StatelessWidget {
  final String metin;
  const TeraziBekleme(this.metin, {super.key});
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const TeraziAnimasyonu(boyut: 72),
        const SizedBox(height: 12),
        Text(metin, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Açılışta kısa bir karşılama animasyonu, ardından uygulama.
class AcilisSarmal extends StatefulWidget {
  final Widget child;
  final bool goster;
  const AcilisSarmal({super.key, required this.child, this.goster = true});
  @override
  State<AcilisSarmal> createState() => _AcilisSarmalState();
}

class _AcilisSarmalState extends State<AcilisSarmal>
    with SingleTickerProviderStateMixin {
  late bool _gorunur = widget.goster;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (_gorunur) {
      _c.forward().whenComplete(() {
        if (mounted) setState(() => _gorunur = false);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_gorunur) return widget.child;
    return Stack(
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            // Son %20'de kaybolur
            final saydamlik = t < 0.8 ? 1.0 : (1 - (t - 0.8) / 0.2);
            final giris = Curves.elasticOut.transform((t / 0.45).clamp(0, 1));
            final yazi = Curves.easeOut.transform(
              ((t - 0.25) / 0.3).clamp(0, 1),
            );
            return IgnorePointer(
              ignoring: t > 0.8,
              child: Opacity(
                opacity: saydamlik.clamp(0, 1),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: Renkler.railGradyan,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: 0.4 + 0.6 * giris,
                          child: const TeraziAnimasyonu(
                            boyut: 130,
                            renk: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Opacity(
                          opacity: yazi,
                          child: Transform.translate(
                            offset: Offset(0, 16 * (1 - yazi)),
                            child: const Column(
                              children: [
                                Text(
                                  'Avukat Ajanda',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Duruşmalar · Süreler · Dosyalar',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w400,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
