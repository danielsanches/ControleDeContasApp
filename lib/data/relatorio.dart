import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'repositorio.dart';

const _idSemCategoria = 0;
const _corSemCategoria = '#64748b';

const _mesesAbrev = [
  'Jan',
  'Fev',
  'Mar',
  'Abr',
  'Mai',
  'Jun',
  'Jul',
  'Ago',
  'Set',
  'Out',
  'Nov',
  'Dez',
];

class _Linha {
  _Linha(this.l, this.cat, this.pai, this.porCompra);
  final Lancamento l;
  final Categoria cat;
  final Categoria? pai;
  final bool porCompra;

  /// Dia em que o lançamento conta nos gráficos (fatura ou compra, nos cartões).
  DateTime get dia => porCompra ? l.data : l.dataEfetiva;

  int get paiId => cat.paiId ?? cat.id!;
  Categoria get paiCat => pai ?? cat;
}

class RelatorioServico {
  RelatorioServico(this.db);
  final Database db;

  Future<Relatorio> obter(int ano, int mes, [RelFiltros? filtros]) async {
    filtros ??= RelFiltros();
    final temPeriodo = filtros.temPeriodo;
    late final DateTime inicio;
    late final DateTime fim;
    if (temPeriodo) {
      final a = DateTime(
        filtros.dataInicio!.year,
        filtros.dataInicio!.month,
        filtros.dataInicio!.day,
      );
      final b = DateTime(
        filtros.dataFim!.year,
        filtros.dataFim!.month,
        filtros.dataFim!.day,
      );
      inicio = a.isAfter(b) ? b : a;
      final fimInclusivo = a.isAfter(b) ? a : b;
      fim = DateTime(
        fimInclusivo.year,
        fimInclusivo.month,
        fimInclusivo.day + 1,
      );
    } else {
      inicio = DateTime(ano, mes, 1);
      fim = DateTime(ano, mes + 1, 1);
    }
    final fimInclusivo = fim.subtract(const Duration(days: 1));
    final mesmoMes =
        inicio.year == fimInclusivo.year && inicio.month == fimInclusivo.month;
    final inicioHistorico = mesmoMes
        ? DateTime(inicio.year, inicio.month - 5, 1)
        : DateTime(inicio.year, inicio.month, 1);

    // Garante as recorrências fixas até o fim do período consultado (inclusive
    // quando um avulso foi convertido em fixo e os meses futuros ainda não
    // foram visitados na aba Lançamentos).
    if (!Repositorio.recorrenciasGarantidasNoBanco(
      db,
      fimInclusivo.year,
      fimInclusivo.month,
    )) {
      await Repositorio(db)
          .garantirRecorrenciasFixasNoMes(fimInclusivo.year, fimInclusivo.month);
    }

    final cats = {
      for (final c in (await db.query('categorias')).map(Categoria.deMapa))
        c.id!: c,
    };

    Categoria semCategoria(Lancamento l) => Categoria(
      id: _idSemCategoria,
      nome: 'Sem categoria',
      tipo: l.tipo == TipoLancamento.receita
          ? TipoCategoria.receita
          : TipoCategoria.despesa,
      icone: 'bi-tag',
      cor: _corSemCategoria,
    );

    final porCompra = filtros.baseCartao == BaseCartao.compra;
    final dataSql = porCompra ? 'data' : 'COALESCE(fatura, data)';

    Future<List<_Linha>> carregar(DateTime de, DateTime ate) async {
      final r = await db.query(
        'lancamentos',
        where: '$dataSql >= ? AND $dataSql < ?',
        whereArgs: [formatarDataIso(de), formatarDataIso(ate)],
      );
      final linhas = <_Linha>[];
      for (final m in r) {
        final l = Lancamento.deMapa(m);
        final cat = l.categoriaId == null
            ? semCategoria(l)
            : (cats[l.categoriaId] ?? semCategoria(l));
        final pai = cat.paiId != null ? cats[cat.paiId] : null;
        final linha = _Linha(l, cat, pai, porCompra);
        if (_passa(linha, filtros!)) linhas.add(linha);
      }
      return linhas;
    }

    final doMes = await carregar(inicio, fim);
    // Meses anteriores completos + o intervalo escolhido: com período
    // personalizado (ex.: 10 a 20/03) a barra do mês não soma desde o dia 1.
    final historico = mesmoMes
        ? [
            ...await carregar(
              inicioHistorico,
              DateTime(inicio.year, inicio.month, 1),
            ),
            ...doMes,
          ]
        : doMes;

    bool ehDespesa(_Linha x) => x.l.tipo == TipoLancamento.despesa;
    bool ehReceita(_Linha x) => x.l.tipo == TipoLancamento.receita;

    final despesasMes = doMes.where(ehDespesa).toList();
    final receitasMes = doMes.where(ehReceita).toList();
    final totalDespesas = despesasMes.fold(0, (a, x) => a + x.l.valor);
    final totalReceitas = receitasMes.fold(0, (a, x) => a + x.l.valor);

    return Relatorio(
      despesas: _agrupar(despesasMes, totalDespesas),
      receitas: _agrupar(receitasMes, totalReceitas),
      totalDespesas: totalDespesas,
      totalReceitas: totalReceitas,
      evolucaoDespesas: _evolucao(
        despesasMes,
        historico.where(ehDespesa).toList(),
        inicio,
        fim,
      ),
      evolucaoReceitas: _evolucao(
        receitasMes,
        historico.where(ehReceita).toList(),
        inicio,
        fim,
      ),
    );
  }

