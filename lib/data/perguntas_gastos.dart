import '../models.dart';

enum IntencaoGastos {
  gastoCategoriaPeriodo('gasto_categoria_periodo'),
  maiorParcela('maior_parcela'),
  simularFatura('simular_fatura'),
  compararMeses('comparar_meses'),
  resumoMes('resumo_mes');

  const IntencaoGastos(this.codigo);
  final String codigo;

  static IntencaoGastos? porCodigo(String codigo) {
    for (final i in values) {
      if (i.codigo == codigo) return i;
    }
    return null;
  }
}

/// Intenção reconhecida + parâmetros já resolvidos (sem formatação).
class PerguntaGastos {
  const PerguntaGastos({
    required this.intencao,
    this.categoriaId,
    this.semCategoria = false,
    this.meses,
    this.mes,
    this.mesA,
    this.mesB,
    this.cartaoId,
    this.valorAlvoCentavos,
  });

  final IntencaoGastos intencao;

  /// Null com [semCategoria] true = "Sem categoria".
  final int? categoriaId;
  final bool semCategoria;

  /// "Últimos N meses" (1..24) quando a intenção é gasto por categoria.
  final int? meses;

  /// Mês específico (primeiro dia) ou mês do resumo.
  final DateTime? mes;
  final DateTime? mesA;
  final DateTime? mesB;

  /// Null em simular_fatura = todos os cartões.
  final int? cartaoId;
  final int? valorAlvoCentavos;
}

enum CampoEscolha { categoria, cartao }

class OpcaoEscolha {
  const OpcaoEscolha({
    this.id,
    required this.rotulo,
    this.semCategoria = false,
  });

  /// Id da categoria/cartão; null em "Sem categoria" ou "Todos os cartões".
  final int? id;
  final String rotulo;
  final bool semCategoria;
}

/// Estado pendente de escolha (categoria ou cartão) que a UI resolve com
/// chips, sem chamar parser nem IA de novo.
class EscolhaGastos {
  const EscolhaGastos({
    required this.campo,
    required this.pendente,
    this.mensagem,
  });

  final CampoEscolha campo;
  final PerguntaGastos pendente;
  final String? mensagem;
}

sealed class InterpretacaoPergunta {
  const InterpretacaoPergunta();
}

class InterpretacaoReconhecida extends InterpretacaoPergunta {
  const InterpretacaoReconhecida(this.pergunta);
  final PerguntaGastos pergunta;
}

class InterpretacaoPrecisaEscolher extends InterpretacaoPergunta {
  const InterpretacaoPrecisaEscolher({
    required this.escolha,
    required this.opcoes,
  });
  final EscolhaGastos escolha;
  final List<OpcaoEscolha> opcoes;
}

class InterpretacaoNaoReconhecida extends InterpretacaoPergunta {
  const InterpretacaoNaoReconhecida({this.mensagem});
  final String? mensagem;
}

String normalizarTextoGastos(String texto) {
  const mapa = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final lower = texto.toLowerCase();
  final sb = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    sb.write(mapa[lower[i]] ?? lower[i]);
  }
  return sb.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _mesesPorNome = {
  'janeiro': 1,
  'fevereiro': 2,
  'marco': 3,
  'abril': 4,
  'maio': 5,
  'junho': 6,
  'julho': 7,
  'agosto': 8,
  'setembro': 9,
  'outubro': 10,
  'novembro': 11,
  'dezembro': 12,
  'jan': 1,
  'fev': 2,
  'mar': 3,
  'abr': 4,
  'mai': 5,
  'jun': 6,
  'jul': 7,
  'ago': 8,
  'set': 9,
  'out': 10,
  'nov': 11,
  'dez': 12,
};

class _RefMes {
  const _RefMes(this.mes, this.inicio);
  final DateTime mes;
  final int inicio;
}

bool _contemFrase(String texto, String frase) {
  if (frase.isEmpty) return false;
  return RegExp(
    '(^|[^a-z0-9])${RegExp.escape(frase)}(?=\$|[^a-z0-9])',
  ).hasMatch(texto);
}

String rotuloCategoriaGastos(Categoria c, Map<int, Categoria> porId) {
  final pai = c.paiId == null ? null : porId[c.paiId];
  return pai == null ? c.nome : '${pai.nome} › ${c.nome}';
}

