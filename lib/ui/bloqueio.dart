import 'package:flutter/material.dart';

import '../app.dart';
import '../seguranca.dart';
import 'tema.dart';

/// Cobre o app com a tela de bloqueio enquanto a biometria não for confirmada.
class BloqueioBiometrico extends StatefulWidget {
  const BloqueioBiometrico({super.key, required this.child, this.seguranca});
  final Widget child;

  /// Permite injetar o controle de bloqueio (testes); por padrão usa o do app.
  final Seguranca? seguranca;

  @override
  State<BloqueioBiometrico> createState() => _BloqueioBiometricoState();
}

class _BloqueioBiometricoState extends State<BloqueioBiometrico>
    with WidgetsBindingObserver {
  bool _pedindo = false;

  Seguranca get _seg => widget.seguranca ?? app.seguranca;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seg.addListener(_aoMudar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _pedirBiometria());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _seg.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    if (!mounted) return;
    setState(() {});
    _pedirBiometria();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.paused) {
      _seg.aoIrParaSegundoPlano();
    } else if (estado == AppLifecycleState.resumed) {
      _seg.aoVoltar();
    }
  }

  Future<void> _pedirBiometria() async {
    if (_pedindo || !_seg.bloqueado) return;
    _pedindo = true;
    try {
      await _seg.desbloquear();
    } finally {
      _pedindo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloqueado = _seg.bloqueado;
    return Stack(
      children: [
        // Os dados continuam fora da tela enquanto bloqueado.
        Offstage(offstage: bloqueado, child: widget.child),
        if (bloqueado) _TelaBloqueio(aoDesbloquear: _pedirBiometria),
      ],
    );
  }
}

class _TelaBloqueio extends StatelessWidget {
  const _TelaBloqueio({required this.aoDesbloquear});
  final VoidCallback aoDesbloquear;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: FundoAuraTopo(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FaixaDestaque(
                    padding: const EdgeInsets.all(24),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 38,
                      color: esquema.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Contas Simples',
                    style: Tema.estiloDisplay(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: esquema.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bloqueado',
                    style: TextStyle(color: esquema.onSurfaceVariant),
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: aoDesbloquear,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: const Text('Desbloquear'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