  bool _passa(_Linha x, RelFiltros f) {
    if (f.subCategoriaId != null) {
      if (x.l.categoriaId != f.subCategoriaId) return false;
    } else if (f.categoriaPaiId != null) {
      if (x.l.categoriaId != f.categoriaPaiId &&
          x.cat.paiId != f.categoriaPaiId) {
        return false;
      }
    }
    if (f.cartaoId != null && x.l.cartaoId != f.cartaoId) return false;
    if (f.confirmado != null && x.l.confirmado != f.confirmado) return false;
    return true;
  }

  List<RelLancamento> _mapear(Iterable<_Linha> linhas) {
    final lista = linhas.toList()
      ..sort((a, b) {
        final c = b.l.valor.compareTo(a.l.valor);
        return c != 0 ? c : a.l.descricao.compareTo(b.l.descricao);
      });
    return lista
        .map((x) => RelLancamento(x.l.descricaoExibicao, x.l.valor))
        .toList();
  }

  List<RelCategoria> _agrupar(List<_Linha> linhas, int total) {
    if (linhas.isEmpty) return [];
    final grupos = <int, List<_Linha>>{};
    for (final x in linhas) {
      grupos.putIfAbsent(x.paiId, () => []).add(x);
    }
    final itens = grupos.entries.map((e) => _montarPai(e.value, total)).toList()
      ..sort((a, b) => b.valor.compareTo(a.valor));
    return itens;
  }

  RelCategoria _montarPai(List<_Linha> linhas, int totalGeral) {
    final pai = linhas.first.paiCat;
    final valorTotal = linhas.fold(0, (a, x) => a + x.l.valor);
    final subItens = <RelSubItem>[];

    final diretos = linhas.where((x) => x.l.categoriaId == pai.id).toList();
    if (diretos.isNotEmpty) {
      subItens.add(
        RelSubItem(
          nome: '${pai.nome} (categoria pai)',
          icone: pai.icone,
          cor: pai.cor,
          valor: diretos.fold(0, (a, x) => a + x.l.valor),
          ehCategoriaPai: true,
          lancamentos: _mapear(diretos),
        ),
      );
    }

    final porSub = <int, List<_Linha>>{};
    for (final x in linhas.where((x) => x.cat.paiId == pai.id)) {
      porSub.putIfAbsent(x.cat.id!, () => []).add(x);
    }
    final ordenadas = porSub.values.toList()
      ..sort(
        (a, b) => b
            .fold(0, (s, x) => s + x.l.valor)
            .compareTo(a.fold(0, (s, x) => s + x.l.valor)),
      );
    for (final grupo in ordenadas) {
      subItens.add(
        RelSubItem(
          id: grupo.first.cat.id,
          nome: grupo.first.cat.nome,
          icone: pai.icone,
          cor: pai.cor,
          valor: grupo.fold(0, (a, x) => a + x.l.valor),
          lancamentos: _mapear(grupo),
        ),
      );
    }

    if (subItens.isEmpty) {
      subItens.add(
        RelSubItem(
          nome: pai.nome,
          icone: pai.icone,
          cor: pai.cor,
          valor: valorTotal,
          ehCategoriaPai: true,
          lancamentos: _mapear(linhas),
        ),
      );
    }

    return RelCategoria(
      id: pai.id!,
      nome: pai.nome,
      icone: pai.icone,
      cor: pai.cor,
      valor: valorTotal,
      percentual: totalGeral > 0
          ? (valorTotal / totalGeral * 10000).round() / 100
          : 0,
      subItens: subItens,
    );
  }

