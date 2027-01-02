import '../models.dart';
import '../ui/util.dart';
import 'assistente_local.dart';
import 'consulta_sql_gastos.dart';
import 'consultas_gastos.dart';
import 'perguntas_gastos.dart';
import 'repositorio.dart';

enum TipoRespostaGastos { resposta, escolha, ajuda }

sealed class BlocoRespostaGastos {
  const BlocoRespostaGastos();
}

class TextoRespostaGastos extends BlocoRespostaGastos {
  const TextoRespostaGastos(this.texto);
  final String texto;
}

class TabelaRespostaGastos extends BlocoRespostaGastos {
  const TabelaRespostaGastos({
    required this.colunas,
    required this.linhas,
    this.direita = const [],
    this.pesos = const [],
  });

  final List<String> colunas;
  final List<List<String>> linhas;

  /// Índices das colunas alinhadas à direita (valores numéricos).
  final List<int> direita;

  /// Proporção opcional da largura de cada coluna (vazio = todas iguais).
  final List<int> pesos;
}

class RespostaGastos {
  const RespostaGastos({
    this.titulo,
    required this.texto,
    this.tipo = TipoRespostaGastos.resposta,
    this.escolha,
    this.opcoes = const [],
    this.usouIaLocal = false,
    this.blocos = const [],
  });

  final String? titulo;
  final String texto;
  final TipoRespostaGastos tipo;
  final EscolhaGastos? escolha;
  final List<OpcaoEscolha> opcoes;

  /// True quando a pergunta foi interpretada pela IA local (os números e o
  /// texto continuam vindo das consultas determinísticas).
  final bool usouIaLocal;

  /// Versão estruturada para a UI (textos e tabelas). Quando vazio, a UI
  /// mostra [texto].
  final List<BlocoRespostaGastos> blocos;

  RespostaGastos comIaLocal() => RespostaGastos(
    titulo: titulo,
    texto: texto,
    tipo: tipo,
    escolha: escolha,
    opcoes: opcoes,
    usouIaLocal: true,
    blocos: blocos,
  );
}

/// Responde perguntas em pt-BR sobre os gastos: interpreta a pergunta de forma
/// determinística, consulta os números reais (somente leitura) e monta o texto.
/// Se o modelo local estiver pronto e o determinístico não reconhecer a frase,
/// usa a IA local para gerar uma consulta SQL somente leitura sobre as tabelas
/// financeiras e resume o resultado.
class AssistenteGastos {
  AssistenteGastos(this._repo, this._assistente)
    : _consultas = ConsultasGastos(_repo);

  static const exemplos = [
    'Quanto gastei com Carro nos últimos 6 meses?',
    'Qual minha maior parcela hoje?',
    'Quantos meses sem gastar no cartão para a fatura ficar em até R\$ 1.000?',
    'Como foi meu mês?',
    'Comparar novembro e dezembro',
  ];

  final Repositorio _repo;
  final AssistenteLocal _assistente;
  final ConsultasGastos _consultas;

  Future<RespostaGastos> responder(
    String pergunta, {
    DateTime? hoje,
    void Function()? aoUsarIa,
  }) async {
    final texto = pergunta.trim();
    if (texto.isEmpty) return _ajuda();
    final agora = hoje ?? DateTime.now();
    final categorias = await _repo.listarTodasCategorias();
    final cartoes = await _repo.listarCartoes();
    final interpretacao = interpretarPerguntaGastos(
      texto,
      categorias: categorias,
      cartoes: cartoes,
      hoje: agora,
    );
    final iaPronta = _assistente.iaAvancadaPronta;
    if (_usarDeterministico(interpretacao, texto, iaPronta)) {
      return _paraResposta(interpretacao, categorias, cartoes, agora);
    }

    aoUsarIa?.call();
    final mensagemOriginal = switch (interpretacao) {
      InterpretacaoNaoReconhecida(:final mensagem) => mensagem,
      InterpretacaoPrecisaEscolher(:final escolha) => escolha.mensagem,
      InterpretacaoReconhecida() => null,
    };
    return _responderComIa(texto, mensagemOriginal, agora);
  }