int _indiceMesGastos(DateTime d) => d.year * 12 + d.month - 1;

DateTime _dataNoMesGastos(int indice, int dia) {
  final ano = indice ~/ 12;
  final mes = indice % 12 + 1;
  final ultimo = DateTime(ano, mes + 1, 0).day;
  return DateTime(ano, mes, dia < ultimo ? dia : ultimo);
}

DateTime _resolverMes(int mes, int? ano, DateTime hoje) {
  final anoFinal = ano ?? (mes <= hoje.month ? hoje.year : hoje.year - 1);
  return DateTime(anoFinal, mes, 1);
}

List<_RefMes> _extrairMeses(String norm, DateTime hoje) {
  final refs = <_RefMes>[];

  // Números: 12/2026, 12/26 (evita datas com dois "/").
  final regexNum = RegExp(r'(?:^|\D)(\d{1,2})/(\d{2,4})(?!\d|/)');
  for (final m in regexNum.allMatches(norm)) {
    final mes = int.tryParse(m.group(1)!);
    if (mes == null || mes < 1 || mes > 12) continue;
    var ano = int.tryParse(m.group(2)!);
    if (ano == null) continue;
    if (m.group(2)!.length == 2) ano += 2000;
    if (ano < 1900 || ano > 2100) continue;
    refs.add(_RefMes(DateTime(ano, mes, 1), m.start));
  }

  final nomes = _mesesPorNome.keys.map(RegExp.escape).join('|');
  final regexNome = RegExp(
    '\\b($nomes)\\b(?:\\s*(?:de\\s+|/\\s*)?(\\d{4}|\\d{2})\\b)?',
  );
  for (final m in regexNome.allMatches(norm)) {
    final mes = _mesesPorNome[m.group(1)!];
    if (mes == null) continue;
    int? ano;
    final brutoAno = m.group(2);
    if (brutoAno != null) {
      var valor = int.tryParse(brutoAno);
      if (valor != null) {
        if (brutoAno.length == 2) valor += 2000;
        if (valor >= 1900 && valor <= 2100) ano = valor;
      }
    }
    refs.add(_RefMes(_resolverMes(mes, ano, hoje), m.start));
  }

  refs.sort((a, b) => a.inicio.compareTo(b.inicio));
  return refs;
}

bool _temCueDeGasto(String norm) => RegExp(
  r'\b(gasto|gastos|gastei|gaste|gastou|gastando|gastar|despesa|despesas)\b',
).hasMatch(norm);

bool _pareceMaiorParcela(String norm) {
  final mencionaParcela =
      RegExp(r'\bparcelas?\b').hasMatch(norm) ||
      RegExp(r'\bparcelamento\b').hasMatch(norm);
  if (!mencionaParcela) return false;
  return RegExp(
    r'\b(maior|mais\s+alt[ao]|mais\s+car[ao]|mais\s+pesad[ao])\b',
  ).hasMatch(norm);
}

bool _pareceResumoMes(String norm, List<_RefMes> refs) {
  final temResumo = RegExp(
    r'\b(como foi|como foram|resumo)\b',
  ).hasMatch(norm);
  if (!temResumo) return false;
  return RegExp(r'\bmes\b').hasMatch(norm) || refs.isNotEmpty;
}

List<Categoria> _categoriasMencionadas(
  String norm,
  List<Categoria> cats,
) {
  final achadas = <Categoria>[];
  for (final c in cats) {
    if (c.id == null) continue;
    final nome = normalizarTextoGastos(c.nome);
    if (nome.isNotEmpty && _contemFrase(norm, nome)) achadas.add(c);
  }
  if (achadas.isEmpty) return const [];
  final maior = achadas
      .map((c) => normalizarTextoGastos(c.nome).length)
      .reduce((a, b) => a > b ? a : b);
  return achadas
      .where((c) => normalizarTextoGastos(c.nome).length == maior)
      .toList();
}

int? _centavosDeTexto(String bruto) {
  var limpo = bruto.trim();
  if (limpo.isEmpty) return null;
  if (limpo.contains(',')) {
    limpo = limpo.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(limpo)) {
    limpo = limpo.replaceAll('.', '');
  }
  final valor = double.tryParse(limpo);
  if (valor == null || valor.isNaN || valor.isInfinite) return null;
  return (valor * 100).round();
}

