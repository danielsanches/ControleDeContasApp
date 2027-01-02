import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'recorrencias_fixas.dart';
import 'repositorio.dart';

const _nomeSemCategoria = 'Sem categoria';
const _iconeSemCategoria = 'bi-tag';
const _corSemCategoria = '#64748b';

class GastoMensalCategoria {
  const GastoMensalCategoria({required this.mes, required this.valor});

  /// Primeiro dia do mês.
  final DateTime mes;
  final int valor;
}

class GastoCategoriaPeriodo {
  GastoCategoriaPeriodo({
    required this.categoriaId,
    required this.nomeCategoria,
    required this.meses,
  });

  /// Null representa "Sem categoria".
  final int? categoriaId;
  final String nomeCategoria;
  final List<GastoMensalCategoria> meses;

  int get total => meses.fold(0, (soma, m) => soma + m.valor);
}

class ParcelaAtiva {
  const ParcelaAtiva({
    required this.lancamento,
    required this.origemNome,
    required this.restantes,
    required this.noCartao,
  });

  final Lancamento lancamento;
  final String? origemNome;
  final int restantes;
  final bool noCartao;
}

enum ResultadoSimulacaoFatura { semDados, jaAbaixo, atingeEmMeses, naoAtinge }

class FaturaMesProjetada {
  FaturaMesProjetada({
    required this.mes,
    required this.total,
    required this.porCartao,
    required this.fixosCartao,
  });

  /// Primeiro dia do mês.
  final DateTime mes;
  final int total;
  final Map<int, int> porCartao;

  /// Total de despesas fixas de cartão neste mês.
  final int fixosCartao;
}

class ProjecaoFatura {
  ProjecaoFatura({
    required this.valorAlvoCentavos,
    required this.cartaoId,
    required this.meses,
    required this.temDadosCartao,
  });

  static const horizonteMeses = 24;

  final int valorAlvoCentavos;

  /// Null = todos os cartões (soma das faturas).
  final int? cartaoId;
  final List<FaturaMesProjetada> meses;
  final bool temDadosCartao;

  /// 0 = já está abaixo e permanece; m = primeiro mês sustentado; null = não
  /// fica abaixo em 24 meses (ou sem dados de cartão).
  int? get mesesNecessarios {
    if (!temDadosCartao) return null;
    for (var m = 0; m < meses.length; m++) {
      if (_sustentadoDe(m)) return m;
    }
    return null;
  }

  bool _sustentadoDe(int inicio) {
    for (var i = inicio; i < meses.length; i++) {
      if (meses[i].total > valorAlvoCentavos) return false;
    }
    return true;
  }

  ResultadoSimulacaoFatura get resultado {
    if (!temDadosCartao) return ResultadoSimulacaoFatura.semDados;
    final m = mesesNecessarios;
    if (m == null) return ResultadoSimulacaoFatura.naoAtinge;
    return m == 0
        ? ResultadoSimulacaoFatura.jaAbaixo
        : ResultadoSimulacaoFatura.atingeEmMeses;
  }

  int get menorProjecao {
    var menor = meses.first.total;
    for (final m in meses.skip(1)) {
      if (m.total < menor) menor = m.total;
    }
    return menor;
  }

  int get fixosCartaoUltimoMes => meses.last.fixosCartao;
}

enum VariacaoDiferencaMeses { percentual, novo, sumiu }

class DiferencaCategoriaMeses {
  const DiferencaCategoriaMeses({
    required this.categoriaId,
    required this.nome,
    required this.valorA,
    required this.valorB,
  });

  /// 0 representa "Sem categoria".
  final int categoriaId;
  final String nome;
  final int valorA;
  final int valorB;

  int get diferenca => valorB - valorA;

  VariacaoDiferencaMeses get variacao {
    if (valorA == 0 && valorB > 0) return VariacaoDiferencaMeses.novo;
    if (valorA > 0 && valorB == 0) return VariacaoDiferencaMeses.sumiu;
    return VariacaoDiferencaMeses.percentual;
  }

  double get percentual => valorA > 0 ? (valorB - valorA) / valorA * 100 : 0;
}