  bool _usarDeterministico(
    InterpretacaoPergunta interpretacao,
    String texto,
    bool iaPronta,
  ) {
    if (!iaPronta) return true;
    switch (interpretacao) {
      case InterpretacaoNaoReconhecida():
        return false;
      case InterpretacaoPrecisaEscolher(:final escolha):
        // Simulação de fatura usa projeção de fixos que o SQL não reproduz;
        // nas demais, a IA consulta o banco em vez de pedir categoria.
        return escolha.pendente.intencao == IntencaoGastos.simularFatura;
      case InterpretacaoReconhecida(:final pergunta):
        if (pergunta.intencao == IntencaoGastos.simularFatura) return true;
        if (pergunta.intencao == IntencaoGastos.gastoCategoriaPeriodo) {
          if (pergunta.categoriaId == null && !pergunta.semCategoria) {
            return false;
          }
          return !_temQualificadorIgnorado(texto);
        }
        if (pergunta.intencao == IntencaoGastos.maiorParcela) {
          return !RegExp(
            r'\b(cartao|cartoes|conta|contas|categoria|categorias|descricao|estabelecimento)\b',
          ).hasMatch(normalizarTextoGastos(texto));
        }
        return true;
    }
  }

  bool _temQualificadorIgnorado(String texto) {
    final norm = normalizarTextoGastos(texto);
    final anos = RegExp(r'\b(?:19|20)\d{2}\b').allMatches(norm).length;
    if (anos > 1) return true;
    return RegExp(
      r'\b(cartao|cartoes|conta|contas|receita|receitas|recebi|ganhei|salario|'
      r'ano passado|ano retrasado|este ano|esse ano|neste ano|nesse ano|'
      r'semestre|trimestre|semana|semanas|dia|dias|hoje|ontem|anteontem|desde|'
      r'entre|ate|acumulado|fixos?|fixas?|parcelad[oa]s?|parcelas?|pendentes?|'
      r'confirmad[oa]s?|descricao|estabelecimento|mes passado|mes que vem|'
      r'proximo mes|esse mes|este mes)\b',
    ).hasMatch(norm);
  }

  Future<RespostaGastos> _responderComIa(
    String pergunta,
    String? mensagemOriginal,
    DateTime hoje,
  ) async {
    String? correcao;
    for (var tentativa = 0; tentativa < 2; tentativa++) {
      final sqlBruto = await _assistente.gerarSqlGastos(
        pergunta: pergunta,
        hoje: hoje,
        correcao: correcao,
      );
      if (sqlBruto == null) return _ajuda(mensagem: mensagemOriginal);
      final sql = extrairSqlGastos(sqlBruto);
      if (sql == null) return _ajuda(mensagem: mensagemOriginal);
      try {
        final resultado = await executarSqlLeituraGastos(_repo.db, sql);
        return _respostaComResultadoSql(pergunta, resultado, hoje);
      } on SqlGastosInvalido catch (e) {
        if (tentativa == 1) {
          return _ajuda(
            mensagem:
                'Não consegui montar uma consulta válida para essa pergunta.',
          );
        }
        correcao =
            'a consulta foi recusada (${e.mensagem}). Use apenas um SELECT '
            'válido nas tabelas financeiras.';
      } catch (e) {
        if (tentativa == 1) {
          return _ajuda(
            mensagem: 'Não consegui consultar seus dados para essa pergunta.',
          );
        }
        final erro = '$e';
        correcao =
            'o SQLite retornou erro: '
            '${erro.length > 300 ? erro.substring(0, 300) : erro}. '
            'Corrija a consulta.';
      }
    }
    return _ajuda(mensagem: mensagemOriginal);
  }

