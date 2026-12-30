import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'banco.dart';

class MovimentacaoFatura {
  const MovimentacaoFatura({
    required this.faturaEfetiva,
    required this.faturaAnterior,
    this.serie,
    this.mesExcluido,
  });

  final DateTime faturaEfetiva;
  final DateTime? faturaAnterior;
  final int? serie;
  final String? mesExcluido;
}

class RegraNegocioException implements Exception {
  RegraNegocioException(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

const _mesesRecorrenciaFixa = 24;

DateTime inicioDoMes(int ano, int mes) => DateTime(ano, mes, 1);

DateTime somarMeses(DateTime d, int meses) {
  final alvo = DateTime(d.year, d.month + meses, 1);
  final dia = d.day.clamp(1, diasNoMes(alvo.year, alvo.month));
  return DateTime(alvo.year, alvo.month, dia);
}

int diasNoMes(int ano, int mes) => DateTime(ano, mes + 1, 0).day;

String _iso(DateTime d) => formatarDataIso(d);

class Repositorio {
  Repositorio(this.db);
  final Database db;

  static Future<Repositorio> criar() async => Repositorio(await Banco.abrir());

  // ---------- Usuário ----------

  Future<Usuario> obterUsuario() async {
    final r = await db.query('usuario', limit: 1);
    return Usuario(
      nomeExibicao: r.first['nome_exibicao'] as String,
      email: r.first['email'] as String,
    );
  }

  Future<void> salvarUsuario(Usuario u) => db.update('usuario', {
    'nome_exibicao': u.nomeExibicao.trim(),
    'email': u.email.trim(),
  }, where: 'id = 1');

  // ---------- Preferências ----------

  Future<String?> obterPreferencia(String chave) async {
    final r = await db.query(
      'preferencias',
      where: 'chave = ?',
      whereArgs: [chave],
    );
    return r.isEmpty ? null : r.first['valor'] as String;
  }

  Future<void> salvarPreferencia(String chave, String valor) => db.insert(
    'preferencias',
    {'chave': chave, 'valor': valor},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  // ---------- Contas ----------

  Future<List<Conta>> listarContas({bool incluirArquivadas = false}) async {
    final r = await db.query(
      'contas',
      where: incluirArquivadas ? null : 'arquivada = 0',
      orderBy: 'arquivada, nome COLLATE NOCASE',
    );
    return r.map(Conta.deMapa).toList();
  }

  Future<void> salvarConta(Conta c) async {
    if (c.id == null) {
      await db.insert('contas', c.paraMapa());
    } else {
      await db.update(
        'contas',
        {'nome': c.nome, 'saldo_inicial': c.saldoInicial},
        where: 'id = ?',
        whereArgs: [c.id],
      );
    }
  }

  Future<void> definirContaArquivada(int id, bool arquivada) => db.update(
    'contas',
    {'arquivada': arquivada ? 1 : 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> excluirConta(int id) async {
    final emUso = await db.rawQuery(
      'SELECT 1 FROM lancamentos WHERE conta_id = ? LIMIT 1',
      [id],
    );
    if (emUso.isNotEmpty) {
      throw RegraNegocioException(
        'Não é possível excluir: conta já utilizada em lançamentos.',
      );
    }
    await db.delete('contas', where: 'id = ?', whereArgs: [id]);
  }

  Future<Set<int>> contasExcluiveis() async {
    final r = await db.rawQuery('''
      SELECT id FROM contas c WHERE NOT EXISTS (
        SELECT 1 FROM lancamentos l WHERE l.conta_id = c.id)''');
    return r.map((e) => e['id'] as int).toSet();
  }

  // ---------- Cartões ----------

  Future<List<Cartao>> listarCartoes({bool incluirArquivados = true}) async {
    final r = await db.query(
      'cartoes',
      where: incluirArquivados ? null : 'arquivado = 0',
      orderBy: 'arquivado, nome COLLATE NOCASE',
    );
    return r.map(Cartao.deMapa).toList();
  }

  Future<void> salvarCartao(Cartao c) async {
    if (c.id == null) {
      await db.insert('cartoes', c.paraMapa());
    } else {
      await db.update(
        'cartoes',
        {
          'nome': c.nome,
          'cor': c.cor,
          'dia_fechamento': c.diaFechamento,
          'dia_vencimento': c.diaVencimento,
        },
        where: 'id = ?',
        whereArgs: [c.id],
      );
    }
  }

  Future<void> definirCartaoArquivado(int id, bool arquivado) => db.update(
    'cartoes',
    {'arquivado': arquivado ? 1 : 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> excluirCartao(int id) async {
    final emUso = await db.rawQuery(
      'SELECT 1 FROM lancamentos WHERE cartao_id = ? LIMIT 1',
      [id],
    );
    if (emUso.isNotEmpty) {
      throw RegraNegocioException(
        'Não é possível excluir: cartão já utilizado em lançamentos.',
      );
    }
    await db.delete('cartoes', where: 'id = ?', whereArgs: [id]);
  }

  Future<Set<int>> cartoesExcluiveis() async {
    final r = await db.rawQuery('''
      SELECT id FROM cartoes c WHERE NOT EXISTS (
        SELECT 1 FROM lancamentos l WHERE l.cartao_id = c.id)''');
    return r.map((e) => e['id'] as int).toSet();
  }

  // ---------- Categorias ----------

  /// Categorias principais ativas do tipo, com as subcategorias ativas.
  Future<List<Categoria>> listarCategorias(TipoCategoria tipo) async {
    final r = await db.query(
      'categorias',
      where: 'arquivada = 0 AND tipo = ?',
      whereArgs: [tipo.valor],
      orderBy: 'nome COLLATE NOCASE',
    );
    final todas = r.map(Categoria.deMapa).toList();
    final pais = todas.where((c) => c.paiId == null).toList();
    for (final pai in pais) {
      pai.subcategorias = todas.where((c) => c.paiId == pai.id).toList();
    }
    return pais;
  }

  Future<List<Categoria>> listarTodasCategoriasAtivas() async {
    final r = await db.query(
      'categorias',
      where: 'arquivada = 0',
      orderBy: 'nome COLLATE NOCASE',
    );
    return r.map(Categoria.deMapa).toList();
  }

  Future<List<Categoria>> listarCategoriasArquivadas(TipoCategoria tipo) async {
    final r = await db.query(
      'categorias',
      where: 'arquivada = 1 AND tipo = ?',
      whereArgs: [tipo.valor],
      orderBy: 'nome COLLATE NOCASE',
    );
    return r.map(Categoria.deMapa).toList();
  }

  Future<void> salvarCategoria(Categoria c) async {
    if (c.id == null) {
      c.ehPadrao = false;
      await db.insert('categorias', c.paraMapa());
    } else {
      await db.update(
        'categorias',
        {'nome': c.nome, 'icone': c.icone, 'cor': c.cor},
        where: 'id = ?',
        whereArgs: [c.id],
      );
    }
  }

  Future<void> arquivarCategoria(int id) => db.update(
    'categorias',
    {'arquivada': 1},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> reativarCategoria(int id) async {
    final r = await db.rawQuery(
      '''
      SELECT c.arquivada AS a, p.arquivada AS pa FROM categorias c
      LEFT JOIN categorias p ON p.id = c.pai_id WHERE c.id = ?''',
      [id],
    );
    if (r.isEmpty) throw RegraNegocioException('Categoria não encontrada.');
    if (r.first['pa'] == 1) {
      throw RegraNegocioException(
        'Reative a categoria principal antes de reativar esta sub-categoria.',
      );
    }
    await db.update(
      'categorias',
      {'arquivada': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> excluirCategoria(int id) async {
    final r = await db.query('categorias', where: 'id = ?', whereArgs: [id]);
    if (r.isEmpty) throw RegraNegocioException('Categoria não encontrada.');
    final cat = Categoria.deMapa(r.first);
    if (cat.ehPadrao || nomesCategoriasPadrao.contains(cat.nome)) {
      throw RegraNegocioException(
        'Categorias padrão do sistema não podem ser excluídas.',
      );
    }
    final emUso = await db.rawQuery(
      'SELECT 1 FROM lancamentos WHERE categoria_id = ? LIMIT 1',
      [id],
    );
    if (emUso.isNotEmpty) {
      throw RegraNegocioException(
        'Não é possível excluir: categoria já utilizada em lançamentos.',
      );
    }
    final subs = await db.rawQuery(
      'SELECT 1 FROM categorias WHERE pai_id = ? LIMIT 1',
      [id],
    );
    if (subs.isNotEmpty) {
      throw RegraNegocioException(
        'Exclua as sub-categorias antes de excluir esta categoria.',
      );
    }
    await db.delete('categorias', where: 'id = ?', whereArgs: [id]);
  }

  Future<Set<int>> categoriasExcluiveis() async {
    final r = await db.rawQuery('''
      SELECT c.id, c.nome, c.eh_padrao FROM categorias c
      WHERE NOT EXISTS (SELECT 1 FROM lancamentos l WHERE l.categoria_id = c.id)
        AND NOT EXISTS (SELECT 1 FROM categorias s WHERE s.pai_id = c.id)''');
    return r
        .where(
          (e) =>
              e['eh_padrao'] != 1 && !nomesCategoriasPadrao.contains(e['nome']),
        )
        .map((e) => e['id'] as int)
        .toSet();
  }

  // ---------- Lançamentos ----------

  Future<(int receitas, int despesas)> totaisMes(int ano, int mes) async {
    await garantirRecorrenciasFixasNoMes(ano, mes);
    final ini = inicioDoMes(ano, mes);
    final fim = DateTime(ano, mes + 1, 1);
    final r = await db.rawQuery(
      '''
      SELECT tipo, SUM(valor) AS total FROM lancamentos
      WHERE COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?
      GROUP BY tipo''',
      [_iso(ini), _iso(fim)],
    );
    int soma(TipoLancamento t) => r
        .where((e) => e['tipo'] == t.valor)
        .fold(0, (a, e) => a + (e['total'] as int));
    return (soma(TipoLancamento.receita), soma(TipoLancamento.despesa));
  }

  Future<LancamentosMes> listarLancamentos(
    int ano,
    int mes,
    String? filtro,
  ) async {
    final ini = inicioDoMes(ano, mes);
    final fim = DateTime(ano, mes + 1, 1);
    await garantirRecorrenciasFixasNoMes(ano, mes);

    final r = await db.rawQuery(
      '''
      SELECT l.*,
        c.nome AS cat_nome, c.icone AS cat_icone, c.cor AS cat_cor,
        co.nome AS conta_nome, ca.nome AS cartao_nome
      FROM lancamentos l
      LEFT JOIN categorias c ON c.id = l.categoria_id
      LEFT JOIN contas co ON co.id = l.conta_id
      LEFT JOIN cartoes ca ON ca.id = l.cartao_id
      WHERE COALESCE(l.fatura, l.data) >= ? AND COALESCE(l.fatura, l.data) < ?
      ORDER BY l.data ASC, l.id ASC''',
      [_iso(ini), _iso(fim)],
    );

    final termo = filtro?.trim().toLowerCase();
    final itens = <LancamentoItem>[];
    for (final m in r) {
      final l = Lancamento.deMapa(m);
      final catNome = m['cat_nome'] as String?;
      final contaNome = m['conta_nome'] as String?;
      final cartaoNome = m['cartao_nome'] as String?;
      if (termo != null && termo.isNotEmpty) {
        final bate =
            l.descricao.toLowerCase().contains(termo) ||
            (catNome?.toLowerCase().contains(termo) ?? false) ||
            (contaNome?.toLowerCase().contains(termo) ?? false) ||
            (cartaoNome?.toLowerCase().contains(termo) ?? false);
        if (!bate) continue;
      }
      itens.add(
        LancamentoItem(
          lancamento: l,
          icone: (m['cat_icone'] as String?) ?? 'bi-arrow-left-right',
          cor: (m['cat_cor'] as String?) ?? '#64748b',
          contaNome: contaNome ?? cartaoNome,
          subDescricao: cartaoNome,
        ),
      );
    }

    return LancamentosMes(
      itens: itens,
      resumo: await _calcularResumo(ini, fim),
    );
  }

  Future<ResumoMensal> _calcularResumo(DateTime ini, DateTime fim) async {
    final ant = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN confirmado = 1 THEN CASE tipo WHEN 2 THEN valor WHEN 1 THEN -valor ELSE 0 END ELSE 0 END), 0) AS realizado,
        COALESCE(SUM(CASE tipo WHEN 2 THEN valor WHEN 1 THEN -valor ELSE 0 END), 0) AS previsto
      FROM lancamentos WHERE COALESCE(fatura, data) < ?''',
      [_iso(ini)],
    );
    final mes = await db.rawQuery(
      '''
      SELECT tipo, confirmado, SUM(valor) AS total FROM lancamentos
      WHERE COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?
      GROUP BY tipo, confirmado''',
      [_iso(ini), _iso(fim)],
    );

    int soma(TipoLancamento t, {required bool apenasConfirmados}) => mes
        .where(
          (e) =>
              e['tipo'] == t.valor &&
              (!apenasConfirmados || e['confirmado'] == 1),
        )
        .fold(0, (a, e) => a + (e['total'] as int));

    return ResumoMensal(
      saldoAnterior: ant.first['realizado'] as int,
      saldoAnteriorPrevisto: ant.first['previsto'] as int,
      receitaRealizada: soma(TipoLancamento.receita, apenasConfirmados: true),
      receitaPrevista: soma(TipoLancamento.receita, apenasConfirmados: false),
      despesaRealizada: soma(TipoLancamento.despesa, apenasConfirmados: true),
      despesaPrevista: soma(TipoLancamento.despesa, apenasConfirmados: false),
    );
  }

  Future<Lancamento?> obterLancamento(int id) async {
    final r = await db.query('lancamentos', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Lancamento.deMapa(r.first);
  }

  /// Forma de pagamento de despesa mais usada no mês anterior (ou no atual).
  Future<(int? contaId, int? cartaoId)> formaPagamentoDespesaPreferida() async {
    final hoje = DateTime.now();
    final atual = DateTime(hoje.year, hoje.month, 1);
    final anterior = DateTime(hoje.year, hoje.month - 1, 1);
    final pref = await _formaMaisUsada(anterior, atual);
    if (pref.$1 != null || pref.$2 != null) return pref;
    return _formaMaisUsada(atual, DateTime(hoje.year, hoje.month + 1, 1));
  }

  Future<(int?, int?)> _formaMaisUsada(DateTime ini, DateTime fim) async {
    final args = [_iso(ini), _iso(fim)];
    final contas = await db.rawQuery('''
      SELECT conta_id AS id, COUNT(*) AS n FROM lancamentos
      WHERE tipo = 1 AND data >= ? AND data < ? AND conta_id IS NOT NULL
      GROUP BY conta_id ORDER BY n DESC, conta_id DESC LIMIT 1''', args);
    final cartoes = await db.rawQuery('''
      SELECT cartao_id AS id, COUNT(*) AS n FROM lancamentos
      WHERE tipo = 1 AND data >= ? AND data < ? AND cartao_id IS NOT NULL
      GROUP BY cartao_id ORDER BY n DESC, cartao_id DESC LIMIT 1''', args);

    if (contas.isEmpty && cartoes.isEmpty) return (null, null);

    if (cartoes.isEmpty ||
        (contas.isNotEmpty &&
            (contas.first['n'] as int) >= (cartoes.first['n'] as int))) {
      final id = contas.first['id'] as int;
      final ok = await db.query(
        'contas',
        where: 'id = ? AND arquivada = 0',
        whereArgs: [id],
      );
      return ok.isNotEmpty ? (id, null) : (null, null);
    }
    final id = cartoes.first['id'] as int;
    final ok = await db.query(
      'cartoes',
      where: 'id = ? AND arquivado = 0',
      whereArgs: [id],
    );
    return ok.isNotEmpty ? (null, id) : (null, null);
  }

  Future<Map<int, Cartao>> _cartoesPorId(DatabaseExecutor e) async => {
    for (final c in (await e.query('cartoes')).map(Cartao.deMapa)) c.id!: c,
  };

  /// Define a fatura de uma compra de cartão (null sem cartão ou sem
  /// fechamento/vencimento configurados no cartão).
  void _definirFatura(Lancamento l, Map<int, Cartao> cartoes) {
    final cartao = l.cartaoId == null ? null : cartoes[l.cartaoId];
    l.fatura = cartao == null ? null : faturaDe(cartao, l.data);
  }

  /// Ocorrências posteriores da mesma série (fixo ou parcelas), já gravadas.
  Future<List<Lancamento>> _posteriores(
    DatabaseExecutor e,
    Lancamento ref,
  ) async {
    if (ref.id == null || ref.serie == null) return [];
    final r = ref.parcela != null
        ? await e.query(
            'lancamentos',
            where: 'serie = ? AND parcela > ? AND id != ?',
            whereArgs: [ref.serie, ref.parcela, ref.id],
          )
        : await e.query(
            'lancamentos',
            where: 'serie = ? AND data > ? AND id != ?',
            whereArgs: [ref.serie, _iso(ref.data), ref.id],
          );
    return r.map(Lancamento.deMapa).toList();
  }

  /// Número para uma série nova.
  Future<int> _novaSerie(DatabaseExecutor e) async {
    final r = await e.rawQuery(
      'SELECT COALESCE(MAX(serie), 0) + 1 AS n FROM lancamentos',
    );
    return r.first['n'] as int;
  }

  /// Se o lançamento tem ocorrências seguintes (fixo ou parcelas) a que a
  /// edição possa se estender.
  Future<bool> temOcorrenciasPosteriores(int id) async {
    final l = await obterLancamento(id);
    return l != null && (await _posteriores(db, l)).isNotEmpty;
  }

  /// Leva às ocorrências seguintes de [antigo] o que mudou em [novo].
  Future<void> _aplicarNosProximos(
    DatabaseExecutor txn,
    Lancamento antigo,
    Lancamento novo, {
    bool manterFaturaInformada = false,
  }) async {
    final seguintes = await _posteriores(txn, antigo);

    // Deixou de ser fixo: não repete mais daqui em diante.
    if (antigo.despesaFixa && !novo.despesaFixa) {
      for (final o in seguintes) {
        await txn.delete('lancamentos', where: 'id = ?', whereArgs: [o.id]);
      }
      return; // a exclusão da série é registrada ao gravar este item
    }

    final cartoes = await _cartoesPorId(txn);
    final mudouData = formatarDataIso(novo.data) != formatarDataIso(antigo.data);
    final deslocamento = _indiceMes(novo.data) - _indiceMes(antigo.data);
    final mudouOrigem =
        novo.contaId != antigo.contaId || novo.cartaoId != antigo.cartaoId;
    final cartaoNovo = novo.cartaoId == null ? null : cartoes[novo.cartaoId];
    final faturaBaseNovo = (mudouData || mudouOrigem) && cartaoNovo != null
        ? faturaDe(cartaoNovo, novo.data)
        : null;
    final deslocamentoFatura = manterFaturaInformada
        ? _indiceMes(novo.dataEfetiva) - _indiceMes(antigo.dataEfetiva)
        : 0;
    final mudouFatura = deslocamentoFatura != 0;

    for (final o in seguintes) {
      if (novo.descricao != antigo.descricao) o.descricao = novo.descricao;
      if (novo.valor != antigo.valor) o.valor = novo.valor;
      if (novo.tipo != antigo.tipo) o.tipo = novo.tipo;
      if (novo.categoriaId != antigo.categoriaId) {
        o.categoriaId = novo.categoriaId;
      }
      if (novo.observacao != antigo.observacao) o.observacao = novo.observacao;
      // "Pago" é de cada ocorrência: não se estende aos próximos.
      if (mudouOrigem) {
        o
          ..contaId = novo.contaId
          ..cartaoId = novo.cartaoId;
      }
      if (mudouData) {
        o.data = _dataNoMes(_indiceMes(o.data) + deslocamento, novo.data.day);
      }
      _normalizarPagamento(o);
      if (mudouData || mudouOrigem) {
        if (cartaoNovo != null && faturaBaseNovo != null) {
          final meses = _indiceMes(o.data) - _indiceMes(novo.data);
          o.fatura = faturaDeslocada(cartaoNovo, faturaBaseNovo, meses);
        } else {
          o.fatura = null;
        }
      } else if (mudouFatura && o.cartaoId != null) {
        o.fatura = deslocarFatura(o, cartoes[o.cartaoId], deslocamentoFatura);
      }
      await txn.update(
        'lancamentos',
        o.paraMapa(),
        where: 'id = ?',
        whereArgs: [o.id],
      );
    }

    // Série de fixo empurrada para meses à frente: os meses que ficaram
    // vazios (além do de origem, tratado ao gravar este item) não voltam.
    final deslocamentoEfetivo =
        mudouFatura ? deslocamentoFatura : deslocamento;
    if (antigo.despesaFixa && deslocamentoEfetivo > 1) {
      for (var k = 1; k < deslocamentoEfetivo; k++) {
        await _registrarExclusao(
          txn,
          antigo,
          somarMeses(antigo.dataEfetiva, k),
          proximos: false,
        );
      }
    }
  }

  static int _indiceMes(DateTime d) => d.year * 12 + d.month - 1;

  /// Data no mês de índice [indice] ([_indiceMes]), no [dia] (limitado ao
  /// último dia do mês).
  static DateTime _dataNoMes(int indice, int dia) {
    final ano = indice ~/ 12;
    final mes = indice % 12 + 1;
    final ultimo = DateTime(ano, mes + 1, 0).day;
    return DateTime(ano, mes, dia < ultimo ? dia : ultimo);
  }

  /// Salva o lançamento. Com [proximos], o que mudou nesta edição (qualquer
  /// campo, exceto "pago") também vale para as ocorrências seguintes da série; o que não
  /// mudou fica como está em cada uma. Data: os próximos recebem o novo dia
  /// (e o mesmo deslocamento de meses). Fixo que deixa de ser fixo: os
  /// próximos são excluídos e a série termina.
  Future<void> salvarLancamento(
    Lancamento model, {
    bool proximos = false,
    bool manterFaturaInformada = false,
  }) async {
    await db.transaction((txn) async {
      final cartoes = await _cartoesPorId(txn);
      if (model.id != null) {
        final antigo = await txn.query(
          'lancamentos',
          where: 'id = ?',
          whereArgs: [model.id],
        );
        final anterior = antigo.isEmpty ? null : Lancamento.deMapa(antigo.first);
        final atual = _normalizarPagamento(model.copiar());
        final ehParcela =
            (anterior != null &&
                (anterior.parcela != null || (anterior.parcelas ?? 1) > 1)) ||
            atual.parcela != null ||
            (atual.parcelas ?? 1) > 1;
        if (ehParcela && atual.despesaFixa) {
          throw RegraNegocioException(
            'Lançamento parcelado não pode ser marcado como fixo.',
          );
        }
        if (proximos && anterior != null) {
          await _aplicarNosProximos(
            txn,
            anterior,
            atual,
            manterFaturaInformada: manterFaturaInformada,
          );
        }
        // Virou fixo: série própria. Deixou de ser fixo (e não é parcela): sai.
        if (atual.despesaFixa && atual.serie == null) {
          atual.serie = await _novaSerie(txn);
        } else if (!atual.despesaFixa && atual.parcela == null) {
          atual.serie = null;
        }
        // Mesmo cartão e mesma data: mantém a fatura já gravada (ex.: importada).
        if (!manterFaturaInformada) {
          final mantem =
              anterior != null &&
              anterior.fatura != null &&
              anterior.cartaoId == atual.cartaoId &&
              formatarDataIso(anterior.data) == formatarDataIso(atual.data);
          if (mantem) {
            atual.fatura = anterior.fatura;
          } else {
            _definirFatura(atual, cartoes);
          }
        }
        // Fixo que saiu da série ou mudou de mês: o mês de origem não deve
        // ser recriado pela série.
        if (anterior != null &&
            anterior.despesaFixa &&
            (!atual.despesaFixa ||
                _mes(atual.dataEfetiva) != _mes(anterior.dataEfetiva))) {
          await _registrarExclusao(
            txn,
            anterior,
            anterior.dataEfetiva,
            proximos: proximos && !atual.despesaFixa,
          );
        }
        await txn.update(
          'lancamentos',
          atual.paraMapa(),
          where: 'id = ?',
          whereArgs: [model.id],
        );
      } else if ((model.parcelas ?? 1) > 1) {
        if (model.despesaFixa) {
          throw RegraNegocioException(
            'Lançamento parcelado não pode ser marcado como fixo.',
          );
        }
        final total = model.parcelas!;
        if (total < 2 || total > 120) {
          throw RegraNegocioException('Informe entre 2 e 120 parcelas.');
        }
        final serie = await _novaSerie(txn);
        final base = _normalizarPagamento(model.copiar());
        final cartao = base.cartaoId == null ? null : cartoes[base.cartaoId];
        final faturaBase = cartao == null ? null : faturaDe(cartao, base.data);
        for (var n = 1; n <= total; n++) {
          final l = base.copiar();
          l.despesaFixa = false;
          l.parcelas = total;
          l.parcela = n;
          l.serie = serie;
          l.valor = _valorDaParcela(model.valor, n, total);
          l.data = somarMeses(model.data, n - 1);
          l.descricao = model.descricao.trim();
          l.confirmado = n == 1 && model.confirmado;
          l.fatura = (cartao != null && faturaBase != null)
              ? faturaDeslocada(cartao, faturaBase, n - 1)
              : null;
          await txn.insert('lancamentos', l.paraMapa());
        }
      } else if (model.despesaFixa) {
        final serie = await _novaSerie(txn);
        final base = _normalizarPagamento(model.copiar());
        final cartao = base.cartaoId == null ? null : cartoes[base.cartaoId];
        final faturaBase = cartao == null ? null : faturaDe(cartao, base.data);
        for (var mes = 0; mes < _mesesRecorrenciaFixa; mes++) {
          final l = base.copiar();
          l.despesaFixa = true;
          l.parcelas = null;
          l.parcela = null;
          l.serie = serie;
          l.data = somarMeses(model.data, mes);
          l.confirmado = mes == 0 && model.confirmado;
          l.fatura = (cartao != null && faturaBase != null)
              ? faturaDeslocada(cartao, faturaBase, mes)
              : null;
          await txn.insert('lancamentos', l.paraMapa());
        }
      } else {
        final l = _normalizarPagamento(model.copiar());
        if ((model.parcelas ?? 1) <= 1) l.parcelas = null;
        l
          ..parcela = null
          ..serie = null;
        _definirFatura(l, cartoes);
        await txn.insert('lancamentos', l.paraMapa());
      }
    });
  }

  /// Regras de origem do pagamento (conta x cartão) por tipo.
  Lancamento _normalizarPagamento(Lancamento l) {
    if (l.tipo == TipoLancamento.despesa) {
      if (l.cartaoId != null) {
        l.contaId = null;
      } else {
        l.cartaoId = null;
      }
    } else if (l.tipo == TipoLancamento.receita) {
      l.cartaoId = null;
    }
    return l;
  }

  int _valorDaParcela(int total, int numero, int qtd) {
    final base = (total / qtd).round();
    return numero < qtd ? base : total - base * (qtd - 1);
  }

  Future<void> garantirRecorrenciasFixasNoMes(int ano, int mes) async {
    final alvoIndice = _indiceMes(inicioDoMes(ano, mes));

    await db.transaction((txn) async {
      final r = await txn.query(
        'lancamentos',
        where:
            'despesa_fixa = 1 AND parcela IS NULL AND (parcelas IS NULL OR parcelas <= 1)',
      );
      if (r.isEmpty) return;

      final mesesExcluidos = <int, Set<String>>{};
      final encerramentos = <int, String>{};
      for (final e in await txn.query('recorrencias_excluidas')) {
        final serie = e['serie'] as int;
        final mesExcluido = e['mes'] as String;
        if (e['proximos'] == 1) {
          final atual = encerramentos[serie];
          if (atual == null || mesExcluido.compareTo(atual) < 0) {
            encerramentos[serie] = mesExcluido;
          }
        } else {
          mesesExcluidos.putIfAbsent(serie, () => <String>{}).add(mesExcluido);
        }
      }

      final grupos = <int, List<Lancamento>>{};
      for (final l in r.map(Lancamento.deMapa)) {
        if (l.serie != null) grupos.putIfAbsent(l.serie!, () => []).add(l);
      }
      if (grupos.isEmpty) return;

      final cartoes = await _cartoesPorId(txn);

      for (final MapEntry(key: serie, value: grupo) in grupos.entries) {
        grupo.sort((a, b) => a.dataEfetiva.compareTo(b.dataEfetiva));
        // Datas a partir da 1ª ocorrência (mantém o dia do mês); o resto vem
        // da ocorrência mais recente (edições "este e os próximos").
        final inicio = grupo.first;
        final modelo = grupo.last;
        final inicioIndice = _indiceMes(inicio.dataEfetiva);
        // Recorrência só segue para a frente: nada antes do início.
        if (alvoIndice < inicioIndice) continue;

        final existentes = {for (final l in grupo) _mes(l.dataEfetiva)};
        final excluidosDaSerie = mesesExcluidos[serie];
        final encerramento = encerramentos[serie];
        final cartaoModelo = modelo.cartaoId == null
            ? null
            : cartoes[modelo.cartaoId];
        final faturaRef = modelo.cartaoId == null
            ? null
            : (modelo.fatura ?? inicio.fatura);

        for (var idx = inicioIndice; idx <= alvoIndice; idx++) {
          final mesIso = _mes(DateTime(idx ~/ 12, idx % 12 + 1, 1));
          if (encerramento != null && mesIso.compareTo(encerramento) >= 0) {
            break;
          }
          if (existentes.contains(mesIso) ||
              (excluidosDaSerie?.contains(mesIso) ?? false)) {
            continue;
          }

          DateTime? fatura;
          if (faturaRef != null) {
            final deslocFatura = idx - _indiceMes(faturaRef);
            fatura = (cartaoModelo != null && cartaoModelo.temFatura)
                ? faturaDeslocada(cartaoModelo, faturaRef, deslocFatura)
                : somarMeses(faturaRef, deslocFatura);
          }

          final novo = Lancamento(
            descricao: modelo.descricao,
            valor: modelo.valor,
            data: somarMeses(inicio.data, idx - inicioIndice),
            fatura: fatura,
            tipo: modelo.tipo,
            contaId: modelo.contaId,
            cartaoId: modelo.cartaoId,
            categoriaId: modelo.categoriaId,
            observacao: modelo.observacao,
            confirmado: false,
            despesaFixa: true,
            serie: serie,
          );
          await txn.insert('lancamentos', novo.paraMapa());
          existentes.add(mesIso);
        }
      }
    });
  }

  static String _mes(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  /// Registra que o mês [mes] (e, com [proximos], os seguintes) da série de
  /// [l] foi excluído, para não ser recriado.
  Future<void> _registrarExclusao(
    DatabaseExecutor e,
    Lancamento l,
    DateTime mes, {
    required bool proximos,
  }) async {
    if (l.serie == null) return;
    await e.insert('recorrencias_excluidas', {
      'serie': l.serie,
      'mes': _mes(mes),
      'proximos': proximos ? 1 : 0,
    });
  }

  /// Marca como pagas todas as compras pendentes do cartão no mês.
  /// Devolve os ids alterados (para permitir desfazer).
  Future<List<int>> pagarFaturaDoMes(int cartaoId, int ano, int mes) async {
    final ini = inicioDoMes(ano, mes);
    final fim = DateTime(ano, mes + 1, 1);
    return db.transaction((txn) async {
      final pendentes = await txn.query(
        'lancamentos',
        columns: ['id'],
        where:
            'cartao_id = ? AND confirmado = 0 AND '
            'COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?',
        whereArgs: [cartaoId, _iso(ini), _iso(fim)],
      );
      final ids = pendentes.map((r) => r['id'] as int).toList();
      for (final id in ids) {
        await txn.update(
          'lancamentos',
          {'confirmado': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      return ids;
    });
  }

  /// Volta a pendente os lançamentos informados (desfaz [pagarFaturaDoMes]).
  Future<void> marcarPendentes(List<int> ids) async {
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.update(
          'lancamentos',
          {'confirmado': 0},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  /// Move uma compra de cartão para a próxima fatura (+1) ou anterior (-1),
  /// preservando a data da compra. Para despesas fixas, registra o mês de
  /// origem como excluído para evitar duplicação ao revisitar o mês.
  Future<MovimentacaoFatura> moverParaFatura(int id, int meses) async {
    if (meses == 0) {
      throw RegraNegocioException('Deslocamento de fatura inválido.');
    }
    return db.transaction((txn) async {
      final r = await txn.query(
        'lancamentos',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (r.isEmpty) {
        throw RegraNegocioException('Lançamento não encontrado.');
      }
      final l = Lancamento.deMapa(r.first);
      if (l.cartaoId == null) {
        throw RegraNegocioException(
          'Apenas despesas no cartão podem ser movidas entre faturas.',
        );
      }

      final cartoes = await _cartoesPorId(txn);
      final novaFatura = deslocarFatura(l, cartoes[l.cartaoId], meses);
      final faturaAnterior = l.fatura;
      final mesOrigem = _mes(l.dataEfetiva);
      final mesDestino = _mes(novaFatura ?? l.data);

      String? mesExcluido;
      if (l.despesaFixa && l.serie != null && mesDestino != mesOrigem) {
        final jaExcluido = await txn.query(
          'recorrencias_excluidas',
          where: 'serie = ? AND mes = ? AND proximos = 0',
          whereArgs: [l.serie, mesOrigem],
          limit: 1,
        );
        if (jaExcluido.isEmpty) {
          await _registrarExclusao(
            txn,
            l,
            l.dataEfetiva,
            proximos: false,
          );
          mesExcluido = mesOrigem;
        }
      }

      await txn.update(
        'lancamentos',
        {'fatura': novaFatura == null ? null : _iso(novaFatura)},
        where: 'id = ?',
        whereArgs: [id],
      );

      return MovimentacaoFatura(
        faturaEfetiva: novaFatura ?? l.data,
        faturaAnterior: faturaAnterior,
        serie: l.serie,
        mesExcluido: mesExcluido,
      );
    });
  }

  /// Desfaz [moverParaFatura], restaurando a fatura anterior e eventual
  /// exclusão pontual registrada para despesa fixa.
  Future<void> desfazerMovimentacaoFatura(
    int id,
    MovimentacaoFatura mov,
  ) async {
    await db.transaction((txn) async {
      await txn.update(
        'lancamentos',
        {'fatura': mov.faturaAnterior == null ? null : _iso(mov.faturaAnterior!)},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (mov.serie != null && mov.mesExcluido != null) {
        await txn.delete(
          'recorrencias_excluidas',
          where: 'serie = ? AND mes = ? AND proximos = 0',
          whereArgs: [mov.serie, mov.mesExcluido],
        );
      }
    });
  }

  /// Exclui o lançamento. Com [proximos], também as ocorrências seguintes
  /// (fixo ou parcelas). Num fixo, a exclusão fica registrada para o mês (ou,
  /// com [proximos], a série dali em diante) não ser recriado.
  Future<void> excluirLancamento(int id, {bool proximos = false}) =>
      db.transaction((txn) async {
        final r = await txn.query(
          'lancamentos',
          where: 'id = ?',
          whereArgs: [id],
        );
        if (r.isEmpty) return;
        final l = Lancamento.deMapa(r.first);
        if (proximos) {
          for (final o in await _posteriores(txn, l)) {
            await txn.delete(
              'lancamentos',
              where: 'id = ?',
              whereArgs: [o.id],
            );
          }
        }
        if (l.despesaFixa) {
          await _registrarExclusao(txn, l, l.dataEfetiva, proximos: proximos);
        }
        await txn.delete('lancamentos', where: 'id = ?', whereArgs: [id]);
      });

  Future<void> alternarPagamento(int id) => db.rawUpdate(
    'UPDATE lancamentos SET confirmado = 1 - confirmado WHERE id = ?',
    [id],
  );
}