int? _extrairValorAlvo(String norm) {
  const numero = r'((?:\d{1,3}(?:\.\d{3})+|\d+)(?:,\d{1,2})?)';
  final padroes = [
    RegExp(r'r\$\s*' + numero),
    RegExp(numero + r'\s*(?:reais|real)\b'),
    RegExp(
      r'\b(?:fatura|valor|limite)\s+(?:(?:de|em|para|ficar|no|na|ate)\s+)*' +
          numero +
          r'\b',
    ),
  ];
  for (final padrao in padroes) {
    final m = padrao.firstMatch(norm);
    if (m == null) continue;
    final valor = _centavosDeTexto(m.group(1)!);
    if (valor != null && valor > 0) return valor;
  }
  final mil = RegExp(
    r'\b(?:(\d{1,3})\s+)?mil(?:\s+(?:reais|real))?\b',
  ).firstMatch(norm);
  if (mil != null) {
    final fator = mil.group(1) == null ? 1 : int.tryParse(mil.group(1)!);
    if (fator != null && fator > 0) return fator * 100000;
  }
  return null;
}

List<Cartao> _cartoesMencionados(String norm, List<Cartao> cartoes) {
  final achados = <Cartao>[];
  for (final c in cartoes) {
    final nome = normalizarTextoGastos(c.nome);
    if (nome.isNotEmpty && _contemFrase(norm, nome)) achados.add(c);
  }
  if (achados.isEmpty) return const [];
  final maior = achados
      .map((c) => normalizarTextoGastos(c.nome).length)
      .reduce((a, b) => a > b ? a : b);
  return achados
      .where((c) => normalizarTextoGastos(c.nome).length == maior)
      .toList();
}

String? _nomeCartaoDesconhecido(String norm) {
  const ignorar = {
    'de',
    'do',
    'da',
    'para',
    'pra',
    'que',
    'no',
    'na',
    'com',
    'sem',
    'e',
    'ou',
    'credito',
    'todos',
    'todo',
    'ficar',
    'ter',
    'comprar',
    'gastar',
    'atingir',
    'chegar',
    'em',
    'ate',
    'por',
    'meu',
    'minha',
    'o',
    'a',
    'fatura',
    'valor',
  };
  final regex = RegExp(r'\bcartao\s+(?:de\s+credito\s+)?([a-z0-9]+)');
  for (final m in regex.allMatches(norm)) {
    final token = m.group(1)!;
    if (!ignorar.contains(token)) return token;
  }
  return null;
}

List<OpcaoEscolha> _opcoesCartao(List<Cartao> cartoes) => [
  for (final c in cartoes)
    if (c.id != null) OpcaoEscolha(id: c.id, rotulo: c.nome),
  const OpcaoEscolha(id: null, rotulo: 'Todos os cartões'),
];

InterpretacaoPergunta? _tentarSimularFatura(
  String norm,
  List<Cartao> cartoes,
) {
  if (!RegExp(r'\bfaturas?\b').hasMatch(norm)) return null;
  final pareceSimulacao =
      RegExp(r'\bquantos?\s+meses\b').hasMatch(norm) ||
      RegExp(r'\bsem\s+(?:gastar|comprar)\b').hasMatch(norm) ||
      RegExp(r'\b(?:meses?|tempo)\s+sem\b').hasMatch(norm) ||
      RegExp(r'\bquanto\s+tempo\b').hasMatch(norm) ||
      RegExp(r'\bem\s+quantos?\s+meses\b').hasMatch(norm) ||
      RegExp(r'\b(?:parar|ficar)\s+de\s+gastar\b').hasMatch(norm) ||
      RegExp(r'\b(?:preciso|precisaria)\s+de\s+\d+\s+meses\b').hasMatch(norm);
  if (!pareceSimulacao) return null;

  final valor = _extrairValorAlvo(norm);
  if (valor == null || valor <= 0) {
    return const InterpretacaoNaoReconhecida(
      mensagem:
          'Informe o valor da fatura que você quer atingir, ex.: R\$ 1.000.',
    );
  }
  final pendente = PerguntaGastos(
    intencao: IntencaoGastos.simularFatura,
    valorAlvoCentavos: valor,
  );
  final mencionados = _cartoesMencionados(norm, cartoes);
  if (mencionados.length == 1) {
    return InterpretacaoReconhecida(
      PerguntaGastos(
        intencao: IntencaoGastos.simularFatura,
        valorAlvoCentavos: valor,
        cartaoId: mencionados.single.id,
      ),
    );
  }
  if (mencionados.length > 1) {
    final ids = {for (final c in mencionados) c.id};
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.cartao,
        pendente: pendente,
        mensagem:
            'Mais de um cartão foi citado. Escolha qual você quer considerar:',
      ),
      opcoes: [
        ..._opcoesCartao(cartoes).where(
          (o) => o.id != null && ids.contains(o.id),
        ),
        const OpcaoEscolha(id: null, rotulo: 'Todos os cartões'),
      ],
    );
  }
  final desconhecido = _nomeCartaoDesconhecido(norm);
  if (desconhecido != null) {
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.cartao,
        pendente: pendente,
        mensagem:
            'Não encontrei o cartão "$desconhecido". Escolha qual você quer considerar:',
      ),
      opcoes: _opcoesCartao(cartoes),
    );
  }
  return InterpretacaoReconhecida(pendente);
}