  Future<RespostaGastos> _respostaComResultadoSql(
    String pergunta,
    ResultadoConsultaGastos resultado,
    DateTime hoje,
  ) async {
    if (resultado.vazio) {
      return const RespostaGastos(
        titulo: 'Resposta',
        texto: 'Não encontrei dados para responder a essa pergunta.',
        usouIaLocal: true,
      );
    }

    final resumoBruto = await _assistente.responderComResultadoGastos(
      pergunta: pergunta,
      hoje: hoje,
      resultado: resultado,
    );
    final resumo = resumoBruto == null
        ? null
        : _formatarDatasIsoNoResumo(resumoBruto);
    final blocos = <BlocoRespostaGastos>[];
    if (resumo != null) blocos.add(TextoRespostaGastos(resumo));
    final mostrarTabela =
        resumo == null ||
        resultado.colunas.length > 1 ||
        resultado.linhas.length > 1;
    if (mostrarTabela) {
      if (resumo == null) {
        blocos.add(
          const TextoRespostaGastos(
            'Encontrei estes dados para a sua pergunta:',
          ),
        );
      }
      if (resultado.truncado) {
        blocos.add(
          TextoRespostaGastos(
            'Mostrando as primeiras ${resultado.linhas.length} de '
            '${resultado.totalLinhas} linhas:',
          ),
        );
      }
      blocos.add(_tabelaDoResultado(resultado));
    }
    return RespostaGastos(
      titulo: 'Resposta',
      texto: resumo ?? 'Encontrei estes dados para a sua pergunta.',
      blocos: blocos,
      usouIaLocal: true,
    );
  }

  TabelaRespostaGastos _tabelaDoResultado(ResultadoConsultaGastos resultado) {
    final direita = <int>[];
    for (var c = 0; c < resultado.colunas.length; c++) {
      var temNumero = false;
      var todasNumericas = true;
      for (final linha in resultado.linhas) {
        final v = linha[c];
        if (v == null) continue;
        if (v is num) {
          temNumero = true;
        } else {
          todasNumericas = false;
        }
      }
      if (temNumero && todasNumericas) direita.add(c);
    }
    return TabelaRespostaGastos(
      colunas: [
        for (var i = 0; i < resultado.colunas.length; i++)
          _tituloColuna(resultado.colunas[i], i),
      ],
      linhas: [
        for (final linha in resultado.linhas)
          [
            for (var c = 0; c < resultado.colunas.length; c++)
              formatarCelulaGastos(resultado.colunas[c], linha[c]),
          ],
      ],
      direita: direita,
    );
  }

  String _tituloColuna(String coluna, int indice) {
    var nome = coluna.trim();
    if (RegExp(r'[()]').hasMatch(nome)) {
      return 'Resultado ${indice + 1}';
    }
    if (nome.contains('.')) nome = nome.split('.').last;
    nome = nome.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    nome = nome
        .replaceAll(RegExp(r'\s+centavos$', caseSensitive: false), '')
        .trim();
    if (nome.isEmpty) return 'Coluna ${indice + 1}';
    return '${nome[0].toUpperCase()}${nome.substring(1)}';
  }

  String _formatarDatasIsoNoResumo(String texto) => texto.replaceAllMapped(
    RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b'),
    (m) => '${m.group(3)}/${m.group(2)}/${m.group(1)}',
  );

  Future<RespostaGastos> responderEscolha(
    EscolhaGastos escolha,
    OpcaoEscolha opcao, {
    DateTime? hoje,
  }) async {
    final agora = hoje ?? DateTime.now();
    final categorias = await _repo.listarTodasCategorias();
    final cartoes = await _repo.listarCartoes();
    final pergunta = aplicarEscolhaGastos(escolha, opcao);
    return _executar(pergunta, categorias, cartoes, agora);
  }

