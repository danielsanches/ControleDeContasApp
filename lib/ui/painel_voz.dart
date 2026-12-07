import 'package:flutter/material.dart';

import '../data/reconhecedor_voz.dart';
import 'util.dart';

/// Abre o painel de escuta e devolve o que a pessoa falou (ou null).
Future<String?> ouvirLancamentoPorVoz(
  BuildContext context,
  ReconhecedorVoz reconhecedor,
) {
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => PainelVoz(reconhecedor: reconhecedor),
  );
}

/// Painel que ouve uma frase e mostra o texto enquanto a pessoa fala.
class PainelVoz extends StatefulWidget {
  const PainelVoz({super.key, required this.reconhecedor});
  final ReconhecedorVoz reconhecedor;

  @override
  State<PainelVoz> createState() => _PainelVozState();
}

class _PainelVozState extends State<PainelVoz> {
  String _parcial = '';
  FalhaVoz? _falha;
  bool _ouvindo = false;

  @override
  void initState() {
    super.initState();
    _ouvir();
  }

  Future<void> _ouvir() async {
    setState(() {
      _falha = null;
      _parcial = '';
      _ouvindo = true;
    });
    try {
      final texto = await widget.reconhecedor.ouvir(
        aoParcial: (p) {
          if (mounted) setState(() => _parcial = p);
        },
      );
      if (!mounted) return;
      if (texto == null) {
        setState(() {
          _ouvindo = false;
          _falha = const FalhaVoz(MotivoFalhaVoz.naoEntendeu);
        });
        return;
      }
      Navigator.pop(context, texto);
    } on FalhaVoz catch (f) {
      if (mounted) {
        setState(() {
          _ouvindo = false;
          _falha = f;
        });
      }
    }
  }

  Future<void> _cancelar() async {
    await widget.reconhecedor.cancelar();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _baixarPacote() async {
    final ok = await widget.reconhecedor.baixarPacotePtBr();
    if (!mounted) return;
    mostrarMensagem(
      context,
      ok
          ? 'O Android vai baixar o português (Brasil). Quando terminar, tente de novo.'
          : 'Instale "Português (Brasil)" em Configurações > Sistema > Idiomas > '
                'Reconhecimento de voz no dispositivo.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final falha = _falha;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              falha != null ? Icons.mic_off_rounded : Icons.mic_rounded,
              size: 44,
              color: falha != null ? esquema.error : esquema.primary,
            ),
            const SizedBox(height: 12),
            Text(
              falha?.mensagem ??
                  (_parcial.isEmpty
                      ? 'Fale o lançamento…\nEx.: "mercado 85 reais ontem no Nubank"'
                      : _parcial),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: _parcial.isEmpty || falha != null ? 14 : 18,
                fontWeight: _parcial.isEmpty || falha != null
                    ? FontWeight.w400
                    : FontWeight.w600,
              ),
            ),
            if (_ouvindo) ...[
              const SizedBox(height: 14),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelar,
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ouvindo
                      ? FilledButton(
                          onPressed: widget.reconhecedor.concluir,
                          child: const Text('Concluir'),
                        )
                      : falha?.motivo == MotivoFalhaVoz.semPacotePtBr
                      ? FilledButton(
                          onPressed: _baixarPacote,
                          child: const Text('Baixar pt-BR'),
                        )
                      : FilledButton(
                          onPressed: _ouvir,
                          child: const Text('Falar de novo'),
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