InterpretacaoPergunta _interpretarCompararMeses(
  List<_RefMes> refs,
) {
  if (refs.length < 2) {
    return const InterpretacaoNaoReconhecida(
      mensagem: 'Informe dois meses para comparar, ex.: novembro e dezembro.',
    );
  }
  var a = refs[0].mes;
  var b = refs[1].mes;
  if (a.isAfter(b)) {
    final troca = a;
    a = b;
    b = troca;
  }
  return InterpretacaoReconhecida(
    PerguntaGastos(
      intencao: IntencaoGastos.compararMeses,
      mesA: a,
      mesB: b,
    ),
  );
}

InterpretacaoPergunta _interpretarGastoCategoria(
  String norm,
  List<_RefMes> refs,
  List<Categoria> categorias,
  DateTime hoje,
) {
  int? meses;
  DateTime? mes;
  final mUltimos =
      RegExp(
        r'\b(?:nos\s+)?ultimos?\s+(\d{1,2})(?:\s+mes(?:es)?)?\b',
      ).firstMatch(norm) ??
      RegExp(r'\b(\d{1,2})\s+ultimos?\s+mes(?:es)?\b').firstMatch(norm) ??
      RegExp(r'\b(\d{1,2})\s+mes(?:es)?\b').firstMatch(norm);
  if (mUltimos != null) {
    final n = int.tryParse(mUltimos.group(1)!);
    if (n == null || n < 1 || n > 24) {
      return const InterpretacaoNaoReconhecida(
        mensagem: 'Posso analisar períodos de 1 a 24 meses.',
      );
    }
    meses = n;
  } else if (refs.isNotEmpty) {
    mes = refs.first.mes;
  } else {
    mes = DateTime(hoje.year, hoje.month, 1);
  }

  PerguntaGastos pendente({int? categoriaId, bool semCategoria = false}) =>
      PerguntaGastos(
        intencao: IntencaoGastos.gastoCategoriaPeriodo,
        categoriaId: categoriaId,
        semCategoria: semCategoria,
        meses: meses,
        mes: mes,
      );

  if (_contemFrase(norm, 'sem categoria')) {
    return InterpretacaoReconhecida(pendente(semCategoria: true));
  }

  final catsDespesa = categorias
      .where((c) => c.tipo == TipoCategoria.despesa)
      .toList();
  final casadas = _categoriasMencionadas(norm, catsDespesa);
  if (casadas.length == 1) {
    return InterpretacaoReconhecida(pendente(categoriaId: casadas.single.id));
  }
  if (casadas.length > 1) {
    final porId = {
      for (final c in categorias)
        if (c.id != null) c.id!: c,
    };
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.categoria,
        pendente: pendente(),
        mensagem:
            'Há mais de uma categoria com esse nome. Escolha qual você quer consultar:',
      ),
      opcoes: [
        for (final c in casadas)
          OpcaoEscolha(id: c.id, rotulo: rotuloCategoriaGastos(c, porId)),
      ]..sort((a, b) => a.rotulo.toLowerCase().compareTo(b.rotulo.toLowerCase())),
    );
  }

  final catsReceita = categorias
      .where((c) => c.tipo == TipoCategoria.receita)
      .toList();
  final receita = _categoriasMencionadas(norm, catsReceita);
  if (receita.isNotEmpty) {
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.categoria,
        pendente: pendente(),
        mensagem:
            '"${receita.first.nome}" é uma categoria de receita; para gastos, escolha uma categoria de despesa:',
      ),
      opcoes: const [],
    );
  }

  return InterpretacaoPrecisaEscolher(
    escolha: EscolhaGastos(
      campo: CampoEscolha.categoria,
      pendente: pendente(),
      mensagem: 'Sobre qual categoria você quer consultar? Escolha uma das opções:',
    ),
    opcoes: const [],
  );
}