  Future<RespostaGastos> _paraResposta(
    InterpretacaoPergunta interpretacao,
    List<Categoria> categorias,
    List<Cartao> cartoes,
    DateTime hoje, {
    bool usouIaLocal = false,
  }) async {
    switch (interpretacao) {
      case InterpretacaoReconhecida(:final pergunta):
        return _executar(
          pergunta,
          categorias,
          cartoes,
          hoje,
          usouIaLocal: usouIaLocal,
        );
      case InterpretacaoPrecisaEscolher(:final escolha, :final opcoes):
        final opcoesFinais = opcoes.isNotEmpty
            ? opcoes
            : (escolha.campo == CampoEscolha.categoria
                  ? await _sugestoesCategoria(escolha.pendente, categorias, hoje)
                  : _opcoesCartao(cartoes));
        if (opcoesFinais.isEmpty) return _ajuda(mensagem: escolha.mensagem);
        final resposta = RespostaGastos(
          titulo: escolha.campo == CampoEscolha.categoria
              ? 'Escolha a categoria'
              : 'Escolha o cartão',
          texto: escolha.mensagem ?? 'Escolha uma das opções:',
          tipo: TipoRespostaGastos.escolha,
          escolha: escolha,
          opcoes: opcoesFinais,
        );
        return usouIaLocal ? resposta.comIaLocal() : resposta;
      case InterpretacaoNaoReconhecida(:final mensagem):
        return _ajuda(mensagem: mensagem);
    }
  }

  Future<RespostaGastos> _executar(
    PerguntaGastos pergunta,
    List<Categoria> categorias,
    List<Cartao> cartoes,
    DateTime hoje, {
    bool usouIaLocal = false,
  }) async {
    late final RespostaGastos resposta;
    switch (pergunta.intencao) {
      case IntencaoGastos.gastoCategoriaPeriodo:
        resposta = await _executarGastoCategoria(pergunta, categorias, hoje);
      case IntencaoGastos.maiorParcela:
        resposta = await _executarMaiorParcela(hoje);
      case IntencaoGastos.simularFatura:
        resposta = await _executarSimularFatura(pergunta, cartoes, hoje);
      case IntencaoGastos.compararMeses:
        resposta = await _executarCompararMeses(pergunta);
      case IntencaoGastos.resumoMes:
        resposta = await _executarResumoMes(pergunta, hoje);
    }
    return usouIaLocal ? resposta.comIaLocal() : resposta;
  }

  Future<RespostaGastos> _executarGastoCategoria(
    PerguntaGastos pergunta,
    List<Categoria> categorias,
    DateTime hoje,
  ) async {
    if (!pergunta.semCategoria) {
      final id = pergunta.categoriaId;
      final existe = id != null && categorias.any((c) => c.id == id);
      if (!existe) return _ajuda(mensagem: 'Escolha uma categoria de despesa.');
    }
    final meses = pergunta.meses;
    late DateTime mesInicial;
    late DateTime mesFinal;
    if (meses != null) {
      if (meses < 1 || meses > 24) {
        return _ajuda(mensagem: 'Posso analisar períodos de 1 a 24 meses.');
      }
      final periodo = periodoMesesAte(hoje, meses);
      mesInicial = periodo.$1;
      mesFinal = periodo.$2;
    } else if (pergunta.ano != null) {
      final ano = pergunta.ano!;
      if (ano < 1900 || ano > 2100) {
        return _ajuda(mensagem: 'Informe um ano válido.');
      }
      mesInicial = DateTime(ano, 1, 1);
      mesFinal = DateTime(ano, 12, 1);
    } else {
      final base = pergunta.mes ?? DateTime(hoje.year, hoje.month, 1);
      mesInicial = DateTime(base.year, base.month, 1);
      mesFinal = mesInicial;
    }
    final gasto = await _consultas.gastoPorCategoria(
      categoriaId: pergunta.semCategoria ? null : pergunta.categoriaId,
      mesInicial: mesInicial,
      mesFinal: mesFinal,
    );
    final texto = _textoGastoCategoria(gasto, mesInicial, mesFinal, meses);
    final partes = texto.split('\n\n');
    return RespostaGastos(
      titulo: 'Gastos com ${gasto.nomeCategoria}',
      texto: texto,
      blocos: [
        TextoRespostaGastos(partes.first),
        if (partes.length > 1)
          TabelaRespostaGastos(
            colunas: const ['Mês', 'Valor'],
            linhas: [
              for (final m in gasto.meses.where((m) => m.valor > 0))
                [_mesCurto(m.mes), formatarMoeda(m.valor)],
            ],
            direita: const [1],
          ),
      ],
    );
  }

