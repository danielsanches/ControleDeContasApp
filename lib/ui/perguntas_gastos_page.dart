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
  bool _usandoIa = false;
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
    FocusScope.of(context).unfocus();
    _controller.text = pergunta;
    setState(() {
      _carregando = true;
      _usandoIa = false;
      _resposta = null;
    });
    try {
      final resposta = await _servico.responder(
        pergunta,
        hoje: widget.hoje,
        aoUsarIa: () {
          if (!mounted) return;
          setState(() => _usandoIa = true);
        },
      );
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _usandoIa = false;
        _resposta = resposta;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _usandoIa = false;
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
      _usandoIa = false;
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_carregando,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _perguntar(),
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Sua pergunta',
                        hintText: 'Digite sua pergunta',
                        prefixIcon: const Icon(Icons.help_outline_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _carregando ? null : () => _perguntar(),
                    tooltip: 'Perguntar',
                    style: IconButton.styleFrom(
                      backgroundColor: tema.colorScheme.primary,
                      foregroundColor: tema.colorScheme.onPrimary,
                      disabledBackgroundColor: tema.colorScheme.primary
                          .withValues(alpha: 0.4),
                      disabledForegroundColor: tema.colorScheme.onPrimary
                          .withValues(alpha: 0.7),
                      minimumSize: const Size(56, 56),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_carregando)
                _CardCarregando(
                  texto: _usandoIa
                      ? 'Consultando seus gastos com IA local…'
                      : 'Buscando resposta…',
                  aviso: _usandoIa
                      ? 'A primeira pergunta com IA local pode levar até cerca de 1 minuto (carga do modelo); depois costuma ser mais rápida.'
                      : null,
                )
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
  const _CardCarregando({required this.texto, this.aviso});
  final String texto;
  final String? aviso;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(texto),
                  if (aviso != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      aviso!,
                      style: TextStyle(
                        color: context.corSuave,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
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
            if (resposta.blocos.isEmpty)
              SelectableText(
                resposta.texto,
                style: const TextStyle(fontSize: 14, height: 1.4),
              )
            else
              for (var i = 0; i < resposta.blocos.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                switch (resposta.blocos[i]) {
                  TextoRespostaGastos(:final texto) => SelectableText(
                    texto,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                  TabelaRespostaGastos tabela => _TabelaResposta(
                    tabela: tabela,
                  ),
                },
              ],
            if (resposta.usouIaLocal) ...[
              const SizedBox(height: 10),
              Text(
                'Interpretação feita com IA local; os valores foram calculados '
                'dos seus lançamentos.',
                style: TextStyle(
                  color: context.corSuave,
                  fontSize: 11.5,
                  height: 1.3,
                ),
              ),
            ],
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

class _TabelaResposta extends StatelessWidget {
  const _TabelaResposta({required this.tabela});
  final TabelaRespostaGastos tabela;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final divisor = esquema.outlineVariant.withValues(alpha: 0.55);
    Widget celula(
      String texto, {
      required bool cabecalho,
      required bool direita,
    }) {
      final conteudo = Text(
        texto,
        textAlign: direita ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontSize: cabecalho ? 11.5 : 12.5,
          height: 1.25,
          fontWeight: cabecalho ? FontWeight.w700 : FontWeight.w500,
          color: cabecalho ? context.corSuave : esquema.onSurface,
          fontFeatures: Tema.numerosTabulares,
        ),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: direita
            ? Align(
                alignment: Alignment.centerRight,
                child: FittedBox(fit: BoxFit.scaleDown, child: conteudo),
              )
            : conteudo,
      );
    }

    final colunas = tabela.colunas.length;
    final pesos = tabela.pesos.length == colunas
        ? tabela.pesos
        : List<int>.filled(colunas, 1);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Table(
        columnWidths: {
          for (var i = 0; i < colunas; i++)
            i: FlexColumnWidth(pesos[i].toDouble()),
        },
        border: TableBorder(horizontalInside: BorderSide(color: divisor)),
        children: [
          TableRow(
            decoration: BoxDecoration(
              color: esquema.primary.withValues(alpha: 0.08),
            ),
            children: [
              for (var i = 0; i < tabela.colunas.length; i++)
                celula(
                  tabela.colunas[i],
                  cabecalho: true,
                  direita: tabela.direita.contains(i),
                ),
            ],
          ),
          for (final linha in tabela.linhas)
            TableRow(
              children: [
                for (var i = 0; i < linha.length; i++)
                  celula(
                    linha[i],
                    cabecalho: false,
                    direita: tabela.direita.contains(i),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
