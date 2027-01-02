import 'package:flutter/material.dart';

import '../app.dart';
import '../data/assistente_gastos.dart';
import '../data/perguntas_gastos.dart';
import 'tema.dart';

class PerguntasGastosPage extends StatefulWidget {
  const PerguntasGastosPage({super.key, this.servico, this.hoje});

  /// Permite injetar o serviço em testes; por padrão usa o do app.
  final AssistenteGastos? servico;
  final DateTime? hoje;

  @override
  State<PerguntasGastosPage> createState() => _PerguntasGastosPageState();
}

class _PerguntasGastosPageState extends State<PerguntasGastosPage> {
  late final AssistenteGastos _servico;
  final _controller = TextEditingController();
  bool _carregando = false;
  RespostaGastos? _resposta;

  @override
  void initState() {
    super.initState();
    _servico = widget.servico ?? app.perguntasGastos;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _perguntar([String? texto]) async {
    final pergunta = (texto ?? _controller.text).trim();
    if (pergunta.isEmpty || _carregando) return;
    _controller.text = pergunta;
    setState(() {
      _carregando = true;
      _resposta = null;
    });
    try {
      final resposta = await _servico.responder(
        pergunta,
        hoje: widget.hoje,
      );
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _resposta = resposta;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _resposta = const RespostaGastos(
          titulo: 'Não foi possível responder',
          texto: 'Tente novamente em instantes.',
          tipo: TipoRespostaGastos.ajuda,
        );
      });
    }
  }

  Future<void> _escolher(OpcaoEscolha opcao) async {
    final escolha = _resposta?.escolha;
    if (escolha == null || _carregando) return;
    setState(() {
      _carregando = true;
      _resposta = null;
    });
    try {
      final resposta = await _servico.responderEscolha(
        escolha,
        opcao,
        hoje: widget.hoje,
      );
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _resposta = resposta;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _resposta = const RespostaGastos(
          titulo: 'Não foi possível responder',
          texto: 'Tente novamente em instantes.',
          tipo: TipoRespostaGastos.ajuda,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      color: tema.scaffoldBackgroundColor,
      child: FundoAuraTopo(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('Perguntar aos meus gastos'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Text(
                'Pergunte em português sobre seus gastos. As respostas são '
                'calculadas no aparelho, sem internet.',
                style: TextStyle(
                  color: context.corSuave,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                enabled: !_carregando,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _perguntar(),
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Sua pergunta',
                  hintText: 'Ex.: quanto gastei com carro nos últimos 6 meses?',
                  prefixIcon: const Icon(Icons.help_outline_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _carregando ? null : () => _perguntar(),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Perguntar'),
              ),
              const SizedBox(height: 16),
              Text(
                'Exemplos',
                style: TextStyle(
                  color: context.corSuave,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final exemplo in AssistenteGastos.exemplos)
                    ActionChip(
                      label: Text(exemplo),
                      onPressed: _carregando
                          ? null
                          : () {
                              _controller.text = exemplo;
                              _perguntar(exemplo);
                            },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (_carregando)
                const _CardCarregando(texto: 'Buscando resposta…')
              else if (_resposta != null)
                _CardResposta(
                  resposta: _resposta!,
                  aoEscolher: _escolher,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardCarregando extends StatelessWidget {
  const _CardCarregando({required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(texto)),
          ],
        ),
      ),
    );
  }
}

class _CardResposta extends StatelessWidget {
  const _CardResposta({required this.resposta, required this.aoEscolher});
  final RespostaGastos resposta;
  final ValueChanged<OpcaoEscolha> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (resposta.titulo != null) ...[
              Text(
                resposta.titulo!,
                style: Tema.estiloDisplay(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: esquema.onSurface,
                ),
              ),
              const SizedBox(height: 8),
            ],
            SelectableText(
              resposta.texto,
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            if (resposta.opcoes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final opcao in resposta.opcoes)
                    ActionChip(
                      label: Text(opcao.rotulo),
                      onPressed: () => aoEscolher(opcao),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