/// Interpreta uma pergunta em pt-BR de forma determinística, sem acessar o
/// banco. Categorias e cartões são injetados pelo chamador.
InterpretacaoPergunta interpretarPerguntaGastos(
  String pergunta, {
  required List<Categoria> categorias,
  required List<Cartao> cartoes,
  required DateTime hoje,
}) {
  final norm = normalizarTextoGastos(pergunta);
  if (norm.isEmpty) {
    return const InterpretacaoNaoReconhecida(
      mensagem: 'Digite uma pergunta sobre seus gastos.',
    );
  }
  final refs = _extrairMeses(norm, hoje);

  final simulacao = _tentarSimularFatura(norm, cartoes);
  if (simulacao != null) return simulacao;

  if (_pareceMaiorParcela(norm)) {
    return const InterpretacaoReconhecida(
      PerguntaGastos(intencao: IntencaoGastos.maiorParcela),
    );
  }

  final comparacaoExplicita =
      refs.length >= 2 &&
      RegExp(
        r'\b(comparar|compare|comparacao|comparativo|versus|vs|contra|diferenca|diferencas|entre|x)\b',
      ).hasMatch(norm);
  if (comparacaoExplicita) return _interpretarCompararMeses(refs);

  if (_temCueDeGasto(norm)) {
    return _interpretarGastoCategoria(norm, refs, categorias, hoje);
  }

  if (_pareceResumoMes(norm, refs)) {
    final mes = refs.isNotEmpty
        ? refs.first.mes
        : DateTime(hoje.year, hoje.month, 1);
    return InterpretacaoReconhecida(
      PerguntaGastos(intencao: IntencaoGastos.resumoMes, mes: mes),
    );
  }

  if (refs.length >= 2) return _interpretarCompararMeses(refs);

  return const InterpretacaoNaoReconhecida();
}

/// Completa a escolha feita pelo usuário sem reexecutar parser nem IA.
PerguntaGastos aplicarEscolhaGastos(
  EscolhaGastos escolha,
  OpcaoEscolha opcao,
) {
  final p = escolha.pendente;
  final resolverCategoria = escolha.campo == CampoEscolha.categoria;
  return PerguntaGastos(
    intencao: p.intencao,
    categoriaId: resolverCategoria
        ? (opcao.semCategoria ? null : opcao.id)
        : p.categoriaId,
    semCategoria: resolverCategoria ? opcao.semCategoria : p.semCategoria,
    meses: p.meses,
    mes: p.mes,
    mesA: p.mesA,
    mesB: p.mesB,
    cartaoId: resolverCategoria ? p.cartaoId : opcao.id,
    valorAlvoCentavos: p.valorAlvoCentavos,
  );
}