  Future<RespostaGastos> _executarMaiorParcela(DateTime hoje) async {
    final parcela = await _consultas.maiorParcelaNoMes(hoje);
    final mes = _mesAno(DateTime(hoje.year, hoje.month, 1));
    if (parcela == null) {
      return RespostaGastos(
        titulo: 'Maior parcela de $mes',
        texto: 'Nenhuma parcela ativa em $mes.',
      );
    }
    final l = parcela.lancamento;
    final descricao = l.descricao.trim().isEmpty
        ? 'Sem descrição'
        : l.descricao.trim();
    final numero = l.numeroParcela ?? '${l.parcela}/${l.parcelas}';
    final origem = parcela.origemNome == null
        ? ''
        : (parcela.noCartao
              ? ' no cartão ${parcela.origemNome}'
              : ' na conta ${parcela.origemNome}');
    final restantes = switch (parcela.restantes) {
      0 => 'Esta é a última parcela.',
      1 => 'Resta 1 parcela depois desta.',
      _ => 'Restam ${parcela.restantes} parcelas depois desta.',
    };
    return RespostaGastos(
      titulo: 'Maior parcela de $mes',
      texto:
          'A maior parcela de $mes é $descricao ($numero): '
          '${formatarMoeda(l.valor)}$origem.\n\n$restantes',
    );
  }

  Future<RespostaGastos> _executarSimularFatura(
    PerguntaGastos pergunta,
    List<Cartao> cartoes,
    DateTime hoje,
  ) async {
    final alvo = pergunta.valorAlvoCentavos;
    if (alvo == null || alvo <= 0) {
      return _ajuda(
        mensagem:
            'Informe o valor da fatura que você quer atingir, ex.: R\$ 1.000.',
      );
    }
    final projecao = await _consultas.simularFatura(
      valorAlvoCentavos: alvo,
      cartaoId: pergunta.cartaoId,
      hoje: hoje,
    );
    String? nomeCartao;
    if (pergunta.cartaoId != null) {
      for (final c in cartoes) {
        if (c.id == pergunta.cartaoId) {
          nomeCartao = c.nome;
          break;
        }
      }
    }
    return RespostaGastos(
      titulo: 'Simulação de fatura',
      texto: _textoSimulacaoFatura(projecao, nomeCartao),
    );
  }

  Future<RespostaGastos> _executarCompararMeses(PerguntaGastos pergunta) async {
    final a = pergunta.mesA;
    final b = pergunta.mesB;
    if (a == null || b == null) {
      return _ajuda(
        mensagem: 'Informe dois meses para comparar, ex.: novembro e dezembro.',
      );
    }
    final mesA = DateTime(a.year, a.month, 1);
    final mesB = DateTime(b.year, b.month, 1);
    final titulo =
        'Comparação: ${_mesAnoCapitalizado(mesA)} x ${_mesAnoCapitalizado(mesB)}';
    if (mesA.year == mesB.year && mesA.month == mesB.month) {
      return RespostaGastos(
        titulo: titulo,
        texto:
            'Os dois meses são iguais (${_mesAno(mesA)}). '
            'Informe dois meses diferentes para comparar.',
      );
    }
    final comp = await _consultas.compararMeses(mesA: mesA, mesB: mesB);
    return RespostaGastos(
      titulo:
          'Comparação: ${_mesAnoCapitalizado(comp.mesA)} x ${_mesAnoCapitalizado(comp.mesB)}',
      texto: _textoComparacao(comp),
      blocos: comp.semDados ? const [] : _blocosComparacao(comp),
    );
  }