  RelEvolucao _evolucao(
    List<_Linha> doMes,
    List<_Linha> historico,
    DateTime inicio,
    DateTime fim,
  ) => RelEvolucao(
    _diario(doMes, inicio, fim),
    _semanal(doMes, inicio, fim),
    _mensal(historico, inicio, fim),
  );

  RelGrafico _diario(List<_Linha> linhas, DateTime inicio, DateTime fim) {
    final dias = fim.difference(inicio).inDays;
    final fimInclusivo = fim.subtract(const Duration(days: 1));
    final mesmoMes =
        inicio.year == fimInclusivo.year && inicio.month == fimInclusivo.month;
    final labels = [
      for (var i = 0; i < dias; i++)
        () {
          final d = DateTime(inicio.year, inicio.month, inicio.day + i);
          final dd = d.day.toString().padLeft(2, '0');
          if (mesmoMes) return dd;
          final mm = d.month.toString().padLeft(2, '0');
          return '$dd/$mm';
        }(),
    ];
    return _porBuckets(linhas, labels, (x) {
      final i = DateTime(
        x.dia.year,
        x.dia.month,
        x.dia.day,
      ).difference(inicio).inDays;
      return i >= 0 && i < dias ? i : -1;
    });
  }

  RelGrafico _semanal(List<_Linha> linhas, DateTime inicio, DateTime fim) {
    final semanas = <(DateTime, DateTime)>[];
    var cursor = inicio;
    while (cursor.isBefore(fim)) {
      var fimSemana = cursor.add(const Duration(days: 7));
      if (fimSemana.isAfter(fim)) fimSemana = fim;
      semanas.add((cursor, fimSemana));
      cursor = fimSemana;
    }
    String dd(DateTime d) => d.day.toString().padLeft(2, '0');
    final labels = [
      for (var i = 0; i < semanas.length; i++)
        semanas.length <= 4
            ? '${dd(semanas[i].$1)}-${dd(semanas[i].$2.subtract(const Duration(days: 1)))}'
            : 'S${i + 1}',
    ];
    return _porBuckets(linhas, labels, (x) {
      for (var i = 0; i < semanas.length; i++) {
        if (!x.dia.isBefore(semanas[i].$1) && x.dia.isBefore(semanas[i].$2)) {
          return i;
        }
      }
      return -1;
    });
  }

  RelGrafico _mensal(List<_Linha> linhas, DateTime inicio, DateTime fim) {
    final fimInclusivo = fim.subtract(const Duration(days: 1));
    final mesmoMes =
        inicio.year == fimInclusivo.year && inicio.month == fimInclusivo.month;
    final meses = <DateTime>[];
    if (mesmoMes) {
      for (var i = 0; i < 6; i++) {
        meses.add(DateTime(inicio.year, inicio.month - 5 + i, 1));
      }
    } else {
      var cursor = DateTime(inicio.year, inicio.month, 1);
      final limite = DateTime(fimInclusivo.year, fimInclusivo.month, 1);
      while (!cursor.isAfter(limite)) {
        meses.add(cursor);
        cursor = DateTime(cursor.year, cursor.month + 1, 1);
      }
    }
    final cruzaAno = meses.isNotEmpty && meses.first.year != meses.last.year;
    final labels = meses
        .map(
          (m) => cruzaAno
              ? '${_mesesAbrev[m.month - 1]}/${m.year % 100}'
              : _mesesAbrev[m.month - 1],
        )
        .toList();
    return _porBuckets(linhas, labels, (x) {
      for (var i = 0; i < meses.length; i++) {
        if (x.dia.year == meses[i].year && x.dia.month == meses[i].month) {
          return i;
        }
      }
      return -1;
    });
  }

  RelGrafico _porBuckets(
    List<_Linha> linhas,
    List<String> labels,
    int Function(_Linha) indice,
  ) {
    if (labels.isEmpty) return RelGrafico([], []);

    final porPai = <int, List<_Linha>>{};
    for (final x in linhas) {
      porPai.putIfAbsent(x.paiId, () => []).add(x);
    }
    final top = porPai.values.toList()
      ..sort(
        (a, b) => b
            .fold(0, (s, x) => s + x.l.valor)
            .compareTo(a.fold(0, (s, x) => s + x.l.valor)),
      );

    final series = top.take(8).map((grupo) {
      final valores = List<int>.filled(labels.length, 0);
      for (final x in grupo) {
        final i = indice(x);
        if (i >= 0 && i < valores.length) valores[i] += x.l.valor;
      }
      final pai = grupo.first.paiCat;
      return RelSerie(pai.nome, pai.cor, valores);
    }).toList();

    return RelGrafico(labels, series);
  }
}