String _chaveNome(String valor) => normalizarTextoGastos(valor)
    .replaceAll(RegExp(r'[›>/]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

DateTime? _mesJson(Object? valor) {
  if (valor is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(valor.trim());
  if (m == null) return null;
  final ano = int.tryParse(m.group(1)!);
  final mes = int.tryParse(m.group(2)!);
  if (ano == null || mes == null || mes < 1 || mes > 12) return null;
  if (ano < 1900 || ano > 2100) return null;
  return DateTime(ano, mes, 1);
}

InterpretacaoPergunta _jsonGastoCategoria(
  Map<String, dynamic> json,
  List<Categoria> categorias,
  DateTime hoje, {
  String? pergunta,
}) {
  final temMeses = json['meses'] != null;
  final temMes = json['mes'] != null;
  if (temMeses && temMes) return const InterpretacaoNaoReconhecida();
  int? meses;
  DateTime? mes;
  if (temMeses) {
    final v = json['meses'];
    if (v is! int || v < 1 || v > 24) {
      return const InterpretacaoNaoReconhecida();
    }
    meses = v;
  } else if (temMes) {
    mes = _mesJson(json['mes']);
    if (mes == null) return const InterpretacaoNaoReconhecida();
  } else {
    mes = DateTime(hoje.year, hoje.month, 1);
  }

  PerguntaGastos pendente({int? categoriaId, bool semCategoria = false}) =>
      PerguntaGastos(
        intencao: IntencaoGastos.gastoCategoriaPeriodo,
        categoriaId: categoriaId,
        semCategoria: semCategoria,
        meses: meses,
        mes: mes,
      );

  final bruto = json['categoria'];
  if (bruto == null) {
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.categoria,
        pendente: pendente(),
        mensagem:
            'Sobre qual categoria você quer consultar? Escolha uma das opções:',
      ),
      opcoes: const [],
    );
  }
  if (bruto is! String) return const InterpretacaoNaoReconhecida();
  final valor = bruto.trim();
  final chave = _chaveNome(valor);
  if (chave == 'sem categoria' || chave == 'sem categorias') {
    return InterpretacaoReconhecida(pendente(semCategoria: true));
  }

  final porId = {
    for (final c in categorias)
      if (c.id != null) c.id!: c,
  };
  List<Categoria> casar(List<Categoria> cats) {
    final exatas = cats
        .where((c) {
          if (c.id == null) return false;
          if (_chaveNome(c.nome) == chave) return true;
          return _chaveNome(rotuloCategoriaGastos(c, porId)) == chave;
        })
        .toList();
    if (exatas.isNotEmpty) return exatas;
    return _categoriasMencionadas(normalizarTextoGastos(valor), cats);
  }

  final catsDespesa = categorias
      .where((c) => c.tipo == TipoCategoria.despesa)
      .toList();
  final casadas = casar(catsDespesa);
  if (casadas.length == 1) {
    var escolhida = casadas.single;
    final paiId = escolhida.paiId;
    if (paiId != null && pergunta != null && pergunta.trim().isNotEmpty) {
      final normPergunta = normalizarTextoGastos(pergunta);
      Categoria? pai;
      for (final c in categorias) {
        if (c.id == paiId) {
          pai = c;
          break;
        }
      }
      if (pai != null &&
          _contemFrase(normPergunta, normalizarTextoGastos(pai.nome)) &&
          !_contemFrase(
            normPergunta,
            normalizarTextoGastos(escolhida.nome),
          )) {
        escolhida = pai;
      }
    }
    return InterpretacaoReconhecida(pendente(categoriaId: escolhida.id));
  }
  if (casadas.length > 1) {
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.categoria,
        pendente: pendente(),
        mensagem:
            'Há mais de uma categoria com esse nome. Escolha qual você quer consultar:',
      ),
      opcoes: [
        for (final c in casadas)
          OpcaoEscolha(id: c.id, rotulo: rotuloCategoriaGastos(c, porId)),
      ]..sort((a, b) => a.rotulo.toLowerCase().compareTo(b.rotulo.toLowerCase())),
    );
  }

  final catsReceita = categorias
      .where((c) => c.tipo == TipoCategoria.receita)
      .toList();
  final receita = casar(catsReceita);
  if (receita.isNotEmpty) {
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.categoria,
        pendente: pendente(),
        mensagem:
            '"${receita.first.nome}" é uma categoria de receita; para gastos, escolha uma categoria de despesa:',
      ),
      opcoes: const [],
    );
  }

  return InterpretacaoPrecisaEscolher(
    escolha: EscolhaGastos(
      campo: CampoEscolha.categoria,
      pendente: pendente(),
      mensagem:
          'Não encontrei a categoria "$valor". Escolha uma categoria de despesa:',
    ),
    opcoes: const [],
  );
}