  List<BlocoRespostaGastos> _blocosComparacao(ComparacaoMeses comp) {
    final blocos = <BlocoRespostaGastos>[
      TabelaRespostaGastos(
        colunas: ['', _mesCurto(comp.mesA), _mesCurto(comp.mesB)],
        linhas: [
          [
            'Receitas',
            formatarMoeda(comp.receitasA),
            formatarMoeda(comp.receitasB),
          ],
          [
            'Despesas',
            formatarMoeda(comp.despesasA),
            formatarMoeda(comp.despesasB),
          ],
          ['Saldo', formatarMoeda(comp.saldoA), formatarMoeda(comp.saldoB)],
        ],
        direita: const [1, 2],
      ),
    ];
    if (comp.diferencas.isEmpty) {
      blocos.add(
        const TextoRespostaGastos(
          'As despesas por categoria ficaram iguais entre os meses.',
        ),
      );
      return blocos;
    }
    blocos
      ..add(const TextoRespostaGastos('Maiores diferenças nas despesas:'))
      ..add(
        TabelaRespostaGastos(
          colunas: const ['Categoria', 'Antes', 'Depois', 'Δ'],
          linhas: [
            for (final d in comp.diferencas)
              [
                d.nome,
                formatarMoeda(d.valorA),
                formatarMoeda(d.valorB),
                '${_deltaTexto(d.diferenca)}\n${_variacaoTexto(d)}',
              ],
          ],
          direita: const [1, 2, 3],
          pesos: const [16, 12, 12, 12],
        ),
      );
    return blocos;
  }

  Future<RespostaGastos> _executarResumoMes(
    PerguntaGastos pergunta,
    DateTime hoje,
  ) async {
    final base = pergunta.mes ?? DateTime(hoje.year, hoje.month, 1);
    final mes = DateTime(base.year, base.month, 1);
    final rel = await _consultas.resumoMes(mes.year, mes.month);
    return RespostaGastos(
      titulo: 'Resumo de ${_mesAno(mes)}',
      texto: resumoMensalDeterministico(rel, ano: mes.year, mes: mes.month),
    );
  }

  Future<List<OpcaoEscolha>> _sugestoesCategoria(
    PerguntaGastos pendente,
    List<Categoria> categorias,
    DateTime hoje,
  ) async {
    late DateTime mesInicial;
    late DateTime mesFinal;
    final meses = pendente.meses;
    if (meses != null && meses >= 1 && meses <= 24) {
      final periodo = periodoMesesAte(hoje, meses);
      mesInicial = periodo.$1;
      mesFinal = periodo.$2;
    } else if (pendente.ano != null) {
      final ano = pendente.ano!;
      mesInicial = DateTime(ano, 1, 1);
      mesFinal = DateTime(ano, 12, 1);
    } else {
      final base = pendente.mes ?? DateTime(hoje.year, hoje.month, 1);
      mesInicial = DateTime(base.year, base.month, 1);
      mesFinal = mesInicial;
    }
    final gastos = await _consultas.gastosPorCategoriaPaiNoPeriodo(
      mesInicial: mesInicial,
      mesFinal: mesFinal,
    );
    final ativas = categorias
        .where(
          (c) =>
              c.tipo == TipoCategoria.despesa &&
              c.paiId == null &&
              !c.arquivada &&
              c.id != null,
        )
        .toList();
    ativas.sort((a, b) {
      final porValor = (gastos[b.id] ?? 0).compareTo(gastos[a.id] ?? 0);
      if (porValor != 0) return porValor;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });
    final opcoes = [
      for (final c in ativas.take(5)) OpcaoEscolha(id: c.id, rotulo: c.nome),
    ];
    if ((gastos[0] ?? 0) > 0) {
      opcoes.add(
        const OpcaoEscolha(
          id: null,
          rotulo: 'Sem categoria',
          semCategoria: true,
        ),
      );
    }
    return opcoes;
  }