class ComparacaoMeses {
  ComparacaoMeses({
    required this.mesA,
    required this.mesB,
    required this.receitasA,
    required this.despesasA,
    required this.receitasB,
    required this.despesasB,
    required this.diferencas,
  });

  /// Primeiro dia do mês anterior (cronologicamente).
  final DateTime mesA;

  /// Primeiro dia do mês posterior (cronologicamente).
  final DateTime mesB;
  final int receitasA;
  final int despesasA;
  final int receitasB;
  final int despesasB;
  final List<DiferencaCategoriaMeses> diferencas;

  int get saldoA => receitasA - despesasA;
  int get saldoB => receitasB - despesasB;
  bool get semDados =>
      receitasA == 0 &&
      despesasA == 0 &&
      receitasB == 0 &&
      despesasB == 0;
}

/// Consultas determinísticas sobre os gastos, em centavos. Todas são somente
/// leitura: leem os lançamentos gravados e projetam os fixos faltantes sem
/// alterar o banco.
class ConsultasGastos {
  ConsultasGastos(this._repo);

  final Repositorio _repo;

  Database get _db => _repo.db;

  Future<Map<int, Categoria>> _carregarCategorias() async {
    final r = await _db.query('categorias');
    return {for (final c in r.map(Categoria.deMapa)) c.id!: c};
  }

  Future<List<Lancamento>> _lancamentosNoPeriodo(
    DateTime de,
    DateTime ate,
  ) async {
    final r = await _db.query(
      'lancamentos',
      where: 'COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?',
      whereArgs: [formatarDataIso(de), formatarDataIso(ate)],
    );
    final existentes = r.map(Lancamento.deMapa).toList();
    final projetados = await ocorrenciasFixasProjetadas(_db, de, ate);
    return [...existentes, ...projetados];
  }

  Future<List<Lancamento>> _lancamentosNoMes(int ano, int mes) =>
      _lancamentosNoPeriodo(inicioDoMes(ano, mes), DateTime(ano, mes + 1, 1));

  /// Gastos (só despesas) de uma categoria por mês, de [mesInicial] a
  /// [mesFinal] (inclusive). [categoriaId] null = "Sem categoria"; categoria
  /// principal inclui as subcategorias; subcategoria soma só ela.
  Future<GastoCategoriaPeriodo> gastoPorCategoria({
    required int? categoriaId,
    required DateTime mesInicial,
    required DateTime mesFinal,
  }) async {
    final i0 = indiceMes(mesInicial);
    final i1 = indiceMes(mesFinal);
    final inicioIndice = i0 <= i1 ? i0 : i1;
    final fimIndice = i0 <= i1 ? i1 : i0;
    final de = dataNoMes(inicioIndice, 1);
    final ate = dataNoMes(fimIndice + 1, 1);
    final categorias = await _carregarCategorias();
    final lancamentos = await _lancamentosNoPeriodo(de, ate);

    final categoriaPai = categoriaId == null ? null : categorias[categoriaId];
    final ehPrincipal = categoriaPai != null && categoriaPai.paiId == null;
    final nome = categoriaId == null
        ? _nomeSemCategoria
        : (categoriaPai?.nome ?? _nomeSemCategoria);

    bool pertence(Lancamento l) {
      if (l.tipo != TipoLancamento.despesa) return false;
      if (categoriaId == null) {
        return l.categoriaId == null || !categorias.containsKey(l.categoriaId);
      }
      if (l.categoriaId == categoriaId) return true;
      if (!ehPrincipal) return false;
      final cat = l.categoriaId == null ? null : categorias[l.categoriaId];
      return cat?.paiId == categoriaId;
    }

    final porMes = <int, int>{
      for (var i = inicioIndice; i <= fimIndice; i++) i: 0,
    };
    for (final l in lancamentos) {
      if (!pertence(l)) continue;
      final i = indiceMes(l.dataEfetiva);
      if (porMes.containsKey(i)) porMes[i] = porMes[i]! + l.valor;
    }

    return GastoCategoriaPeriodo(
      categoriaId: categoriaId,
      nomeCategoria: nome,
      meses: [
        for (var i = inicioIndice; i <= fimIndice; i++)
          GastoMensalCategoria(mes: dataNoMes(i, 1), valor: porMes[i]!),
      ],
    );
  }

