import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models.dart';
import '../ui/util.dart';
import 'capacidade_dispositivo.dart';
import 'consulta_sql_gastos.dart';
import 'leitor_comprovante.dart';
import 'leitor_comprovante_plataforma.dart';
import 'motor_ia_local.dart';
import 'motor_ia_plataforma.dart';
import 'repositorio.dart';

/// Campos extraídos de uma frase curta digitada pelo usuário (nunca salvo sem confirmação).
class RascunhoLancamento {
  const RascunhoLancamento({
    required this.tipo,
    this.descricao,
    this.valorCentavos,
    this.data,
    this.categoriaId,
    this.origemChave,
    this.parcelas,
    this.fixa = false,
  });

  final TipoLancamento tipo;
  final String? descricao;
  final int? valorCentavos;
  final DateTime? data;
  final int? categoriaId;
  final String? origemChave;
  final int? parcelas;
  final bool fixa;

  bool get temAlgoUtil =>
      (descricao != null && descricao!.isNotEmpty) ||
      (valorCentavos != null && valorCentavos! > 0) ||
      categoriaId != null ||
      origemChave != null;
}

/// Sugestão silenciosa baseada no histórico de lançamentos do próprio SQLite.
class SugestaoHistorico {
  const SugestaoHistorico({
    this.categoriaId,
    this.categoriaNome,
    this.origemChave,
    this.origemNome,
  });

  final int? categoriaId;
  final String? categoriaNome;
  final String? origemChave;
  final String? origemNome;

  String get rotulo {
    final partes = [?categoriaNome, ?origemNome];
    return partes.join(' • ');
  }
}

enum TomDica { positivo, neutro, atencao }

/// Card único, discreto e amigável de acompanhamento do mês.
class DicaMensal {
  const DicaMensal({
    required this.titulo,
    required this.mensagem,
    required this.tom,
  });

  final String titulo;
  final String mensagem;
  final TomDica tom;
}

/// Resultado da explicação amigável do mês na tela de Relatórios.
class ExplicacaoMensal {
  const ExplicacaoMensal({required this.texto, required this.usouIaLocal});

  final String texto;
  final bool usouIaLocal;
}

/// Sugestão de categoria ou subcategoria nova pronta para ser criada em 1 toque.
class SugestaoCategoria {
  const SugestaoCategoria({
    required this.nome,
    required this.tipo,
    required this.icone,
    required this.cor,
    required this.motivo,
    this.paiId,
    this.paiNome,
  });

  final String nome;
  final TipoCategoria tipo;
  final String icone;
  final String cor;
  final String motivo;
  final int? paiId;
  final String? paiNome;
}

/// Resultado da análise de categorias (explicação + sugestões principais e subcategorias).
class AnaliseCategorias {
  const AnaliseCategorias({
    required this.explicacao,
    required this.sugestoes,
    this.sugestoesSubcategorias = const [],
    required this.usouIaLocal,
  });

  final String explicacao;
  final List<SugestaoCategoria> sugestoes;
  final List<SugestaoCategoria> sugestoesSubcategorias;
  final bool usouIaLocal;
}

enum ModalidadePagamentoCupom { aVista, creditoAVista, parcelado, indefinido }

/// Resultado da leitura de um cupom fiscal ou comprovante via OCR offline.
class ResultadoComprovante {
  const ResultadoComprovante({
    required this.rascunho,
    required this.modalidade,
    required this.resumoPagamento,
  });

  final RascunhoLancamento rascunho;
  final ModalidadePagamentoCupom modalidade;
  final String resumoPagamento;
}

/// Resumo determinístico do mês (também usado como fallback na explicação com
/// IA e na pergunta "Como foi meu mês?").
String resumoMensalDeterministico(
  Relatorio rel, {
  required int ano,
  required int mes,
}) {
  final mesNome = '${nomeMes(mes)} de $ano';
  if (rel.totalReceitas == 0 && rel.totalDespesas == 0) {
    return 'Ainda não há receitas nem despesas registradas em $mesNome. '
        'Assim que você adicionar seus primeiros lançamentos, mostro o resumo aqui.';
  }

  final top3 = rel.despesas.take(3).toList();
  final linhas = <String>[];
  if (rel.saldoLiquido >= 0) {
    linhas.add(
      '• Em $mesNome você somou ${formatarMoeda(rel.totalReceitas)} em receitas e '
      '${formatarMoeda(rel.totalDespesas)} em despesas, fechando com saldo positivo de ${formatarMoeda(rel.saldoLiquido)}.',
    );
  } else {
    linhas.add(
      '• Em $mesNome as despesas (${formatarMoeda(rel.totalDespesas)}) ficaram '
      '${formatarMoeda(rel.saldoLiquido.abs())} acima das receitas (${formatarMoeda(rel.totalReceitas)}).',
    );
  }
  if (top3.isNotEmpty) {
    final maior = top3.first;
    linhas.add(
      '• Seu maior foco de gasto foi ${maior.nome} (${formatarMoeda(maior.valor)}, '
      '${maior.percentual.toStringAsFixed(0)}% das despesas).',
    );
    if (top3.length > 1) {
      final demais = top3.skip(1).map((c) => c.nome).join(' e ');
      linhas.add(
        '• Logo atrás vieram $demais — vale acompanhar esses grupos no próximo mês.',
      );
    }
  }
  return linhas.join('\n\n');
}