  List<OpcaoEscolha> _opcoesCartao(List<Cartao> cartoes) => [
    for (final c in cartoes)
      if (c.id != null) OpcaoEscolha(id: c.id, rotulo: c.nome),
    const OpcaoEscolha(id: null, rotulo: 'Todos os cartões'),
  ];

  String _mesAno(DateTime m) =>
      '${nomeMes(m.month).toLowerCase()} de ${m.year}';

  String _mesAnoCapitalizado(DateTime m) =>
      '${nomeMes(m.month)} de ${m.year}';

  String _mesCurto(DateTime m) =>
      '${nomeMes(m.month).substring(0, 3)}/${m.year}';

  String _textoGastoCategoria(
    GastoCategoriaPeriodo gasto,
    DateTime mesInicial,
    DateTime mesFinal,
    int? meses,
  ) {
    final mesmoMes =
        mesInicial.year == mesFinal.year &&
        mesInicial.month == mesFinal.month;
    final anoInteiro =
        mesInicial.year == mesFinal.year &&
        mesInicial.month == 1 &&
        mesFinal.month == 12;
    final periodo = mesmoMes
        ? 'em ${_mesAno(mesFinal)}'
        : (meses != null
              ? 'nos últimos $meses ${meses == 1 ? 'mês' : 'meses'} '
                    '(${_mesAno(mesInicial)} a ${_mesAno(mesFinal)})'
              : (anoInteiro
                    ? 'em ${mesInicial.year}'
                    : 'de ${_mesAno(mesInicial)} a ${_mesAno(mesFinal)}'));
    if (gasto.total == 0) {
      return 'Não encontrei gastos com ${gasto.nomeCategoria} $periodo.';
    }
    final cabecalho = mesmoMes
        ? 'Em ${_mesAno(mesInicial)} você gastou '
              '${formatarMoeda(gasto.total)} com ${gasto.nomeCategoria}.'
        : (anoInteiro
              ? 'Em ${mesInicial.year} você gastou '
                    '${formatarMoeda(gasto.total)} com ${gasto.nomeCategoria}.'
              : 'Você gastou ${formatarMoeda(gasto.total)} com '
                    '${gasto.nomeCategoria} $periodo.');
    final quebra = gasto.meses
        .where((m) => m.valor > 0)
        .map((m) => '• ${_mesCurto(m.mes)}: ${formatarMoeda(m.valor)}')
        .join('\n');
    return quebra.isEmpty ? cabecalho : '$cabecalho\n\n$quebra';
  }

