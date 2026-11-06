import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'banco.dart';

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
      SELECT COALESCE(SUM(CASE tipo WHEN 2 THEN valor WHEN 1 THEN -valor ELSE 0 END), 0) AS s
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
      saldoAnterior: ant.first['s'] as int,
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

  static final _sufixoParcela = RegExp(r'^(.*) \((\d+)/(\d+)\)$');

  /// Ocorrências posteriores do mesmo lançamento fixo ou parcelado (já gravado).
  Future<List<Lancamento>> _posteriores(
    DatabaseExecutor e,
    Lancamento ref,
  ) async {
    if (ref.id == null) return [];
    if (ref.despesaFixa) {
      final r = await e.query(
        'lancamentos',
        where: 'despesa_fixa = 1 AND data > ? AND id != ?',
        whereArgs: [_iso(ref.data), ref.id],
      );
      final chave = _chaveRecorrencia(ref);
      return r
          .map(Lancamento.deMapa)
          .where((o) => _chaveRecorrencia(o) == chave)
          .toList();
    }

    final m = _sufixoParcela.firstMatch(ref.descricao);
    if (m == null || (ref.parcelas ?? 1) < 2) return [];
    final base = m.group(1)!.trim().toLowerCase();
    final numero = int.parse(m.group(2)!);
    final r = await e.query(
      'lancamentos',
      where: 'parcelas = ? AND despesa_fixa = 0 AND id != ?',
      whereArgs: [ref.parcelas, ref.id],
    );
    return r.map(Lancamento.deMapa).where((o) {
      final mo = _sufixoParcela.firstMatch(o.descricao);
      return mo != null &&
          o.tipo == ref.tipo &&
          o.contaId == ref.contaId &&
          o.cartaoId == ref.cartaoId &&
          o.categoriaId == ref.categoriaId &&
          mo.group(1)!.trim().toLowerCase() == base &&
          int.parse(mo.group(2)!) > numero;
    }).toList();
  }

  /// Se o lançamento tem ocorrências seguintes (fixo ou parcelas) a que a
  /// edição possa se estender.
  Future<bool> temOcorrenciasPosteriores(int id) async {
    final l = await obterLancamento(id);
    return l != null && (await _posteriores(db, l)).isNotEmpty;
  }

  /// Salva o lançamento. Com [proximos], uma edição também vale para as
  /// ocorrências seguintes: descrição, conta/cartão, categoria e observação
  /// (e o valor, nos fixos). Datas, numeração das parcelas e situação de cada
  /// ocorrência ficam como estão.
  Future<void> salvarLancamento(
    Lancamento model, {
    bool proximos = false,
  }) async {
    await db.transaction((txn) async {
      if (proximos && model.id != null) {
        final r = await txn.query(
          'lancamentos',
          where: 'id = ?',
          whereArgs: [model.id],
        );
        if (r.isNotEmpty) {
          final antigo = Lancamento.deMapa(r.first);
          final cartoes = await _cartoesPorId(txn);
          final novo = _normalizarPagamento(model.copiar());
          final base =
              _sufixoParcela.firstMatch(novo.descricao)?.group(1) ??
              novo.descricao;
          for (final o in await _posteriores(txn, antigo)) {
            final cartaoMudou = o.cartaoId != novo.cartaoId;
            o
              ..contaId = novo.contaId
              ..cartaoId = novo.cartaoId
              ..categoriaId = novo.categoriaId
              ..observacao = novo.observacao;
            if (antigo.despesaFixa) {
              o
                ..descricao = novo.descricao
                ..valor = novo.valor;
            } else {
              final n = int.parse(
                _sufixoParcela.firstMatch(o.descricao)!.group(2)!,
              );
              o.descricao = _descricaoComParcela(base, n, o.parcelas!);
            }
            if (cartaoMudou) _definirFatura(o, cartoes);
            await txn.update(
              'lancamentos',
              o.paraMapa(),
              where: 'id = ?',
              whereArgs: [o.id],
            );
          }
        }
      }
      final cartoes = await _cartoesPorId(txn);
      if (model.id != null) {
        final atual = _normalizarPagamento(model.copiar());
        // Mesmo cartão e mesma data: mantém a fatura já gravada (ex.: importada).
        final antigo = await txn.query(
          'lancamentos',
          where: 'id = ?',
          whereArgs: [model.id],
        );
        final anterior = antigo.isEmpty ? null : Lancamento.deMapa(antigo.first);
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
        await txn.update(
          'lancamentos',
          atual.paraMapa(),
          where: 'id = ?',
          whereArgs: [model.id],
        );
      } else if ((model.parcelas ?? 1) > 1) {
        final total = model.parcelas!;
        if (total < 2 || total > 120) {
          throw RegraNegocioException('Informe entre 2 e 120 parcelas.');
        }
        for (var n = 1; n <= total; n++) {
          final l = _normalizarPagamento(model.copiar());
          l.parcelas = total;
          l.valor = _valorDaParcela(model.valor, n, total);
          l.data = somarMeses(model.data, n - 1);
          l.descricao = _descricaoComParcela(model.descricao, n, total);
          _definirFatura(l, cartoes);
          await txn.insert('lancamentos', l.paraMapa());
        }
      } else if (model.despesaFixa) {
        for (var mes = 0; mes < _mesesRecorrenciaFixa; mes++) {
          final l = _normalizarPagamento(model.copiar());
          l.despesaFixa = true;
          l.parcelas = null;
          l.data = somarMeses(model.data, mes);
          l.confirmado = mes == 0 && model.confirmado;
          _definirFatura(l, cartoes);
          await txn.insert('lancamentos', l.paraMapa());
        }
      } else {
        final l = _normalizarPagamento(model.copiar());
        if ((model.parcelas ?? 1) <= 1) l.parcelas = null;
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

  String _descricaoComParcela(String descricao, int numero, int total) {
    final texto = descricao.trim();
    final sufixo = ' ($numero/$total)';
    return texto.contains(sufixo) ? texto : texto + sufixo;
  }

  Future<void> garantirRecorrenciasFixasNoMes(int ano, int mes) async {
    final ini = inicioDoMes(ano, mes);
    final fim = DateTime(ano, mes + 1, 1);

    final r = await db.query('lancamentos', where: 'despesa_fixa = 1');
    if (r.isEmpty) return;

    final fixos = r.map(Lancamento.deMapa).toList();
    final grupos = <String, List<Lancamento>>{};
    for (final l in fixos) {
      grupos.putIfAbsent(_chaveRecorrencia(l), () => []).add(l);
    }

    await db.transaction((txn) async {
      for (final grupo in grupos.values) {
        // Conta pelo mês efetivo (a fatura, quando houver), como os totais.
        final temNoMes = grupo.any(
          (l) => !l.dataEfetiva.isBefore(ini) && l.dataEfetiva.isBefore(fim),
        );
        if (temNoMes) continue;

        grupo.sort((a, b) => a.dataEfetiva.compareTo(b.dataEfetiva));
        final modelo = grupo.first;
        final base = modelo.dataEfetiva;
        final meses = (ini.year - base.year) * 12 + ini.month - base.month;
        // Recorrência só segue para a frente: nada antes do início.
        if (meses < 0) continue;
        final novo = Lancamento(
          descricao: modelo.descricao,
          valor: modelo.valor,
          data: somarMeses(modelo.data, meses),
          // Desloca data e fatura juntas, para o novo item cair em [ini].
          fatura: modelo.fatura == null
              ? null
              : somarMeses(modelo.fatura!, meses),
          tipo: modelo.tipo,
          contaId: modelo.contaId,
          cartaoId: modelo.cartaoId,
          categoriaId: modelo.categoriaId,
          observacao: modelo.observacao,
          confirmado: false,
          despesaFixa: true,
        );
        await txn.insert('lancamentos', novo.paraMapa());
      }
    });
  }

  /// Identifica a série de um fixo. Sem o valor: um mês com valor diferente
  /// (ex.: conta de luz editada "apenas este") continua na mesma série.
  String _chaveRecorrencia(Lancamento l) =>
      '${l.tipo.valor}|${l.descricao.trim().toLowerCase()}|${l.contaId}|${l.cartaoId}|${l.categoriaId}';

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

  Future<void> excluirLancamento(int id) =>
      db.delete('lancamentos', where: 'id = ?', whereArgs: [id]);

  Future<void> alternarPagamento(int id) => db.rawUpdate(
    'UPDATE lancamentos SET confirmado = 1 - confirmado WHERE id = ?',
    [id],
  );
}