InterpretacaoPergunta _jsonSimularFatura(
  Map<String, dynamic> json,
  List<Cartao> cartoes,
) {
  final valor = json['valorAlvo'];
  if (valor is! int || valor <= 0) {
    return const InterpretacaoNaoReconhecida();
  }
  final pendente = PerguntaGastos(
    intencao: IntencaoGastos.simularFatura,
    valorAlvoCentavos: valor,
  );
  final bruto = json['cartao'];
  if (bruto == null) {
    return InterpretacaoReconhecida(pendente);
  }
  if (bruto is! String) {
    return const InterpretacaoNaoReconhecida();
  }
  final chave = _chaveNome(bruto);
  if (chave.isEmpty ||
      chave == 'todos' ||
      chave == 'todos os cartoes' ||
      chave == 'todos cartoes') {
    return InterpretacaoReconhecida(pendente);
  }
  final casados = _cartoesMencionados(normalizarTextoGastos(bruto), cartoes);
  if (casados.length == 1) {
    return InterpretacaoReconhecida(
      PerguntaGastos(
        intencao: IntencaoGastos.simularFatura,
        valorAlvoCentavos: valor,
        cartaoId: casados.single.id,
      ),
    );
  }
  if (casados.length > 1) {
    final ids = {for (final c in casados) c.id};
    return InterpretacaoPrecisaEscolher(
      escolha: EscolhaGastos(
        campo: CampoEscolha.cartao,
        pendente: pendente,
        mensagem:
            'Mais de um cartão foi citado. Escolha qual você quer considerar:',
      ),
      opcoes: [
        ..._opcoesCartao(cartoes).where(
          (o) => o.id != null && ids.contains(o.id),
        ),
        const OpcaoEscolha(id: null, rotulo: 'Todos os cartões'),
      ],
    );
  }
  return InterpretacaoPrecisaEscolher(
    escolha: EscolhaGastos(
      campo: CampoEscolha.cartao,
      pendente: pendente,
      mensagem:
          'Não encontrei o cartão "${bruto.trim()}". Escolha qual você quer considerar:',
    ),
    opcoes: _opcoesCartao(cartoes),
  );
}

/// Valida o JSON de intenção devolvido pelo modelo local contra o catálogo e
/// as listas reais de categorias/cartões. Inválido vira não reconhecido.
InterpretacaoPergunta interpretarJsonGastos(
  Map<String, dynamic>? json, {
  required List<Categoria> categorias,
  required List<Cartao> cartoes,
  required DateTime hoje,
  String? pergunta,
}) {
  if (json == null) return const InterpretacaoNaoReconhecida();
  final brutoIntencao = json['intencao'];
  if (brutoIntencao is! String) return const InterpretacaoNaoReconhecida();
  final intencao = IntencaoGastos.porCodigo(
    brutoIntencao.trim().toLowerCase(),
  );
  if (intencao == null) return const InterpretacaoNaoReconhecida();
  switch (intencao) {
    case IntencaoGastos.maiorParcela:
      return const InterpretacaoReconhecida(
        PerguntaGastos(intencao: IntencaoGastos.maiorParcela),
      );
    case IntencaoGastos.simularFatura:
      return _jsonSimularFatura(json, cartoes);
    case IntencaoGastos.compararMeses:
      final a = _mesJson(json['mesA']);
      final b = _mesJson(json['mesB']);
      if (a == null || b == null) return const InterpretacaoNaoReconhecida();
      final mesA = a.isAfter(b) ? b : a;
      final mesB = a.isAfter(b) ? a : b;
      return InterpretacaoReconhecida(
        PerguntaGastos(
          intencao: IntencaoGastos.compararMeses,
          mesA: mesA,
          mesB: mesB,
        ),
      );
    case IntencaoGastos.resumoMes:
      final brutoMes = json['mes'];
      DateTime mes;
      if (brutoMes == null) {
        mes = DateTime(hoje.year, hoje.month, 1);
      } else {
        final lido = _mesJson(brutoMes);
        if (lido == null) return const InterpretacaoNaoReconhecida();
        mes = lido;
      }
      return InterpretacaoReconhecida(
        PerguntaGastos(intencao: IntencaoGastos.resumoMes, mes: mes),
      );
    case IntencaoGastos.gastoCategoriaPeriodo:
      return _jsonGastoCategoria(json, categorias, hoje, pergunta: pergunta);
  }
}

/// Utilitário interno exposto para testes de período (meses → intervalo).
(DateTime, DateTime) periodoMesesAte(DateTime hoje, int meses) {
  final fimIndice = _indiceMesGastos(DateTime(hoje.year, hoje.month, 1));
  final inicio = _dataNoMesGastos(fimIndice - (meses - 1), 1);
  final fim = _dataNoMesGastos(fimIndice, 1);
  return (inicio, fim);
}