  /// Maior parcela de um parcelamento ativo no mês atual (por data efetiva).
  Future<ParcelaAtiva?> maiorParcelaNoMes(DateTime hoje) async {
    final inicio = inicioDoMes(hoje.year, hoje.month);
    final fim = DateTime(hoje.year, hoje.month + 1, 1);
    final r = await _db.rawQuery(
      '''
      SELECT l.*, ca.nome AS cartao_nome, co.nome AS conta_nome
      FROM lancamentos l
      LEFT JOIN cartoes ca ON ca.id = l.cartao_id
      LEFT JOIN contas co ON co.id = l.conta_id
      WHERE l.tipo = ?
        AND l.despesa_fixa = 0
        AND l.parcela IS NOT NULL
        AND l.parcelas > 1
        AND COALESCE(l.fatura, l.data) >= ?
        AND COALESCE(l.fatura, l.data) < ?
      ORDER BY l.valor DESC, l.data DESC, l.id DESC
      LIMIT 1
      ''',
      [
        TipoLancamento.despesa.valor,
        formatarDataIso(inicio),
        formatarDataIso(fim),
      ],
    );
    if (r.isEmpty) return null;
    final linha = r.first;
    final l = Lancamento.deMapa(linha);
    final origem =
        (linha['cartao_nome'] as String?) ?? (linha['conta_nome'] as String?);
    return ParcelaAtiva(
      lancamento: l,
      origemNome: origem,
      restantes: l.parcelas! - l.parcela!,
      noCartao: l.cartaoId != null,
    );
  }

  /// Projeta as faturas dos próximos 24 meses (mês atual incluso) só com o que
  /// já está comprometido: parcelas já criadas e despesas fixas projetadas,
  /// sem novas compras e sem gravar no banco.
  Future<ProjecaoFatura> simularFatura({
    required int valorAlvoCentavos,
    int? cartaoId,
    required DateTime hoje,
  }) async {
    if (valorAlvoCentavos <= 0) {
      throw RegraNegocioException('Informe um valor-alvo maior que zero.');
    }
    const horizonte = ProjecaoFatura.horizonteMeses;
    final inicio = inicioDoMes(hoje.year, hoje.month);
    final indiceBase = indiceMes(inicio);
    final fim = dataNoMes(indiceBase + horizonte, 1);

    final cartaoExiste =
        cartaoId == null ||
        (await _db.query(
          'cartoes',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [cartaoId],
          limit: 1,
        )).isNotEmpty;
    final args = <Object?>[TipoLancamento.despesa.valor];
    var filtro = 'tipo = ? AND cartao_id IS NOT NULL';
    if (cartaoId != null) {
      filtro += ' AND cartao_id = ?';
      args.add(cartaoId);
    }
    final temAlgum = await _db.query(
      'lancamentos',
      columns: ['id'],
      where: filtro,
      whereArgs: args,
      limit: 1,
    );
    final temDados = cartaoExiste && temAlgum.isNotEmpty;

    final totais = List<int>.filled(horizonte, 0);
    final fixos = List<int>.filled(horizonte, 0);
    final porCartao = List<Map<int, int>>.generate(
      horizonte,
      (_) => <int, int>{},
    );

    if (temDados) {
      final existentes = await _db.query(
        'lancamentos',
        where:
            '$filtro AND COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?',
        whereArgs: [
          ...args,
          formatarDataIso(inicio),
          formatarDataIso(fim),
        ],
      );
      final projetados = (await ocorrenciasFixasProjetadas(_db, inicio, fim))
          .where(
            (l) =>
                l.tipo == TipoLancamento.despesa &&
                l.cartaoId != null &&
                (cartaoId == null || l.cartaoId == cartaoId),
          );

      void somar(Lancamento l, {required bool fixo}) {
        final i = indiceMes(l.dataEfetiva) - indiceBase;
        if (i < 0 || i >= horizonte) return;
        totais[i] += l.valor;
        final cid = l.cartaoId!;
        porCartao[i][cid] = (porCartao[i][cid] ?? 0) + l.valor;
        if (fixo) fixos[i] += l.valor;
      }

      for (final linha in existentes) {
        final l = Lancamento.deMapa(linha);
        somar(l, fixo: l.despesaFixa);
      }
      for (final l in projetados) {
        somar(l, fixo: true);
      }
    }

    return ProjecaoFatura(
      valorAlvoCentavos: valorAlvoCentavos,
      cartaoId: cartaoId,
      meses: [
        for (var i = 0; i < horizonte; i++)
          FaturaMesProjetada(
            mes: dataNoMes(indiceBase + i, 1),
            total: totais[i],
            porCartao: Map.unmodifiable(porCartao[i]),
            fixosCartao: fixos[i],
          ),
      ],
      temDadosCartao: temDados,
    );
  }