  String _textoSimulacaoFatura(ProjecaoFatura projecao, String? nomeCartao) {
    final alvo = formatarMoeda(projecao.valorAlvoCentavos);
    final escopo = nomeCartao == null
        ? 'a soma de todos os cartões'
        : 'o cartão $nomeCartao';
    const regra =
        'A projeção considera só parcelas e despesas fixas já cadastradas, '
        'sem novas compras.';
    switch (projecao.resultado) {
      case ResultadoSimulacaoFatura.semDados:
        if (nomeCartao != null) {
          return 'Não há lançamentos no cartão $nomeCartao para simular a fatura.';
        }
        return 'Não há faturas de cartão para simular.';
      case ResultadoSimulacaoFatura.jaAbaixo:
        final atual = projecao.meses.first;
        return 'A fatura projetada já está em até $alvo hoje '
            '(${_mesAno(atual.mes)}: ${formatarMoeda(atual.total)}) e continua '
            'assim nos próximos ${ProjecaoFatura.horizonteMeses} meses, '
            'considerando $escopo.\n\n$regra';
      case ResultadoSimulacaoFatura.atingeEmMeses:
        final m = projecao.mesesNecessarios!;
        final alvoMes = projecao.meses[m];
        final atual = projecao.meses.first;
        final prazo = m == 1 ? 'Será 1 mês' : 'Serão $m meses';
        return '$prazo sem novos gastos no cartão para a fatura ficar em até $alvo.\n\n'
            'Hoje (${_mesAno(atual.mes)}) a fatura projetada é '
            '${formatarMoeda(atual.total)}. Em ${_mesAno(alvoMes.mes)} ela fica '
            'em ${formatarMoeda(alvoMes.total)}, considerando $escopo.\n\n$regra';
      case ResultadoSimulacaoFatura.naoAtinge:
        final cabecalho =
            'Mesmo sem novos gastos, a fatura projetada não fica em até $alvo '
            'nos próximos ${ProjecaoFatura.horizonteMeses} meses, considerando $escopo.';
        final detalhe =
            projecao.fixosCartaoUltimoMes > projecao.valorAlvoCentavos
            ? 'Há recorrências fixas no cartão somando '
                  '${formatarMoeda(projecao.fixosCartaoUltimoMes)} por mês; '
                  'enquanto elas existirem, a fatura não cai abaixo desse valor.'
            : 'A menor projeção do período é '
                  '${formatarMoeda(projecao.menorProjecao)}.';
        return '$cabecalho\n\n$detalhe\n\n$regra';
    }
  }

  String _textoComparacao(ComparacaoMeses comp) {
    if (comp.semDados) {
      return 'Não há lançamentos em ${_mesAno(comp.mesA)} nem em '
          '${_mesAno(comp.mesB)}.';
    }
    final linhas = <String>[
      '${_mesAnoCapitalizado(comp.mesA)} → ${_mesAnoCapitalizado(comp.mesB)}',
      'Receitas: ${formatarMoeda(comp.receitasA)} → ${formatarMoeda(comp.receitasB)}',
      'Despesas: ${formatarMoeda(comp.despesasA)} → ${formatarMoeda(comp.despesasB)}',
      'Saldo: ${formatarMoeda(comp.saldoA)} → ${formatarMoeda(comp.saldoB)}',
    ];
    if (comp.diferencas.isEmpty) {
      linhas
        ..add('')
        ..add('As despesas por categoria ficaram iguais entre os meses.');
      return linhas.join('\n');
    }
    linhas
      ..add('')
      ..add('Maiores diferenças nas despesas:');
    for (final d in comp.diferencas) {
      linhas.add(
        '• ${d.nome}: ${formatarMoeda(d.valorA)} → ${formatarMoeda(d.valorB)} '
        '(${_deltaTexto(d.diferenca)}, ${_variacaoTexto(d)})',
      );
    }
    return linhas.join('\n');
  }

  String _deltaTexto(int diferenca) => diferenca >= 0
      ? '+${formatarMoeda(diferenca)}'
      : '-${formatarMoeda(diferenca.abs())}';

  String _variacaoTexto(DiferencaCategoriaMeses d) => switch (d.variacao) {
    VariacaoDiferencaMeses.novo => 'novo',
    VariacaoDiferencaMeses.sumiu => 'sumiu',
    VariacaoDiferencaMeses.percentual =>
      '${d.percentual >= 0 ? '+' : ''}${d.percentual.toStringAsFixed(0)}%',
  };

  RespostaGastos _ajuda({String? mensagem}) {
    final lista = exemplos.map((e) => '• $e').join('\n');
    final exemplosTexto = 'Posso responder perguntas como:\n$lista';
    final temMensagem = mensagem != null && mensagem.trim().isNotEmpty;
    return RespostaGastos(
      titulo: temMensagem
          ? 'Não entendi a pergunta'
          : 'Pergunte sobre seus gastos',
      texto: temMensagem ? '${mensagem.trim()}\n\n$exemplosTexto' : exemplosTexto,
      tipo: TipoRespostaGastos.ajuda,
    );
  }
}
