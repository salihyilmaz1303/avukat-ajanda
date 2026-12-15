import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'animasyon.dart';
import 'tema.dart';
import 'tercihler.dart';

final _yerel = LocalAuthentication();
bool _dogruluyor = false;

bool get kilitPlatformu =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.windows);

Future<bool> kilitDestekleniyor() async {
  if (!kilitPlatformu) return false;
  try {
    return await _yerel.isDeviceSupported();
  } catch (_) {
    return false;
  }
}

/// Parmak izi / yüz / Windows Hello (yoksa cihaz PIN'i) ile doğrulama.
Future<bool> kimlikDogrula(String neden) async {
  if (_dogruluyor) return false;
  _dogruluyor = true;
  try {
    return await _yerel.authenticate(
      localizedReason: neden,
      persistAcrossBackgrounding: true,
    );
  } catch (e) {
    debugPrint('Kimlik doğrulama: $e');
    return false;
  } finally {
    _dogruluyor = false;
  }
}

/// Kilit açıksa uygulamanın üstünü kapatır; açılışta ve arka plandan
/// dönüşte (ayarlanan süreden sonra) parmak izi ister.
class KilitSarmal extends StatefulWidget {
  final Widget child;
  const KilitSarmal({super.key, required this.child});
  @override
  State<KilitSarmal> createState() => _KilitSarmalState();
}

class _KilitSarmalState extends State<KilitSarmal> {
  late bool _kilitli = Tercihler.ornek.kilit && kilitPlatformu;
  DateTime? _arkaPlan;
  late final AppLifecycleListener _yasam;

  @override
  void initState() {
    super.initState();
    _yasam = AppLifecycleListener(
      onHide: () {
        if (!_dogruluyor) _arkaPlan ??= DateTime.now();
      },
      onShow: () {
        final a = _arkaPlan;
        _arkaPlan = null;
        if (_dogruluyor || a == null || !Tercihler.ornek.kilit) return;
        final dk = Tercihler.ornek.kilitDakika;
        if (DateTime.now().difference(a) >= Duration(minutes: dk)) {
          setState(() => _kilitli = true);
          _ac();
        }
      },
    );
    if (_kilitli) WidgetsBinding.instance.addPostFrameCallback((_) => _ac());
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  Future<void> _ac() async {
    final ok = await kimlikDogrula('Avukat Ajanda\'yı açmak için doğrulayın');
    if (ok && mounted) setState(() => _kilitli = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_kilitli) return widget.child;
    return Stack(
      children: [
        Offstage(child: widget.child),
        Material(
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: Renkler.railGradyan),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TeraziAnimasyonu(boyut: 110, renk: Colors.white),
                  const SizedBox(height: 16),
                  const Text(
                    'Avukat Ajanda kilitli',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Renkler.lacivert,
                    ),
                    onPressed: _ac,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Kilidi aç'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