  /// Compara dois meses: totais de receitas/despesas/saldo e as até 5 maiores
  /// diferenças de despesas por categoria principal (por valor absoluto).
  Future<ComparacaoMeses> compararMeses({
    required DateTime mesA,
    required DateTime mesB,
  }) async {
    final a = inicioDoMes(mesA.year, mesA.month);
    final b = inicioDoMes(mesB.year, mesB.month);
    final primeiro = a.isAfter(b) ? b : a;
    final segundo = a.isAfter(b) ? a : b;
    final categorias = await _carregarCategorias();
    final lancA = await _lancamentosNoMes(primeiro.year, primeiro.month);
    final lancB = primeiro == segundo
        ? lancA
        : await _lancamentosNoMes(segundo.year, segundo.month);

    final totaisA = _totaisDoMes(lancA, categorias);
    final totaisB = _totaisDoMes(lancB, categorias);
    final ids = {...totaisA.despesasPorPai.keys, ...totaisB.despesasPorPai.keys};
    final diferencas = <DiferencaCategoriaMeses>[];
    for (final id in ids) {
      final valorA = totaisA.despesasPorPai[id] ?? 0;
      final valorB = totaisB.despesasPorPai[id] ?? 0;
      if (valorA == valorB) continue;
      final nome =
          totaisA.nomesPais[id] ??
          totaisB.nomesPais[id] ??
          _nomeSemCategoria;
      diferencas.add(
        DiferencaCategoriaMeses(
          categoriaId: id,
          nome: nome,
          valorA: valorA,
          valorB: valorB,
        ),
      );
    }
    diferencas.sort((x, y) {
      final porTamanho = y.diferenca.abs().compareTo(x.diferenca.abs());
      if (porTamanho != 0) return porTamanho;
      return x.nome.toLowerCase().compareTo(y.nome.toLowerCase());
    });

    return ComparacaoMeses(
      mesA: primeiro,
      mesB: segundo,
      receitasA: totaisA.receitas,
      despesasA: totaisA.despesas,
      receitasB: totaisB.receitas,
      despesasB: totaisB.despesas,
      diferencas: diferencas.take(5).toList(),
    );
  }

  _TotaisCategoria _totaisDoMes(
    List<Lancamento> lancamentos,
    Map<int, Categoria> categorias,
  ) {
    final totais = _TotaisCategoria();
    for (final l in lancamentos) {
      if (l.tipo == TipoLancamento.receita) {
        totais.receitas += l.valor;
        continue;
      }
      totais.despesas += l.valor;
      final (id, nome) = _categoriaPai(l, categorias);
      totais.despesasPorPai[id] = (totais.despesasPorPai[id] ?? 0) + l.valor;
      totais.nomesPais[id] = nome;
    }
    return totais;
  }

  /// Total de despesas por categoria principal no período (chave 0 = "Sem
  /// categoria"), incluindo fixos projetados. Somente leitura.
  Future<Map<int, int>> gastosPorCategoriaPaiNoPeriodo({
    required DateTime mesInicial,
    required DateTime mesFinal,
  }) async {
    final i0 = indiceMes(mesInicial);
    final i1 = indiceMes(mesFinal);
    final inicioIndice = i0 <= i1 ? i0 : i1;
    final fimIndice = i0 <= i1 ? i1 : i0;
    final de = dataNoMes(inicioIndice, 1);
    final ate = dataNoMes(fimIndice + 1, 1);
    final categorias = await _carregarCategorias();
    final lancamentos = await _lancamentosNoPeriodo(de, ate);
    return _totaisDoMes(lancamentos, categorias).despesasPorPai;
  }