/// Extrai o primeiro objeto JSON delimitado por chaves de uma resposta de
/// modelo (ignora texto ao redor). Null se não houver JSON válido.
Map<String, dynamic>? extrairJsonResposta(String texto) {
  final ini = texto.indexOf('{');
  final fim = texto.lastIndexOf('}');
  if (ini < 0 || fim <= ini) return null;
  try {
    final decoded = jsonDecode(texto.substring(ini, fim + 1));
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

/// Motor inteligente local (Camada 1): 100% offline, determinístico e leve.
/// Também coordena o modelo SLM local opcional (Camada 2) respeitando a RAM.
class AssistenteLocal {
  AssistenteLocal(
    this._repo, {
    DetectorCapacidade? detector,
    MotorIaLocal? motor,
    LeitorComprovante? leitorComprovante,
  }) : _detector = detector ?? DetectorCapacidade(),
       _motor = motor ?? criarMotorIaLocal(),
       _leitorComprovante = leitorComprovante ?? criarLeitorComprovante();

  static const _chaveAtivo = 'assistente_ativo';
  static const _chaveModeloLocal = 'assistente_modelo_local';
  static const _chaveLeituraCupom = 'assistente_leitura_cupom';

  final Repositorio _repo;
  final DetectorCapacidade _detector;
  final MotorIaLocal _motor;
  final LeitorComprovante _leitorComprovante;

  /// Camada 1 (dicas discretas, sugestão por histórico e entrada rápida).
  final ValueNotifier<bool> ativo = ValueNotifier(true);

  /// Leitura de cupom/comprovante via OCR offline (Android).
  final ValueNotifier<bool> leituraCupomAtiva = ValueNotifier(false);

  /// Camada 2 (SLM local): sempre false em aparelhos com < 6 GB de RAM / não elegíveis.
  final ValueNotifier<bool> modeloLocalAtivo = ValueNotifier(false);

  CapacidadeDispositivo _capacidade =
      const CapacidadeDispositivo.indisponivel();
  CapacidadeDispositivo get capacidade => _capacidade;
  InfoModeloLocal? _modeloLocal;
  InfoModeloLocal? get modeloLocal => _modeloLocal;
  bool get suportaModeloLocal => _modeloLocal != null;
  MotorIaLocal get motor => _motor;
  LeitorComprovante get leitorComprovante => _leitorComprovante;

  bool get leituraCupomDisponivel =>
      _leitorComprovante.suportado && leituraCupomAtiva.value;

  bool get iaAvancadaPronta =>
      suportaModeloLocal &&
      modeloLocalAtivo.value &&
      (_motor.estado.value == EstadoModeloLocal.pronto ||
          _motor.estado.value == EstadoModeloLocal.carregado);

  Future<void> carregar() async {
    _capacidade = await _detector.detectar();
    _modeloLocal = InfoModeloLocal.paraDispositivo(_capacidade);
    final salvoAtivo = await _repo.obterPreferencia(_chaveAtivo);
    ativo.value = salvoAtivo != '0';

    if (_leitorComprovante.suportado) {
      final salvoCupom = await _repo.obterPreferencia(_chaveLeituraCupom);
      leituraCupomAtiva.value = salvoCupom != '0';
    } else {
      leituraCupomAtiva.value = false;
    }

    if (_modeloLocal != null) {
      _motor.configurarModelo(_modeloLocal!);
    }
    // Sempre inicializa (inclusive < 6 GB): sem modelo configurado o motor
    // só remove o arquivo legado e não carrega/baixa nada.
    await _motor.inicializar();
    if (!suportaModeloLocal) {
      modeloLocalAtivo.value = false;
      return;
    }
    final salvoModelo = await _repo.obterPreferencia(_chaveModeloLocal);
    modeloLocalAtivo.value = salvoModelo == '1';
  }

  Future<void> definirAtivo(bool valor) async {
    ativo.value = valor;
    await _repo.salvarPreferencia(_chaveAtivo, valor ? '1' : '0');
  }

  Future<void> definirLeituraCupomAtiva(bool valor) async {
    if (valor && !_leitorComprovante.suportado) {
      leituraCupomAtiva.value = false;
      return;
    }
    leituraCupomAtiva.value = valor;
    await _repo.salvarPreferencia(_chaveLeituraCupom, valor ? '1' : '0');
  }

  Future<void> definirModeloLocalAtivo(bool valor) async {
    if (valor && !suportaModeloLocal) {
      modeloLocalAtivo.value = false;
      return;
    }
    modeloLocalAtivo.value = valor;
    await _repo.salvarPreferencia(_chaveModeloLocal, valor ? '1' : '0');
    if (!valor) {
      await _motor.liberarMemoria();
    }
  }

  Future<void> liberarMemoria() => _motor.liberarMemoria();

  /// Interpreta texto livre usando Camada 1 e, quando a IA local avançada está
  /// pronta e faltou algum campo (ex.: categoria), tenta refinar via JSON.
  Future<RascunhoLancamento> interpretarTextoInteligente(
    String textoOriginal, {
    required TipoLancamento tipoPadrao,
    required DateTime hoje,
    required List<Categoria> categorias,
    required List<Conta> contas,
    required List<Cartao> cartoes,
  }) async {
    final base = interpretarTextoRapido(
      textoOriginal,
      tipoPadrao: tipoPadrao,
      hoje: hoje,
      categorias: categorias,
      contas: contas,
      cartoes: cartoes,
    );
    if (!iaAvancadaPronta ||
        (base.descricao != null &&
            base.valorCentavos != null &&
            base.categoriaId != null)) {
      return base;
    }

    final tipoCat = base.tipo == TipoLancamento.receita
        ? TipoCategoria.receita
        : TipoCategoria.despesa;
    final nomesCats = categorias
        .where((c) => c.tipo == tipoCat)
        .map((c) => c.nome)
        .take(20)
        .join(', ');

    final resposta = await _motor.gerarTexto(
      sistema:
          'Você extrai dados de um lançamento financeiro em português do Brasil. '
          'Responda APENAS um objeto JSON válido com as chaves opcionais: '
          '"descricao" (string curta), "categoria" (uma das categorias listadas ou null). '
          'Nunca inclua explicações fora do JSON.',
      prompt:
          'Texto: "$textoOriginal"\n'
          'Categorias disponíveis: [$nomesCats]\n'
          'JSON:',
      maxTokens: 90,
    );
    if (resposta == null) return base;

    final jsonMapa = extrairJsonResposta(resposta);
    if (jsonMapa == null) return base;

    final descIa = _textoJson(jsonMapa, 'descricao');
    final catIa = _textoJson(jsonMapa, 'categoria');
    int? catIdIa;
    if (base.categoriaId == null && catIa != null) {
      final normIa = _normalizar(catIa);
      for (final c in categorias.where((c) => c.tipo == tipoCat)) {
        if (_normalizar(c.nome) == normIa) {
          catIdIa = c.id;
          break;
        }
      }
    }

    return RascunhoLancamento(
      tipo: base.tipo,
      descricao: base.descricao ?? descIa,
      valorCentavos: base.valorCentavos,
      data: base.data,
      categoriaId: base.categoriaId ?? catIdIa,
      origemChave: base.origemChave,
      parcelas: base.parcelas,
      fixa: base.fixa,
    );
  }

  /// Gera uma consulta SQL SQLite somente leitura para responder à pergunta
  /// usando as tabelas financeiras do app. Null se o modelo não responder ou
  /// disser que a pergunta não se aplica.
  Future<String?> gerarSqlGastos({
    required String pergunta,
    required DateTime hoje,
    String? correcao,
  }) {
    final data = formatarDataIso(hoje);
    final sistema =
        'Você escreve uma consulta SQL SQLite somente leitura para responder a '
        'uma pergunta em português do Brasil sobre as finanças do usuário. '
        'Responda APENAS com o SQL, sem texto e sem markdown. '
        'Se a pergunta não puder ser respondida com as tabelas abaixo, responda '
        'apenas: NAO_SE_APLICA\n\n'
        'Tabelas:\n'
        'lancamentos(id, descricao TEXT, valor INTEGER em centavos, '
        'data TEXT AAAA-MM-DD, tipo INTEGER 1=despesa 2=receita, conta_id INTEGER, '
        'cartao_id INTEGER, categoria_id INTEGER, observacao TEXT, '
        'confirmado INTEGER 1=sim, despesa_fixa INTEGER 1=recorrente, '
        'parcelas INTEGER total de parcelas, fatura TEXT AAAA-MM-DD ou NULL '
        'vencimento da fatura no cartão, parcela INTEGER número da parcela, '
        'serie INTEGER agrupa parcelas/fixos)\n'
        'contas(id, nome, saldo_inicial em centavos, arquivada)\n'
        'cartoes(id, nome, cor, arquivado, dia_fechamento, dia_vencimento)\n'
        'categorias(id, nome, tipo 1=despesa 2=receita, icone, cor, pai_id, '
        'arquivada, eh_padrao); pai_id aponta para a principal '
        '(principal = COALESCE(pai_id, id))\n\n'
        'Regras obrigatórias:\n'
        '1. Use apenas SELECT ou WITH ... SELECT; nunca escreva INSERT, UPDATE, '
        'DELETE, PRAGMA, ATTACH, CREATE ou DROP; não consulte usuario, '
        'preferencias nem sqlite_master.\n'
        '2. Data efetiva de todo lançamento: SEMPRE COALESCE(l.fatura, l.data). '
        'NUNCA use l.fatura sozinha.\n'
        '3. ANO inteiro (ex.: "em 2026"): '
        'substr(COALESCE(l.fatura, l.data), 1, 4) = \'AAAA\'. '
        'MÊS específico (ex.: "dezembro de 2026"): '
        'substr(COALESCE(l.fatura, l.data), 1, 7) = \'AAAA-MM\'. '
        'Nunca use 1,7 para um ano inteiro.\n'
        '4. Para um nome de descrição citado (ex.: HB20, uber), use '
        'l.descricao LIKE \'%termo%\'. Nunca aplique LIKE em serie, valor ou ids. '
        'Use sempre os aliases: l=lancamentos, cat=categorias, car=cartoes, '
        'co=contas.\n'
        '5. Financiamento/parcelamento: l.tipo = 1 AND l.parcelas > 1 AND '
        'l.parcela IS NOT NULL AND l.descricao LIKE \'%termo%\'. '
        'Data final = MAX(COALESCE(l.fatura, l.data)) AS ultima_parcela.\n'
        '6. Valor em centavos: some SUM(l.valor) e dê alias total_centavos; '
        'contagens use COUNT(*) AS quantidade. Sempre use AS com nome em português.\n'
        '7. Hoje é $data. Resolva datas relativas com literais \'AAAA-MM-DD\'; '
        'não use date(\'now\').\n'
        '8. Para listas, use ORDER BY e LIMIT 50.\n'
        '9. Categoria: LEFT JOIN categorias cat ON cat.id = l.categoria_id; para '
        'a categoria citada use (cat.nome LIKE \'%termo%\' OR cat.pai_id IN '
        '(SELECT id FROM categorias WHERE nome LIKE \'%termo%\')).\n'
        '10. Cartão citado: JOIN cartoes car ON car.id = l.cartao_id e '
        'car.nome LIKE \'%termo%\'. Conta citada: JOIN contas co ON '
        'co.id = l.conta_id e co.nome LIKE \'%termo%\'.\n'
        '11. Os exemplos são só de formato: substitua nomes, anos e meses '
        'pelos valores da pergunta; nunca copie um ano ou mês dos exemplos.\n\n'
        'Exemplos:\n'
        'Pergunta: "quando termina o financiamento do notebook?"\n'
        'SQL: SELECT MAX(COALESCE(l.fatura, l.data)) AS ultima_parcela, '
        'MAX(l.parcelas) AS total_parcelas FROM lancamentos l '
        'WHERE l.tipo = 1 AND l.parcelas > 1 AND l.parcela IS NOT NULL '
        'AND l.descricao LIKE \'%notebook%\';\n\n'
        'Pergunta: "quanto gastei com mercado em maio de 2024?"\n'
        'SQL: SELECT SUM(l.valor) AS total_centavos FROM lancamentos l '
        'LEFT JOIN categorias cat ON cat.id = l.categoria_id '
        'WHERE l.tipo = 1 AND (l.descricao LIKE \'%mercado%\' OR '
        'cat.nome LIKE \'%mercado%\' OR cat.pai_id IN (SELECT id FROM categorias '
        'WHERE nome LIKE \'%mercado%\')) '
        'AND substr(COALESCE(l.fatura, l.data), 1, 7) = \'2024-05\';\n\n'
        'Pergunta: "quanto gastei com uber em 2023?"\n'
        'SQL: SELECT SUM(l.valor) AS total_centavos FROM lancamentos l '
        'WHERE l.tipo = 1 AND l.descricao LIKE \'%uber%\' '
        'AND substr(COALESCE(l.fatura, l.data), 1, 4) = \'2023\';\n\n'
        'Pergunta: "quanto gastei com Tecnologia no cartão Ourocard em 2024?"\n'
        'SQL: SELECT SUM(l.valor) AS total_centavos FROM lancamentos l '
        'LEFT JOIN categorias cat ON cat.id = l.categoria_id '
        'JOIN cartoes car ON car.id = l.cartao_id '
        'WHERE l.tipo = 1 AND (cat.nome LIKE \'%tecnologia%\' OR cat.pai_id IN '
        '(SELECT id FROM categorias WHERE nome LIKE \'%tecnologia%\')) '
        'AND car.nome LIKE \'%ourocard%\' '
        'AND substr(COALESCE(l.fatura, l.data), 1, 4) = \'2024\';\n\n'
        'Pergunta: "qual meu maior gasto em julho de 2024?"\n'
        'SQL: SELECT l.descricao AS descricao, l.valor AS valor_centavos '
        'FROM lancamentos l WHERE l.tipo = 1 '
        'AND substr(COALESCE(l.fatura, l.data), 1, 7) = \'2024-07\' '
        'ORDER BY l.valor DESC LIMIT 1;';
    final prompt = correcao == null
        ? 'Pergunta: "$pergunta"\nSQL:'
        : 'Pergunta: "$pergunta"\n'
              'Sua consulta anterior falhou: $correcao\n'
              'Responda apenas com o SQL corrigido.\nSQL:';
    return _motor.gerarTexto(
      sistema: sistema,
      prompt: prompt,
      maxTokens: 340,
      temperatura: 0.1,
    );
  }

  /// Redige uma resposta curta em pt-BR usando só as linhas retornadas pela
  /// consulta. Retorna null se o modelo falhar ou citar número fora dos dados.
  Future<String?> responderComResultadoGastos({
    required String pergunta,
    required DateTime hoje,
    required ResultadoConsultaGastos resultado,
  }) async {
    final linhas = <String>[
      for (var i = 0; i < resultado.linhas.length; i++)
        '- ${descreverLinhaGastos(resultado.colunas, resultado.linhas[i])}',
    ];
    final sistema =
        'Você responde em português do Brasil, de forma curta e clara, sobre as '
        'finanças do usuário, falando com ele como "você" (nunca use "eu"). Use '
        'SOMENTE os dados fornecidos abaixo; não invente números, nomes nem '
        'datas. Valores monetários já aparecem em reais entre parênteses (o '
        'número antes é em centavos). Copie os valores em reais exatamente como '
        'aparecem nos parênteses e escreva datas como dd/mm/aaaa. Responda em no '
        'máximo 2 frases, apenas o que foi perguntado, sem ressalvas '
        'desnecessárias, com texto e sem markdown. Se os dados não responderem '
        'à pergunta, diga isso.';
    final prompt =
        'Hoje: ${formatarDataIso(hoje)}\n'
        'Pergunta: "$pergunta"\n'
        'Dados (${resultado.totalLinhas} '
        '${resultado.totalLinhas == 1 ? 'linha' : 'linhas'}'
        '${resultado.truncado ? ', mostrando ${resultado.linhas.length}' : ''}):\n'
        '${linhas.join('\n')}\n'
        'Resposta:';
    return _gerarTextoVerificado(
      sistema: sistema,
      prompt: prompt,
      maxTokens: 160,
      temperatura: 0.2,
    );
  }

  /// Interpreta o texto extraído por OCR de um cupom fiscal ou comprovante,
  /// identificando estabelecimento, valor total, data, categoria e se foi
  /// pago à vista ou parcelado.
  Future<ResultadoComprovante> interpretarTextoComprovante(
    String textoOcr, {
    required DateTime hoje,
    required List<Categoria> categorias,
    required List<Conta> contas,
    required List<Cartao> cartoes,
  }) async {
    final linhas = textoOcr
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final normCompleto = _normalizar(textoOcr);

    // 1) Valor total (prioriza linhas com rótulo de total/pagamento)
    final valorCentavos = _extrairValorCupom(linhas);

    // 2) Data de emissão / transação
    final data = _extrairDataCupom(linhas, hoje);

    // 3) Modalidade: parcelado x crédito à vista x débito/Pix/dinheiro à vista
    int? parcelas;
    var modalidade = ModalidadePagamentoCupom.indefinido;
    var resumoPagamento = 'Forma de pagamento não identificada';

    final n = _extrairParcelasCupom(linhas);
    if (n != null) {
      parcelas = n;
      modalidade = ModalidadePagamentoCupom.parcelado;
      resumoPagamento = 'Parcelado em ${n}x no cartão de crédito';
    }

    if (modalidade == ModalidadePagamentoCupom.indefinido) {
      if (RegExp(
        r'credito\s+a\s+vista|cartao\s+(de\s+)?credito|mastercard\s+credito|visa\s+credito|elo\s+credito|\bcredito\b',
      ).hasMatch(normCompleto)) {
        modalidade = ModalidadePagamentoCupom.creditoAVista;
        resumoPagamento = 'Cartão de crédito à vista';
      } else if (RegExp(r'\bpix\b').hasMatch(normCompleto)) {
        modalidade = ModalidadePagamentoCupom.aVista;
        resumoPagamento = 'Pago à vista (Pix)';
      } else if (RegExp(r'debito|cartao\s+(de\s+)?debito')
          .hasMatch(normCompleto)) {
        modalidade = ModalidadePagamentoCupom.aVista;
        resumoPagamento = 'Pago à vista (Débito)';
      } else if (RegExp(r'\bdinheiro\b|\ba\s+vista\b').hasMatch(normCompleto)) {
        modalidade = ModalidadePagamentoCupom.aVista;
        resumoPagamento = 'Pago à vista';
      }
    }

    // 4) Estabelecimento / descrição
    var descricao = _extrairEstabelecimentoCupom(linhas);

    // 5) Origem (cartão vs. conta)
    String? origemChave;
    final ehCredito =
        modalidade == ModalidadePagamentoCupom.parcelado ||
        modalidade == ModalidadePagamentoCupom.creditoAVista;
    if (ehCredito) {
      for (final c in cartoes) {
        final nome = _normalizar(c.nome);
        if (nome.length >= 2 && _contemPalavra(normCompleto, nome)) {
          origemChave = 'cartao:${c.id}';
          break;
        }
      }
      // Sem o nome no cupom, só escolhe se houver um único cartão; senão mantém
      // a forma de pagamento já selecionada e pede conferência.
      if (origemChave == null && cartoes.length == 1) {
        origemChave = 'cartao:${cartoes.first.id}';
      } else if (origemChave == null && cartoes.length > 1) {
        resumoPagamento = '$resumoPagamento (confira o cartão)';
      }
    } else if (modalidade == ModalidadePagamentoCupom.aVista) {
      for (final c in contas) {
        final nome = _normalizar(c.nome);
        if (nome.length >= 2 && _contemPalavra(normCompleto, nome)) {
          origemChave = 'conta:${c.id}';
          break;
        }
      }
      if (origemChave == null && contas.length == 1) {
        origemChave = 'conta:${contas.first.id}';
      } else if (origemChave == null && contas.length > 1) {
        resumoPagamento = '$resumoPagamento (confira a conta)';
      }
    }

    // 6) Categoria pelo estabelecimento/texto
    final catsDespesa = categorias
        .where((c) => c.tipo == TipoCategoria.despesa)
        .toList();
    var categoriaId = _inferirCategoriaId(normCompleto, catsDespesa);

    // 7) Refinamento opcional com IA local (Qwen) se faltou descrição ou categoria
    if (iaAvancadaPronta && (descricao == null || categoriaId == null)) {
      final nomesCats = catsDespesa.map((c) => c.nome).take(20).join(', ');
      final recorte = textoOcr.length > 600
          ? textoOcr.substring(0, 600)
          : textoOcr;
      final resposta = await _motor.gerarTexto(
        sistema:
            'Você lê texto OCR de um cupom fiscal brasileiro. '
            'Responda APENAS um JSON válido com: "descricao" (nome curto do estabelecimento) '
            'e "categoria" (uma das categorias listadas ou null).',
        prompt: 'Cupom:\n$recorte\n\nCategorias: [$nomesCats]\nJSON:',
        maxTokens: 90,
      );
      if (resposta != null) {
        final mapa = extrairJsonResposta(resposta);
        if (mapa != null) {
          descricao ??= _textoJson(mapa, 'descricao');
          final cIa = _textoJson(mapa, 'categoria');
          if (categoriaId == null && cIa != null) {
            final normIa = _normalizar(cIa);
            for (final c in catsDespesa) {
              if (_normalizar(c.nome) == normIa) {
                categoriaId = c.id;
                break;
              }
            }
          }
        }
      }
    }

    return ResultadoComprovante(
      rascunho: RascunhoLancamento(
        tipo: TipoLancamento.despesa,
        descricao: descricao,
        valorCentavos: valorCentavos,
        data: data,
        categoriaId: categoriaId,
        origemChave: origemChave,
        parcelas: parcelas,
      ),
      modalidade: modalidade,
      resumoPagamento: resumoPagamento,
    );
  }

  /// Número de parcelas do cupom, só quando há contexto explícito de
  /// parcelamento. Busca linha a linha para não casar datas ("EMITIDA EM
  /// 06/12"), números de item ("ITEM 3") nem quantidade x preço ("2 X 4,99").
  static int? _extrairParcelasCupom(List<String> linhas) {
    final explicitos = [
      // "parcelado 3x", "parcelado em 3 vezes", "cred parc 3"
      RegExp(
        r'\b(?:parcelado(?:\s+em)?|cred(?:ito)?\s+parc(?:elado|\.)?)\s*(\d{1,2})(?!\d)(?!\s*[/.,]\s*\d)',
      ),
      // "em 3x", "em 3 vezes", "em 3 parcelas"
      RegExp(r'\bem\s+(\d{1,2})\s*(?:x|vezes|parcelas)\b(?!\s*[\d.,])'),
      // "3 parcelas", "3 vezes"
      RegExp(r'\b(\d{1,2})\s+(?:vezes|parcelas)\b'),
      // "parcela 1/3"
      RegExp(r'\bparcela\s+\d{1,2}\s*/\s*(\d{1,2})\b'),
    ];
    // "3x" ou "3x de R$ 80,00": só em linha de pagamento com cartão, e nunca
    // seguido de número (seria quantidade x preço unitário).
    final regexNx = RegExp(r'\b(\d{1,2})\s*x\b(?!\s*[\d.,])');
    final linhaPagamento = RegExp(
      r'cred|parc|cartao|visa|master|\belo\b|hiper|amex|forma\s+de\s+pag',
    );

    int? valido(RegExpMatch? m) {
      if (m == null) return null;
      final n = int.tryParse(m.group(1)!);
      return (n != null && n >= 2 && n <= 48) ? n : null;
    }

    for (final linha in linhas) {
      final norm = _normalizar(linha);
      for (final r in explicitos) {
        final n = valido(r.firstMatch(norm));
        if (n != null) return n;
      }
      if (linhaPagamento.hasMatch(norm)) {
        final n = valido(regexNx.firstMatch(norm));
        if (n != null) return n;
      }
    }
    return null;
  }

  static String _corrigirDigitosOcr(String linha) {
    // Corrige confusões comuns de OCR em valores: "240,OO", "240,0O", "158,9OF1"
    return linha
        .replaceAllMapped(
          RegExp(r'(\d[.,]\s*)([Oo]{1,2})(?!\d)'),
          (m) => '${m.group(1)}${'0' * m.group(2)!.length}',
        )
        .replaceAllMapped(
          RegExp(r'(\d[.,]\s*\d)([Oo])(?!\d)'),
          (m) => '${m.group(1)}0',
        )
        .replaceAllMapped(
          RegExp(r'(\d[.,]\s*)([Oo])(\d)(?!\d)'),
          (m) => '${m.group(1)}0${m.group(3)}',
        )
        .replaceAllMapped(
          RegExp(r'(r\$\s*\d+)([Oo]+)(?=[.,])', caseSensitive: false),
          (m) => '${m.group(1)}${'0' * m.group(2)!.length}',
        );
  }

  static int? _extrairValorCupom(List<String> linhas) {
    // Tolera espaços extras e sufixos fiscais colados (ex.: "R$ 240, 00", "158,90F1")
    final regexMoeda = RegExp(
      r'(?:r\$\s*)?(\d{1,3}(?:\.\d{3})*[.,]\s*\d{2}|\d+[.,]\s*\d{2})(?!\d)',
      caseSensitive: false,
    );
    final regexRotulo = RegExp(
      r'valor\s+a\s+pagar|valor\s+total|total\s+r\$|valor\s+pago|valor\s+do\s+pix|\btotal\b',
    );

    int? parseMatch(String bruto) {
      final limpo = bruto.replaceAll(RegExp(r'\s+'), '');
      final v = _parseValorCentavos(limpo);
      // Descarta valores absurdos que possam vir de códigos/chaves numéricas
      if (v == null || v <= 0 || v > 100000000) return null;
      return v;
    }

    final linhasCorrigidas = linhas.map(_corrigirDigitosOcr).toList();

    // 1) Busca em linhas com rótulo explícito (de baixo para cima)
    // Olha na mesma linha e até 3 linhas à frente (OCR em colunas separadas)
    for (var i = linhasCorrigidas.length - 1; i >= 0; i--) {
      final norm = _normalizar(linhasCorrigidas[i]);
      if (!regexRotulo.hasMatch(norm)) continue;
      if (norm.contains('tribut') ||
          norm.contains('imposto') ||
          norm.contains('subtotal')) {
        continue;
      }
      final matches = regexMoeda.allMatches(linhasCorrigidas[i]).toList();
      if (matches.isNotEmpty) {
        final v = parseMatch(matches.last.group(1)!);
        if (v != null) return v;
      }
      for (var k = 1; k <= 3 && i + k < linhasCorrigidas.length; k++) {
        final proxNorm = _normalizar(linhasCorrigidas[i + k]);
        if (proxNorm.contains('parcela') || proxNorm.contains('troco')) break;
        final prox = regexMoeda.firstMatch(linhasCorrigidas[i + k]);
        if (prox != null) {
          final v = parseMatch(prox.group(1)!);
          if (v != null) return v;
        }
      }
    }

    // 2) Fallback: maior valor monetário com 2 casas decimais no cupom
    int? maior;
    for (final l in linhasCorrigidas) {
      final norm = _normalizar(l);
      if (norm.contains('troco') ||
          norm.contains('tribut') ||
          norm.contains('imposto') ||
          norm.contains('cnpj') ||
          norm.contains('cpf')) {
        continue;
      }
      for (final m in regexMoeda.allMatches(l)) {
        final v = parseMatch(m.group(1)!);
        if (v != null && (maior == null || v > maior)) {
          maior = v;
        }
      }
    }
    return maior;
  }

  static DateTime? _extrairDataCupom(List<String> linhas, DateTime hoje) {
    final regexData = RegExp(r'\b(\d{2})/(\d{2})/(\d{2,4})\b');
    for (final l in linhas) {
      final m = regexData.firstMatch(l);
      if (m == null) continue;
      final dia = int.tryParse(m.group(1)!) ?? 0;
      final mes = int.tryParse(m.group(2)!) ?? 0;
      var ano = int.tryParse(m.group(3)!) ?? 0;
      if (ano < 100) ano += 2000;
      if (ano >= 2000 &&
          ano <= hoje.year + 1 &&
          mes >= 1 &&
          mes <= 12 &&
          dia >= 1 &&
          dia <= diasNoMes(ano, mes)) {
        return DateTime(ano, mes, dia);
      }
    }
    return null;
  }

  static String? _extrairEstabelecimentoCupom(List<String> linhas) {
    final ignorar = RegExp(
      r'^(cnpj|cpf|ie\b|im\b|danfe|nfc-?e|extrato|cupom\s+fiscal|documento\s+auxiliar|comprovante|via\s+cliente|via\s+estabelecimento|rua\b|av\b|avenida|cep\b|fone|tel\b|www\.|http|data\b|subtotal|total|valor|forma\s+de|cartao|parcela|obrigado|volte\s+sempre|\d{3}\s+)',
    );
    final comercio = RegExp(
      r'\b(ltda|s/a|eireli|me\b|epp\b|drogaria|farmacia|supermercado|mercado|atacadao|padaria|restaurante|lanchonete|posto|auto\s+posto|loja|comercio|panificadora|acougue|hortifruti)\b',
    );

    bool candidataValida(String l) {
      final limpa = l.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (limpa.length < 4 || limpa.length > 52) return false;
      if (limpa.contains('...')) return false;
      final norm = _normalizar(limpa);
      if (ignorar.hasMatch(norm)) return false;
      if (!RegExp(r'[a-z]{3,}').hasMatch(norm)) return false;
      final letras = RegExp(r'[a-z]').allMatches(norm).length;
      return letras >= limpa.length * 0.5;
    }

    String formatar(String s) {
      final limpa = s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
      return '${limpa[0].toUpperCase()}${limpa.substring(1)}';
    }

    // 1) Âncora principal: 1 ou 2 linhas imediatamente acima do CNPJ
    for (var i = 0; i < linhas.length; i++) {
      if (_normalizar(linhas[i]).contains('cnpj')) {
        for (var k = 1; k <= 2 && i - k >= 0; k++) {
          if (candidataValida(linhas[i - k])) {
            return formatar(linhas[i - k]);
          }
        }
      }
    }

    // 2) Linha que contém termos típicos de estabelecimento/razão social
    for (final l in linhas.take(12)) {
      if (candidataValida(l) && comercio.hasMatch(_normalizar(l))) {
        return formatar(l);
      }
    }

    // 3) Fallback: primeira linha válida no topo do cupom
    for (final l in linhas.take(8)) {
      if (candidataValida(l)) {
        return formatar(l);
      }
    }
    return null;
  }

  /// Gera explicação amigável do mês a partir de números já calculados em centavos.
  Future<ExplicacaoMensal> explicarMes(
    Relatorio rel, {
    required int ano,
    required int mes,
  }) async {
    final mesNome = '${nomeMes(mes)} de $ano';
    if (rel.totalReceitas == 0 && rel.totalDespesas == 0) {
      return ExplicacaoMensal(
        texto: resumoMensalDeterministico(rel, ano: ano, mes: mes),
        usouIaLocal: false,
      );
    }

    final top3 = rel.despesas.take(3).toList();
    final resumoTop = top3
        .map(
          (c) =>
              '${c.nome}: ${formatarMoeda(c.valor)} (${c.percentual.toStringAsFixed(0)}%)',
        )
        .join('; ');

    if (iaAvancadaPronta) {
      final resposta = await _gerarTextoVerificado(
        sistema:
            'Você é um assistente financeiro gentil e objetivo em português do Brasil. '
            'Escreva no máximo 3 tópicos curtos (usando "• ") explicando o mês de forma amigável, '
            'sem julgamentos e usando EXATAMENTE os valores informados, sem inventar números.',
        prompt:
            'Mês: $mesNome\n'
            'Receitas: ${formatarMoeda(rel.totalReceitas)}\n'
            'Despesas: ${formatarMoeda(rel.totalDespesas)}\n'
            'Saldo: ${formatarMoeda(rel.saldoLiquido)}\n'
            'Principais gastos: ${resumoTop.isEmpty ? 'nenhum' : resumoTop}\n'
            'Resumo em 3 tópicos curtos:',
        maxTokens: 200,
      );
      if (resposta != null) {
        return ExplicacaoMensal(texto: resposta, usouIaLocal: true);
      }
    }

    return ExplicacaoMensal(
      texto: resumoMensalDeterministico(rel, ano: ano, mes: mes),
      usouIaLocal: false,
    );
  }

  /// Calcula uma prévia instantânea de quando uma compra feita em [hoje] entra
  /// na fatura e qual é o melhor dia de compra para um cartão.
  static String? previaVencimentoCartao({
    required int? diaFechamento,
    required int? diaVencimento,
    required DateTime hoje,
  }) {
    if (diaFechamento == null || diaVencimento == null) return null;
    if (diaFechamento < 1 ||
        diaFechamento > 31 ||
        diaVencimento < 1 ||
        diaVencimento > 31) {
      return null;
    }
    final temp = Cartao(
      nome: '',
      diaFechamento: diaFechamento,
      diaVencimento: diaVencimento,
    );
    final venc = faturaDe(temp, hoje);
    if (venc == null) return null;
    final melhorDia = diaFechamento >= 31 ? 1 : diaFechamento + 1;
    final diaMes =
        '${venc.day.toString().padLeft(2, '0')}/${venc.month.toString().padLeft(2, '0')}';
    return 'Comprando hoje, entra na fatura de ${nomeMes(venc.month)} (vence $diaMes). '
        'Melhor dia para comprar: dia $melhorDia.';
  }

  /// Explica fechamento, vencimento e melhor dia de compra usando os cartões reais.
  Future<ExplicacaoMensal> explicarCartoes(
    List<Cartao> cartoes, {
    required DateTime hoje,
  }) async {
    final ativos = cartoes.where((c) => !c.arquivado).toList();
    final configurados = ativos.where((c) => c.temFatura).toList();
    final semCiclo = ativos.where((c) => !c.temFatura).toList();

    final resumoCartoes = configurados
        .take(3)
        .map((c) {
          final venc = faturaDe(c, hoje);
          final melhorDia = c.diaFechamento! >= 31 ? 1 : c.diaFechamento! + 1;
          final vencStr = venc == null
              ? ''
              : '${venc.day.toString().padLeft(2, '0')}/${venc.month.toString().padLeft(2, '0')}';
          return '${c.nome}: fecha dia ${c.diaFechamento}, vence dia ${c.diaVencimento} '
              '(compra hoje -> vence $vencStr; melhor dia: $melhorDia)';
        })
        .join('; ');

    if (iaAvancadaPronta) {
      final resposta = await _gerarTextoVerificado(
        sistema:
            'Você é um assistente financeiro amigável em português do Brasil. '
            'Explique em no máximo 3 tópicos curtos (usando "• ") como funciona '
            'o dia de fechamento e o dia de vencimento do cartão de crédito no app, '
            'usando EXATAMENTE os dados fornecidos sem inventar datas ou valores.',
        prompt:
            'Cartões configurados: ${resumoCartoes.isEmpty ? 'nenhum' : resumoCartoes}\n'
            'Cartões sem fechamento/vencimento: ${semCiclo.map((c) => c.nome).join(', ')}\n'
            'Explicação em 3 tópicos curtos:',
        maxTokens: 210,
      );
      if (resposta != null) {
        return ExplicacaoMensal(texto: resposta, usouIaLocal: true);
      }
    }

    final linhas = <String>[
      '• Dia de fechamento é o corte da fatura: compras até esse dia entram na fatura atual; '
          'a partir do dia seguinte, só entram na próxima (melhor dia de compra).',
      '• Dia de vencimento é quando você paga a fatura — no app, seus gastos de cartão '
          'contam no mês desse vencimento para bater com a fatura do banco.',
    ];

    if (configurados.isNotEmpty) {
      final ex = configurados.first;
      final previa = previaVencimentoCartao(
        diaFechamento: ex.diaFechamento,
        diaVencimento: ex.diaVencimento,
        hoje: hoje,
      );
      if (previa != null) {
        linhas.add('• Exemplo no seu ${ex.nome}: $previa');
      }
    } else if (semCiclo.isNotEmpty) {
      linhas.add(
        '• Dica: toque em ${semCiclo.first.nome} e preencha "Fecha dia" e "Vence dia" '
        'para que novas compras caiam automaticamente no mês certo da fatura.',
      );
    } else {
      linhas.add(
        '• Quando cadastrar seu primeiro cartão, informe fechamento e vencimento '
        'para acompanhar cada fatura no mês exato.',
      );
    }

    return ExplicacaoMensal(texto: linhas.join('\n\n'), usouIaLocal: false);
  }

  /// Explica como organizar categorias/subcategorias e sugere categorias úteis que faltam.
  Future<AnaliseCategorias> analisarCategorias(
    List<Categoria> existentes, {
    required TipoCategoria tipo,
  }) async {
    final doTipo = existentes
        .where((c) => c.tipo == tipo && !c.arquivada)
        .toList();
    final nomesNorm = doTipo.map((c) => _normalizar(c.nome)).toSet();

    const catalogoDespesas = [
      SugestaoCategoria(
        nome: 'Assinaturas',
        tipo: TipoCategoria.despesa,
        icone: 'bi-phone',
        cor: '#a689ce',
        motivo: 'Facilita enxergar streamings e apps recorrentes',
      ),
      SugestaoCategoria(
        nome: 'Saúde',
        tipo: TipoCategoria.despesa,
        icone: 'bi-heart-pulse',
        cor: '#ee7674',
        motivo: 'Separa farmácia, consultas e exames do dia a dia',
      ),
      SugestaoCategoria(
        nome: 'Educação',
        tipo: TipoCategoria.despesa,
        icone: 'bi-mortarboard',
        cor: '#6baed6',
        motivo: 'Agrupa cursos, livros e mensalidades',
      ),
      SugestaoCategoria(
        nome: 'Lazer',
        tipo: TipoCategoria.despesa,
        icone: 'bi-balloon',
        cor: '#f082ac',
        motivo: 'Ajuda a equilibrar passeios e entretenimento',
      ),
      SugestaoCategoria(
        nome: 'Pets',
        tipo: TipoCategoria.despesa,
        icone: 'bi-paw',
        cor: '#f09a6e',
        motivo: 'Controla ração e veterinário separados da casa',
      ),
      SugestaoCategoria(
        nome: 'Presentes',
        tipo: TipoCategoria.despesa,
        icone: 'bi-gift',
        cor: '#e3a03b',
        motivo: 'Evita distorcer gastos normais em datas especiais',
      ),
      SugestaoCategoria(
        nome: 'Cuidados pessoais',
        tipo: TipoCategoria.despesa,
        icone: 'bi-scissors',
        cor: '#63b7af',
        motivo: 'Organiza salão, barbearia e higiene',
      ),
    ];

    const catalogoReceitas = [
      SugestaoCategoria(
        nome: 'Freelance',
        tipo: TipoCategoria.receita,
        icone: 'bi-briefcase',
        cor: '#6baed6',
        motivo: 'Separa renda extra do salário fixo',
      ),
      SugestaoCategoria(
        nome: 'Rendimentos',
        tipo: TipoCategoria.receita,
        icone: 'bi-graph-up-arrow',
        cor: '#58a876',
        motivo: 'Acompanha juros, dividendos e poupança',
      ),
      SugestaoCategoria(
        nome: 'Reembolso',
        tipo: TipoCategoria.receita,
        icone: 'bi-cash-coin',
        cor: '#63b7af',
        motivo: 'Diferencia valores devolvidos de renda nova',
      ),
      SugestaoCategoria(
        nome: 'Vendas',
        tipo: TipoCategoria.receita,
        icone: 'bi-shop',
        cor: '#e3a03b',
        motivo: 'Registra itens vendidos ou desapegos',
      ),
    ];

    final catalogo = tipo == TipoCategoria.despesa
        ? catalogoDespesas
        : catalogoReceitas;
    final sugestoes = catalogo
        .where((s) => !nomesNorm.any((n) => n.contains(_normalizar(s.nome))))
        .take(4)
        .toList();

    final paisAtivos = doTipo
        .where((c) => c.paiId == null && c.id != null)
        .toList();
    final sugestoesSubs = _sugerirSubcategorias(
      pais: paisAtivos,
      nomesExistentes: nomesNorm,
      tipo: tipo,
    );

    final qtdPais = paisAtivos.length;
    final qtdSubs = doTipo.where((c) => c.paiId != null).length;

    if (iaAvancadaPronta) {
      final nomesLista = doTipo.map((c) => c.nome).take(15).join(', ');
      final resposta = await _gerarTextoVerificado(
        sistema:
            'Você é um assistente financeiro amigável em português do Brasil. '
            'Explique em 2 tópicos curtos (usando "• ") como manter categorias simples e úteis, '
            'comentando a lista atual do usuário de forma gentil e prática.',
        prompt:
            'Tipo: ${tipo.nome}\n'
            'Categorias principais: $qtdPais, subcategorias: $qtdSubs\n'
            'Lista atual: ${nomesLista.isEmpty ? 'vazia' : nomesLista}\n'
            'Dica em 2 tópicos curtos:',
        maxTokens: 160,
      );
      if (resposta != null) {
        return AnaliseCategorias(
          explicacao: resposta,
          sugestoes: sugestoes,
          sugestoesSubcategorias: sugestoesSubs,
          usouIaLocal: true,
        );
      }
    }

    final linhas = <String>[
      '• Use categorias principais para grandes grupos (ex.: Carro, Moradia, Alimentação) '
          'e subcategorias para detalhar sem poluir os gráficos.',
    ];
    if (qtdPais > 10 && qtdSubs == 0) {
      linhas.add(
        '• Você já tem $qtdPais categorias principais de ${tipo.nome.toLowerCase()}. '
        'Agrupar itens específicos em subcategorias deixa os relatórios mais limpos.',
      );
    } else if (sugestoesSubs.isNotEmpty || sugestoes.isNotEmpty) {
      linhas.add(
        '• Abaixo estão sugestões opcionais de subcategorias e categorias para a sua lista '
        '— adicione só o que fizer sentido no seu dia a dia:',
      );
    } else {
      linhas.add(
        '• Sua organização de ${tipo.nome.toLowerCase()} está bem completa e equilibrada!',
      );
    }

    return AnaliseCategorias(
      explicacao: linhas.join('\n\n'),
      sugestoes: sugestoes,
      sugestoesSubcategorias: sugestoesSubs,
      usouIaLocal: false,
    );
  }

  static List<SugestaoCategoria> _sugerirSubcategorias({
    required List<Categoria> pais,
    required Set<String> nomesExistentes,
    required TipoCategoria tipo,
  }) {
    if (tipo != TipoCategoria.despesa || pais.isEmpty) return const [];

    const modelos =
        <
          ({List<String> palavrasPai, List<({String nome, String icone})> subs})
        >[
          (
            palavrasPai: ['carro', 'veiculo', 'veiculos', 'transporte', 'moto'],
            subs: [
              (nome: 'Combustível', icone: 'bi-fuel-pump'),
              (nome: 'Manutenção', icone: 'bi-wrench'),
              (nome: 'Seguro', icone: 'bi-umbrella'),
              (nome: 'IPVA', icone: 'bi-receipt'),
              (nome: 'Estacionamento', icone: 'bi-geo-alt'),
            ],
          ),
          (
            palavrasPai: ['casa', 'moradia', 'residencia'],
            subs: [
              (nome: 'Energia', icone: 'bi-lightbulb'),
              (nome: 'Água', icone: 'bi-droplet'),
              (nome: 'Internet', icone: 'bi-wifi'),
              (nome: 'Condomínio', icone: 'bi-building'),
              (nome: 'Manutenção da casa', icone: 'bi-tools'),
            ],
          ),
          (
            palavrasPai: ['alimentacao', 'comida'],
            subs: [
              (nome: 'Supermercado', icone: 'bi-cart3'),
              (nome: 'Restaurante', icone: 'bi-egg-fried'),
              (nome: 'Padaria', icone: 'bi-cup-hot'),
              (nome: 'Delivery', icone: 'bi-bag'),
            ],
          ),
          (
            palavrasPai: ['saude'],
            subs: [
              (nome: 'Farmácia', icone: 'bi-capsule'),
              (nome: 'Consultas', icone: 'bi-hospital'),
              (nome: 'Exames', icone: 'bi-activity'),
              (nome: 'Plano de saúde', icone: 'bi-heart-pulse'),
            ],
          ),
          (
            palavrasPai: ['educacao'],
            subs: [
              (nome: 'Cursos', icone: 'bi-mortarboard'),
              (nome: 'Livros', icone: 'bi-book'),
              (nome: 'Mensalidade', icone: 'bi-journal-text'),
            ],
          ),
          (
            palavrasPai: ['lazer'],
            subs: [
              (nome: 'Viagens', icone: 'bi-airplane'),
              (nome: 'Passeios', icone: 'bi-balloon'),
              (nome: 'Streaming', icone: 'bi-music-note-beamed'),
            ],
          ),
          (
            palavrasPai: ['pet', 'pets', 'animal', 'animais'],
            subs: [
              (nome: 'Ração', icone: 'bi-paw'),
              (nome: 'Veterinário', icone: 'bi-heart-pulse'),
              (nome: 'Banho e tosa', icone: 'bi-scissors'),
            ],
          ),
        ];

    final resultado = <SugestaoCategoria>[];
    for (final pai in pais) {
      final normPai = _normalizar(pai.nome)
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
      for (final m in modelos) {
        // Palavra inteira: "Casamento" não é "casa", "Tapete" não é "pet".
        final bateu = m.palavrasPai.any((p) => _contemPalavra(normPai, p));
        if (!bateu) continue;
        for (final sub in m.subs) {
          final normSub = _normalizar(sub.nome);
          if (nomesExistentes.any((n) => n.contains(normSub))) continue;
          resultado.add(
            SugestaoCategoria(
              nome: sub.nome,
              tipo: tipo,
              icone: sub.icone,
              cor: pai.cor,
              motivo: 'Subcategoria de ${pai.nome}',
              paiId: pai.id,
              paiNome: pai.nome,
            ),
          );
          if (resultado.length >= 6) return resultado;
        }
        break;
      }
    }
    return resultado;
  }

  /// Gera texto livre com o modelo local e só aceita a resposta se todo número
  /// citado nela vier dos dados enviados: um modelo pequeno erra ou inventa
  /// valores, e aí vale mais o resumo determinístico.
  Future<String?> _gerarTextoVerificado({
    required String sistema,
    required String prompt,
    required int maxTokens,
    double? temperatura,
  }) async {
    final resposta = await _motor.gerarTexto(
      sistema: sistema,
      prompt: prompt,
      maxTokens: maxTokens,
      temperatura: temperatura,
    );
    if (resposta == null || resposta.length < 20) return null;
    return numerosSaoDoContexto(resposta, '$sistema\n$prompt')
        ? resposta
        : null;
  }

  /// True se cada número de [resposta] (valores, datas, percentuais, dias)
  /// aparece escrito igual em [contexto].
  @visibleForTesting
  static bool numerosSaoDoContexto(String resposta, String contexto) {
    final permitidos = _numerosDoTexto(contexto);
    return _numerosDoTexto(resposta).every(permitidos.contains);
  }

  static Set<String> _numerosDoTexto(String texto) =>
      RegExp(r'\d+(?:[.,/]\d+)*')
          .allMatches(texto)
          .map((m) => m.group(0)!)
          .toSet();

  /// Texto de [chave] no JSON do modelo; null se ausente, vazio ou de outro
  /// tipo (o modelo às vezes devolve lista ou número).
  static String? _textoJson(Map<String, dynamic> mapa, String chave) {
    final v = mapa[chave];
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  // ---------- Parser rápido em pt-BR ----------

  RascunhoLancamento interpretarTextoRapido(
    String textoOriginal, {
    required TipoLancamento tipoPadrao,
    required DateTime hoje,
    required List<Categoria> categorias,
    required List<Conta> contas,
    required List<Cartao> cartoes,
  }) {
    var texto = textoOriginal.trim();
    if (texto.isEmpty) return RascunhoLancamento(tipo: tipoPadrao);

    var tipo = tipoPadrao;
    final normalizado = _normalizar(texto);

    // 1) Tipo (receita x despesa)
    if (RegExp(
          r'(^|\s)(recebi|recebido|salario|freela|freelance|rendimento|reembolso|pix recebido)(\s|$)',
        ).hasMatch(normalizado) ||
        RegExp(r'(^|\s)\+\s*(r\$\s*)?\d').hasMatch(normalizado)) {
      tipo = TipoLancamento.receita;
    } else if (RegExp(r'(^|\s)(paguei|gastei|comprei|despesa)(\s|$)')
        .hasMatch(normalizado)) {
      tipo = TipoLancamento.despesa;
    }

    // 2) Data relativa ou dd/mm
    DateTime? data;
    final baseHoje = DateTime(hoje.year, hoje.month, hoje.day);
    final regexData = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b');
    final matchData = regexData.firstMatch(texto);
    if (matchData != null) {
      final dia = int.tryParse(matchData.group(1)!) ?? baseHoje.day;
      final mes = int.tryParse(matchData.group(2)!) ?? baseHoje.month;
      var ano = baseHoje.year;
      if (matchData.group(3) != null) {
        final rawAno = int.tryParse(matchData.group(3)!) ?? baseHoje.year;
        ano = rawAno < 100 ? 2000 + rawAno : rawAno;
      }
      if (mes >= 1 && mes <= 12 && dia >= 1 && dia <= diasNoMes(ano, mes)) {
        data = DateTime(ano, mes, dia);
        texto = texto.replaceRange(matchData.start, matchData.end, ' ');
      }
    } else if (RegExp(r'\banteontem\b', caseSensitive: false).hasMatch(texto)) {
      data = baseHoje.subtract(const Duration(days: 2));
      texto = texto.replaceAll(
        RegExp(r'\banteontem\b', caseSensitive: false),
        ' ',
      );
    } else if (RegExp(r'\bontem\b', caseSensitive: false).hasMatch(texto)) {
      data = baseHoje.subtract(const Duration(days: 1));
      texto = texto.replaceAll(RegExp(r'\bontem\b', caseSensitive: false), ' ');
    } else if (RegExp(r'\bhoje\b', caseSensitive: false).hasMatch(texto)) {
      data = baseHoje;
      texto = texto.replaceAll(RegExp(r'\bhoje\b', caseSensitive: false), ' ');
    }

    // 3) Parcelas ("2x", "em 3x", "4 parcelas")
    int? parcelas;
    final regexParcelas = RegExp(
      r'\b(?:em\s+)?(\d{1,2})\s*(?:x|vezes|parcelas?)\b',
      caseSensitive: false,
    );
    final matchParcelas = regexParcelas.firstMatch(texto);
    if (matchParcelas != null) {
      final n = int.tryParse(matchParcelas.group(1)!);
      if (n != null && n >= 2 && n <= 48) {
        parcelas = n;
        texto = texto.replaceRange(matchParcelas.start, matchParcelas.end, ' ');
      }
    }

    // 4) Fixa ("fixa", "mensal", "todo mês")
    var fixa = false;
    final regexFixa = RegExp(
      r'\b(fix[ao]|mensal|todo\s+m[eê]s)\b',
      caseSensitive: false,
    );
    if (regexFixa.hasMatch(texto)) {
      fixa = parcelas == null;
      texto = texto.replaceAll(regexFixa, ' ');
    }

    // 5) Valor monetário (ex.: "R$ 1.250,50", "42,50", "42.50", "35")
    int? valorCentavos;
    final regexValor = RegExp(
      r'(?:r\$\s*|\+\s*)?(\d{1,3}(?:\.\d{3})*,\d{1,2}|\d+[.,]\d{1,2}|\d+)(?:\s*reais?)?\b',
      caseSensitive: false,
    );
    final matchValor = _escolherValor(
      regexValor.allMatches(texto).toList(),
      texto,
    );
    if (matchValor != null) {
      valorCentavos = _parseValorCentavos(matchValor.group(1)!);
      if (valorCentavos != null && valorCentavos > 0) {
        texto = texto.replaceRange(matchValor.start, matchValor.end, ' ');
      }
    }

    // 6) Conta ou cartão mencionado no texto
    String? origemChave;
    final textoNormAtual = _normalizar(texto);
    if (tipo == TipoLancamento.despesa) {
      for (final c in cartoes) {
        final nomeNorm = _normalizar(c.nome);
        if (nomeNorm.length >= 2 && _contemPalavra(textoNormAtual, nomeNorm)) {
          origemChave = 'cartao:${c.id}';
          texto = _removerTrechoComPreposicao(texto, c.nome);
          break;
        }
      }
    }
    if (origemChave == null) {
      for (final c in contas) {
        final nomeNorm = _normalizar(c.nome);
        if (nomeNorm.length >= 2 && _contemPalavra(textoNormAtual, nomeNorm)) {
          origemChave = 'conta:${c.id}';
          texto = _removerTrechoComPreposicao(texto, c.nome);
          break;
        }
      }
    }

    // 7) Limpa verbos iniciais e espaços extras da descrição
    texto = texto
        .replaceFirst(
          RegExp(
            r'^(paguei|gastei|comprei|recebi|lancar|lançar)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(
          RegExp(r'^(de|do|da|no|na|em|com|por|para)\s+', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'\s+(de|do|da|no|na|em|com|por|para)$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final descricao = texto.isEmpty
        ? null
        : '${texto[0].toUpperCase()}${texto.substring(1)}';

    // 8) Categoria pelo nome cadastrado ou palavras-chave comuns
    final tipoCat = tipo == TipoLancamento.receita
        ? TipoCategoria.receita
        : TipoCategoria.despesa;
    final catsTipo = categorias.where((c) => c.tipo == tipoCat).toList();
    final categoriaId = _inferirCategoriaId(normalizado, catsTipo);

    return RascunhoLancamento(
      tipo: tipo,
      descricao: descricao,
      valorCentavos: valorCentavos,
      data: data,
      categoriaId: categoriaId,
      origemChave: origemChave,
      parcelas: parcelas,
      fixa: fixa,
    );
  }

  /// Escolhe qual número da frase é o valor: primeiro o explícito (R$, "reais"
  /// ou com centavos); depois o último que não é quantidade ("2 pizzas");
  /// por fim o maior ("3 cafés 15 padaria" → 15).
  static RegExpMatch? _escolherValor(List<RegExpMatch> matches, String texto) {
    if (matches.length <= 1) return matches.firstOrNull;

    for (final m in matches) {
      final bruto = m.group(0)!.toLowerCase();
      if (bruto.contains(r'r$') ||
          bruto.contains('reais') ||
          RegExp(r'[.,]\d{1,2}$').hasMatch(m.group(1)!)) {
        return m;
      }
    }

    const ligacoes = {
      'com',
      'no',
      'na',
      'nos',
      'nas',
      'de',
      'do',
      'da',
      'em',
      'pelo',
      'pela',
      'para',
      'pra',
      'por',
      'via',
      'hoje',
      'ontem',
      'anteontem',
      'e',
      'a',
      'o',
    };
    bool ehQuantidade(RegExpMatch m) {
      final depois = RegExp(
        r'^\s+([a-zà-ú]+)',
        caseSensitive: false,
      ).firstMatch(texto.substring(m.end));
      if (depois == null) return false;
      return !ligacoes.contains(_normalizar(depois.group(1)!));
    }

    final candidatos = matches.where((m) => !ehQuantidade(m)).toList();
    if (candidatos.isNotEmpty) return candidatos.last;

    RegExpMatch? maior;
    var maiorValor = -1;
    for (final m in matches) {
      final v = _parseValorCentavos(m.group(1)!) ?? -1;
      if (v > maiorValor) {
        maior = m;
        maiorValor = v;
      }
    }
    return maior;
  }

  // ---------- Sugestão silenciosa pelo histórico SQLite ----------

  Future<SugestaoHistorico?> sugerirPorDescricao(
    String descricao, {
    required TipoLancamento tipo,
    required List<Categoria> categorias,
    required List<Conta> contas,
    required List<Cartao> cartoes,
  }) async {
    final termo = descricao.trim().toLowerCase();
    if (termo.length < 3) return null;

    final linhas = await _repo.db.rawQuery(
      '''
      SELECT categoria_id, conta_id, cartao_id, COUNT(*) AS qtd, MAX(data) AS ultima
      FROM lancamentos
      WHERE tipo = ?
        AND LOWER(descricao) LIKE ?
        AND (categoria_id IS NOT NULL OR conta_id IS NOT NULL OR cartao_id IS NOT NULL)
      GROUP BY categoria_id, conta_id, cartao_id
      ORDER BY qtd DESC, ultima DESC
      LIMIT 1
      ''',
      [tipo.valor, '%$termo%'],
    );
    if (linhas.isEmpty) return null;

    final row = linhas.first;
    final catId = row['categoria_id'] as int?;
    final contaId = row['conta_id'] as int?;
    final cartaoId = row['cartao_id'] as int?;

    String? catNome;
    if (catId != null) {
      for (final c in categorias) {
        if (c.id == catId) {
          catNome = c.nome;
          break;
        }
      }
    }

    String? origemChave;
    String? origemNome;
    if (tipo == TipoLancamento.despesa && cartaoId != null) {
      for (final c in cartoes) {
        if (c.id == cartaoId) {
          origemChave = 'cartao:${c.id}';
          origemNome = c.nome;
          break;
        }
      }
    } else if (contaId != null) {
      for (final c in contas) {
        if (c.id == contaId) {
          origemChave = 'conta:${c.id}';
          origemNome = c.nome;
          break;
        }
      }
    }

    if (catNome == null && origemNome == null) return null;
    return SugestaoHistorico(
      categoriaId: catNome != null ? catId : null,
      categoriaNome: catNome,
      origemChave: origemChave,
      origemNome: origemNome,
    );
  }

  // ---------- Detector silencioso de duplicidade ----------

  /// Carrega lançamentos próximos a [referencia] (±30 dias) para checagem
  /// instantânea de duplicidade em memória ao tocar em Salvar.
  Future<List<Lancamento>> listarRecentes(DateTime referencia) async {
    final inicio = formatarDataIso(
      referencia.subtract(const Duration(days: 30)),
    );
    final fim = formatarDataIso(referencia.add(const Duration(days: 30)));
    final linhas = await _repo.db.query(
      'lancamentos',
      where: 'data >= ? AND data <= ?',
      whereArgs: [inicio, fim],
    );
    return linhas.map(Lancamento.deMapa).toList();
  }

  /// Verifica em memória se [candidato] coincide com algum item de [recentes]
  /// (mesmo tipo, valor, descrição e data com até 1 dia de diferença).
  static Lancamento? acharDuplicidadeEmLista(
    List<Lancamento> recentes, {
    required TipoLancamento tipo,
    required String descricao,
    required int valorCentavos,
    required DateTime data,
  }) {
    final desc = descricao.trim().toLowerCase();
    if (desc.isEmpty || valorCentavos <= 0) return null;
    final ref = DateTime(data.year, data.month, data.day);
    for (final l in recentes) {
      if (l.tipo != tipo || l.valor != valorCentavos) continue;
      if (l.descricao.trim().toLowerCase() != desc) continue;
      final d = DateTime(l.data.year, l.data.month, l.data.day);
      if (d.difference(ref).inDays.abs() <= 1) return l;
    }
    return null;
  }

  Future<Lancamento?> buscarPossivelDuplicidade({
    required TipoLancamento tipo,
    required String descricao,
    required int valorCentavos,
    required DateTime data,
    int? ignorarId,
  }) => _repo.buscarPossivelDuplicidade(
    tipo: tipo,
    descricao: descricao,
    valorCentavos: valorCentavos,
    data: data,
    ignorarId: ignorarId,
  );

  // ---------- Pulso do mês amigável (estatística exata em centavos) ----------

  Future<DicaMensal?> gerarPulsoMensal(DateTime hoje) async {
    final (receitasAtual, despesasAtual) = await _repo.totaisMes(
      hoje.year,
      hoje.month,
    );
    if (receitasAtual == 0 && despesasAtual == 0) return null;

    // 1) Verifica se alguma categoria está significativamente acima da média dos últimos 3 meses
    final alertaCat = await _categoriaAcimaDaMedia(hoje);
    if (alertaCat != null) return alertaCat;

    // 2) Compara ritmo geral de despesas com a média dos últimos 3 meses anteriores
    var somaDespesasAnteriores = 0;
    var mesesComHistorico = 0;
    for (var i = 1; i <= 3; i++) {
      final ref = DateTime(hoje.year, hoje.month - i, 1);
      final (_, desp) = await _repo.totaisMes(ref.year, ref.month);
      if (desp > 0) {
        somaDespesasAnteriores += desp;
        mesesComHistorico++;
      }
    }

    if (mesesComHistorico > 0 && despesasAtual > 0 && hoje.day >= 5) {
      final mediaAnterior = somaDespesasAnteriores ~/ mesesComHistorico;
      final totalDias = diasNoMes(hoje.year, hoje.month);
      final esperadoAteHoje = (mediaAnterior * hoje.day) ~/ totalDias;

      if (esperadoAteHoje > 0 &&
          despesasAtual <= (esperadoAteHoje * 85) ~/ 100) {
        return DicaMensal(
          titulo: 'Ritmo tranquilo',
          mensagem:
              'Seus gastos até o dia ${hoje.day} estão abaixo da média dos últimos meses (${formatarMoeda(mediaAnterior)}/mês).',
          tom: TomDica.positivo,
        );
      }
    }

    // 3) Se o saldo do mês está positivo, mostra margem diária até o fim do mês
    final saldo = receitasAtual - despesasAtual;
    if (receitasAtual > 0 && saldo > 0) {
      final totalDias = diasNoMes(hoje.year, hoje.month);
      final diasRestantes = (totalDias - hoje.day + 1).clamp(1, totalDias);
      final porDia = saldo ~/ diasRestantes;
      return DicaMensal(
        titulo: 'Balanço positivo',
        mensagem:
            'Você ainda tem ${formatarMoeda(saldo)} livres neste mês — cerca de ${formatarMoeda(porDia)} por dia até o fim de ${nomeMes(hoje.month)}.',
        tom: TomDica.neutro,
      );
    }

    return null;
  }

  Future<DicaMensal?> _categoriaAcimaDaMedia(DateTime hoje) async {
    final iniAtual = formatarDataIso(DateTime(hoje.year, hoje.month, 1));
    final fimAtual = formatarDataIso(DateTime(hoje.year, hoje.month + 1, 1));
    final iniHist = formatarDataIso(DateTime(hoje.year, hoje.month - 3, 1));

    final atuais = await _repo.db.rawQuery(
      '''
      SELECT c.id, c.nome, SUM(l.valor) AS total
      FROM lancamentos l
      JOIN categorias c ON c.id = l.categoria_id
      WHERE l.tipo = ?
        AND COALESCE(l.fatura, l.data) >= ?
        AND COALESCE(l.fatura, l.data) < ?
      GROUP BY c.id, c.nome
      ORDER BY total DESC
      ''',
      [TipoLancamento.despesa.valor, iniAtual, fimAtual],
    );
    if (atuais.isEmpty) return null;

    final historico = await _repo.db.rawQuery(
      '''
      SELECT categoria_id,
             SUM(valor) AS total,
             COUNT(DISTINCT SUBSTR(COALESCE(fatura, data), 1, 7)) AS meses
      FROM lancamentos
      WHERE tipo = ?
        AND categoria_id IS NOT NULL
        AND COALESCE(fatura, data) >= ?
        AND COALESCE(fatura, data) < ?
      GROUP BY categoria_id
      ''',
      [TipoLancamento.despesa.valor, iniHist, iniAtual],
    );
    if (historico.isEmpty) return null;

    final mediaPorCat = <int, int>{};
    for (final h in historico) {
      final id = h['categoria_id'] as int;
      final total = (h['total'] as num).toInt();
      final meses = (h['meses'] as num).toInt();
      if (meses > 0) mediaPorCat[id] = total ~/ meses;
    }

    for (final a in atuais) {
      final id = a['id'] as int;
      final nome = a['nome'] as String;
      final total = (a['total'] as num).toInt();
      final media = mediaPorCat[id];
      if (media == null || media <= 0) continue;

      final diferenca = total - media;
      if (diferenca >= 5000 && total >= (media * 125) ~/ 100) {
        return DicaMensal(
          titulo: 'Olho em $nome',
          mensagem:
              'Você já somou ${formatarMoeda(total)} em $nome neste mês — ${formatarMoeda(diferenca)} acima da sua média recente (${formatarMoeda(media)}).',
          tom: TomDica.atencao,
        );
      }
    }
    return null;
  }

  // ---------- Helpers puros ----------

  static int? _parseValorCentavos(String bruto) {
    var limpo = bruto.trim();
    if (limpo.isEmpty) return null;
    if (limpo.contains(',')) {
      limpo = limpo.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(limpo)) {
      limpo = limpo.replaceAll('.', '');
    }
    final valor = double.tryParse(limpo);
    if (valor == null) return null;
    return (valor * 100).round();
  }

  static int? _inferirCategoriaId(
    String textoNormalizado,
    List<Categoria> categorias,
  ) {
    // 1) Correspondência direta com o nome da categoria cadastrada
    for (final c in categorias) {
      final nome = _normalizar(c.nome);
      if (nome.length >= 3 && _contemPalavra(textoNormalizado, nome)) {
        return c.id;
      }
    }

    // 2) Sinônimos comuns em pt-BR mapeados para nomes usuais de categorias
    const sinonimos = <List<String>>[
      [
        'uber',
        '99',
        'taxi',
        'gasolina',
        'combustivel',
        'etanol',
        'posto',
        'auto posto',
        'estacionamento',
        'pedagio',
        'onibus',
        'metro',
        'transporte',
        'carro',
      ],
      [
        'mercado',
        'supermercado',
        'atacadao',
        'padaria',
        'almoco',
        'jantar',
        'cafe',
        'lanche',
        'lanchonete',
        'restaurante',
        'ifood',
        'pizza',
        'acougue',
        'alimentacao',
        'comida',
      ],
      [
        'farmacia',
        'drogaria',
        'remedio',
        'medico',
        'consulta',
        'dentista',
        'exame',
        'hospital',
        'saude',
      ],
      [
        'aluguel',
        'condominio',
        'energia',
        'luz',
        'agua',
        'internet',
        'iptu',
        'moradia',
        'casa',
      ],
      ['cinema', 'netflix', 'spotify', 'show', 'viagem', 'bar', 'lazer'],
      ['salario', 'holerite', 'pagamento', 'freela', 'freelance', 'bonus'],
    ];

    for (final grupo in sinonimos) {
      final bateuTexto = grupo.any((p) => _contemPalavra(textoNormalizado, p));
      if (!bateuTexto) continue;
      for (final c in categorias) {
        final nomeCat = _normalizar(c.nome);
        if (grupo.any((p) => nomeCat.contains(p))) return c.id;
      }
    }
    return null;
  }

  static bool _contemPalavra(String texto, String termo) =>
      RegExp('(^|\\s)${RegExp.escape(termo)}(\\s|\$)').hasMatch(texto);

  static String _removerTrechoComPreposicao(String texto, String termo) {
    final escaped = RegExp.escape(termo);
    return texto.replaceAll(
      RegExp(
        '(?:\\b(?:no|na|pelo|pela|via|com)\\s+)?\\b$escaped\\b',
        caseSensitive: false,
      ),
      ' ',
    );
  }

  static String _normalizar(String s) {
    const mapa = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'í': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ç': 'c',
    };
    final lower = s.toLowerCase();
    final sb = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      sb.write(mapa[ch] ?? ch);
    }
    return sb.toString();
  }
}