  /// Uso (soma dos valores lançados, despesas e receitas) por categoria nos
  /// últimos [meses] meses até [hoje], incluindo fixos projetados. Somente
  /// leitura.
  Future<Map<int, int>> usoPorCategoriaNosUltimosMeses({
    required DateTime hoje,
    int meses = 6,
  }) async {
    final fimIndice = indiceMes(inicioDoMes(hoje.year, hoje.month));
    final de = dataNoMes(fimIndice - (meses - 1), 1);
    final ate = dataNoMes(fimIndice + 1, 1);
    final lancamentos = await _lancamentosNoPeriodo(de, ate);
    final uso = <int, int>{};
    for (final l in lancamentos) {
      final id = l.categoriaId;
      if (id == null) continue;
      uso[id] = (uso[id] ?? 0) + l.valor;
    }
    return uso;
  }

  (int, String) _categoriaPai(
    Lancamento l,
    Map<int, Categoria> categorias,
  ) {
    final cat = l.categoriaId == null ? null : categorias[l.categoriaId];
    if (cat == null) return (0, _nomeSemCategoria);
    final paiId = cat.paiId ?? cat.id!;
    final nome = categorias[paiId]?.nome ?? cat.nome;
    return (paiId, nome);
  }

  /// Resumo do mês para o texto determinístico (só totais e categorias
  /// principais das despesas/receitas; sem gráficos e sem materializar fixos).
  Future<Relatorio> resumoMes(int ano, int mes) async {
    final lancamentos = await _lancamentosNoMes(ano, mes);
    final categorias = await _carregarCategorias();
    final despesas = _agruparResumo(
      lancamentos,
      categorias,
      TipoLancamento.despesa,
    );
    final receitas = _agruparResumo(
      lancamentos,
      categorias,
      TipoLancamento.receita,
    );
    final totalDespesas = despesas.fold(0, (s, c) => s + c.valor);
    final totalReceitas = receitas.fold(0, (s, c) => s + c.valor);
    final grafico = RelGrafico(const [], const []);
    final evolucao = RelEvolucao(grafico, grafico, grafico);
    return Relatorio(
      despesas: despesas,
      receitas: receitas,
      totalDespesas: totalDespesas,
      totalReceitas: totalReceitas,
      evolucaoDespesas: evolucao,
      evolucaoReceitas: evolucao,
    );
  }

  List<RelCategoria> _agruparResumo(
    List<Lancamento> lancamentos,
    Map<int, Categoria> categorias,
    TipoLancamento tipo,
  ) {
    final valores = <int, int>{};
    final pais = <int, Categoria?>{};
    var total = 0;
    for (final l in lancamentos) {
      if (l.tipo != tipo) continue;
      total += l.valor;
      final (paiId, _) = _categoriaPai(l, categorias);
      valores[paiId] = (valores[paiId] ?? 0) + l.valor;
      final cat = l.categoriaId == null ? null : categorias[l.categoriaId];
      pais[paiId] = cat == null
          ? null
          : (cat.paiId == null ? cat : categorias[cat.paiId]);
    }
    final itens = valores.entries.map((e) {
      final cat = pais[e.key];
      return RelCategoria(
        id: e.key,
        nome: cat?.nome ?? _nomeSemCategoria,
        icone: cat?.icone ?? _iconeSemCategoria,
        cor: cat?.cor ?? _corSemCategoria,
        valor: e.value,
        percentual: total > 0 ? (e.value / total * 10000).round() / 100 : 0,
        subItens: const [],
      );
    }).toList()
      ..sort((a, b) {
        final porValor = b.valor.compareTo(a.valor);
        if (porValor != 0) return porValor;
        return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
      });
    return itens;
  }
}

class _TotaisCategoria {
  int receitas = 0;
  int despesas = 0;
  final Map<int, int> despesasPorPai = {};
  final Map<int, String> nomesPais = {};
}
