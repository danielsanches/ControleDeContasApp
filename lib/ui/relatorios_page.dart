import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import 'componentes.dart';
import 'tema.dart';
import 'util.dart';

class RelatoriosPage extends StatefulWidget {
  const RelatoriosPage({super.key});

  @override
  State<RelatoriosPage> createState() => _RelatoriosPageState();
}

class _RelatoriosPageState extends State<RelatoriosPage>
    with RecarregaAoMudar<RelatoriosPage> {
  late int _ano;
  late int _mes;
  bool _despesas = true;
  String _periodo = 'mensal';
  final _filtros = RelFiltros();
  Relatorio? _rel;
  List<Cartao> _cartoes = [];
  List<Categoria> _pais = [];

  @override
  void initState() {
    final hoje = DateTime.now();
    _ano = hoje.year;
    _mes = hoje.month;
    super.initState();
  }

  bool _baseLida = false;

  @override
  Future<void> carregar() async {
    if (!_baseLida) {
      // A escolha "fatura x compra" fica salva no aparelho.
      final salvo = await app.repo.obterPreferencia(_chaveBase);
      _filtros.baseCartao = salvo == BaseCartao.compra.name
          ? BaseCartao.compra
          : BaseCartao.fatura;
      _baseLida = true;
    }
    final rel = await app.relatorio.obter(_ano, _mes, _filtros);
    final cartoes = await app.repo.listarCartoes();
    final pais = await app.repo.listarCategorias(
      _despesas ? TipoCategoria.despesa : TipoCategoria.receita,
    );
    if (mounted) {
      setState(() {
        _rel = rel;
        _cartoes = cartoes;
        _pais = pais;
      });
    }
  }

  bool get _temFiltro =>
      _filtros.categoriaPaiId != null ||
      _filtros.subCategoriaId != null ||
      _filtros.cartaoId != null ||
      _filtros.confirmado != null;

  static const _chaveBase = 'relatorio_base_cartao';

  Future<void> _escolherBase() async {
    final escolha = await showModalBottomSheet<BaseCartao>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _BaseCartaoSheet(atual: _filtros.baseCartao),
    );
    if (escolha == null || escolha == _filtros.baseCartao) return;
    _filtros.baseCartao = escolha;
    await app.repo.salvarPreferencia(_chaveBase, escolha.name);
    await carregar();
  }

  Future<void> _abrirFiltros() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _FiltrosSheet(
        filtros: _filtros,
        cartoes: _cartoes,
        categorias: _pais,
        aoAplicar: () {
          Navigator.pop(c);
          carregar();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rel = _rel;
    final itens = rel == null
        ? <RelCategoria>[]
        : (_despesas ? rel.despesas : rel.receitas);
    final total = rel == null
        ? 0
        : (_despesas ? rel.totalDespesas : rel.totalReceitas);
    final evolucao = rel == null
        ? null
        : (_despesas ? rel.evolucaoDespesas : rel.evolucaoReceitas);
    final grafico = evolucao == null
        ? null
        : switch (_periodo) {
            'diario' => evolucao.diario,
            'semanal' => evolucao.semanal,
            _ => evolucao.mensal,
          };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Relatórios'),
        actions: [
          IconButton(
            onPressed: _abrirFiltros,
            icon: Badge(
              isLabelVisible: _temFiltro,
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
      body: rel == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                SeletorMes(
                  ano: _ano,
                  mes: _mes,
                  aoMudar: (a, m) {
                    _ano = a;
                    _mes = m;
                    carregar();
                  },
                ),
                InkWell(
                  onTap: _escolherBase,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: context.corSuave,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: 'Gastos de cartão com base na ',
                              style: TextStyle(
                                color: context.corSuave,
                                fontSize: 13,
                              ),
                              children: [
                                TextSpan(
                                  text:
                                      _filtros.baseCartao == BaseCartao.fatura
                                      ? 'data da fatura'
                                      : 'data da compra',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        _Total(
                          'Receitas',
                          rel.totalReceitas,
                          context.corReceita,
                        ),
                        _Total(
                          'Despesas',
                          rel.totalDespesas,
                          context.corDespesa,
                        ),
                        _Total(
                          'Saldo',
                          rel.saldoLiquido,
                          rel.saldoLiquido < 0
                              ? context.corDespesa
                              : context.corReceita,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Despesas')),
                    ButtonSegment(value: false, label: Text('Receitas')),
                  ],
                  selected: {_despesas},
                  onSelectionChanged: (s) {
                    _despesas = s.first;
                    _filtros.categoriaPaiId = null;
                    _filtros.subCategoriaId = null;
                    carregar();
                  },
                ),
                const SizedBox(height: 16),
                if (itens.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('Sem dados para o período.')),
                  )
                else ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 190,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                PieChart(
                                  PieChartData(
                                    sectionsSpace: 3,
                                    centerSpaceRadius: 62,
                                    startDegreeOffset: -90,
                                    sections: [
                                      for (final c in itens)
                                        PieChartSectionData(
                                          value: c.valor.toDouble(),
                                          color: corDe(c.cor),
                                          showTitle: false,
                                          radius: 26,
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _despesas ? 'Despesas' : 'Receitas',
                                      style: TextStyle(
                                        color: context.corSuave,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      formatarMoeda(total),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 17,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final c in itens) _CategoriaTile(c),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Evolução',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'diario', label: Text('Diário')),
                      ButtonSegment(value: 'semanal', label: Text('Semanal')),
                      ButtonSegment(value: 'mensal', label: Text('Mensal')),
                    ],
                    selected: {_periodo},
                    onSelectionChanged: (s) =>
                        setState(() => _periodo = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (grafico != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _GraficoEvolucao(grafico, _periodo == 'diario'),
                      ),
                    ),
                ],
                if (total == 0) const SizedBox.shrink(),
              ],
            ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.titulo, this.valor, this.cor);
  final String titulo;
  final int valor;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(titulo, style: Theme.of(context).textTheme.labelSmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatarMoeda(valor),
              style: TextStyle(fontWeight: FontWeight.w600, color: cor),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoriaTile extends StatelessWidget {
  const _CategoriaTile(this.c);
  final RelCategoria c;

  @override
  Widget build(BuildContext context) {
    final pct = '${c.percentual.toStringAsFixed(1).replaceAll('.', ',')}%';
    final temDetalhes =
        c.subItens.length > 1 ||
        c.subItens.any((s) => s.lancamentos.isNotEmpty);
    final cabecalho = Row(
      children: [
        IconeCategoria(icone: c.icone, cor: c.cor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: (c.percentual / 100).clamp(0, 1).toDouble(),
                color: corDe(c.cor),
                backgroundColor: corDe(c.cor).withValues(alpha: 0.15),
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatarMoeda(c.valor),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(pct, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ],
    );

    if (!temDetalhes) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: cabecalho,
      );
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: cabecalho,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final sub in c.subItens) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 4, 0, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    sub.nome,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
                Text(
                  formatarMoeda(sub.valor),
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          for (final l in sub.lancamentos)
            Padding(
              padding: const EdgeInsets.fromLTRB(64, 2, 0, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.descricao,
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    formatarMoeda(l.valor),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class _GraficoEvolucao extends StatelessWidget {
  const _GraficoEvolucao(this.g, this.compacto);
  final RelGrafico g;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    if (g.series.isEmpty) return const SizedBox.shrink();

    final totais = List<double>.filled(g.labels.length, 0);
    final grupos = <BarChartGroupData>[];
    for (var i = 0; i < g.labels.length; i++) {
      var base = 0.0;
      final itens = <BarChartRodStackItem>[];
      for (final s in g.series) {
        final v = s.valores[i] / 100;
        if (v <= 0) continue;
        itens.add(BarChartRodStackItem(base, base + v, corDe(s.cor)));
        base += v;
      }
      totais[i] = base;
      grupos.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: base,
              width: compacto ? 6 : 18,
              borderRadius: BorderRadius.circular(2),
              rodStackItems: itens,
              color: Colors.transparent,
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: BarChart(
            BarChartData(
              barGroups: grupos,
              gridData: const FlGridData(drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (v, meta) => Text(
                      v >= 1000
                          ? '${(v / 1000).toStringAsFixed(1)}k'
                          : v.toStringAsFixed(0),
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();
                      if (i < 0 || i >= g.labels.length) {
                        return const SizedBox.shrink();
                      }
                      if (compacto && i % 3 != 0) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          g.labels[i],
                          style: const TextStyle(fontSize: 10),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(enabled: false),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final s in g.series)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 10, height: 10, color: corDe(s.cor)),
                  const SizedBox(width: 4),
                  Text(s.nome, style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _FiltrosSheet extends StatefulWidget {
  const _FiltrosSheet({
    required this.filtros,
    required this.cartoes,
    required this.categorias,
    required this.aoAplicar,
  });
  final RelFiltros filtros;
  final List<Cartao> cartoes;
  final List<Categoria> categorias;
  final VoidCallback aoAplicar;

  @override
  State<_FiltrosSheet> createState() => _FiltrosSheetState();
}

class _FiltrosSheetState extends State<_FiltrosSheet> {
  RelFiltros get f => widget.filtros;

  @override
  Widget build(BuildContext context) {
    final pai = widget.categorias
        .where((c) => c.id == f.categoriaPaiId)
        .firstOrNull;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Filtros', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          DropdownButtonFormField<int?>(
            initialValue: f.categoriaPaiId,
            decoration: const InputDecoration(
              labelText: 'Categoria',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Todas')),
              for (final c in widget.categorias)
                DropdownMenuItem<int?>(value: c.id, child: Text(c.nome)),
            ],
            onChanged: (v) => setState(() {
              f.categoriaPaiId = v;
              f.subCategoriaId = null;
            }),
          ),
          if (pai != null && pai.subcategorias.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: f.subCategoriaId,
              decoration: const InputDecoration(
                labelText: 'Subcategoria',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Todas')),
                for (final s in pai.subcategorias)
                  DropdownMenuItem<int?>(value: s.id, child: Text(s.nome)),
              ],
              onChanged: (v) => setState(() => f.subCategoriaId = v),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            initialValue: f.cartaoId,
            decoration: const InputDecoration(
              labelText: 'Cartão',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Todos')),
              for (final c in widget.cartoes)
                DropdownMenuItem<int?>(value: c.id, child: Text(c.nome)),
            ],
            onChanged: (v) => setState(() => f.cartaoId = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<bool?>(
            initialValue: f.confirmado,
            decoration: const InputDecoration(
              labelText: 'Situação',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem<bool?>(value: null, child: Text('Todas')),
              DropdownMenuItem<bool?>(
                value: true,
                child: Text('Pagas / recebidas'),
              ),
              DropdownMenuItem<bool?>(value: false, child: Text('Pendentes')),
            ],
            onChanged: (v) => setState(() => f.confirmado = v),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    f.categoriaPaiId = null;
                    f.subCategoriaId = null;
                    f.cartaoId = null;
                    f.confirmado = null;
                    widget.aoAplicar();
                  },
                  child: const Text('Limpar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: widget.aoAplicar,
                  child: const Text('Aplicar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BaseCartaoSheet extends StatelessWidget {
  const _BaseCartaoSheet({required this.atual});
  final BaseCartao atual;

  @override
  Widget build(BuildContext context) {
    Widget opcao(BaseCartao valor, String titulo, String exemplo) {
      final selecionada = valor == atual;
      final esquema = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: selecionada
              ? esquema.primaryContainer.withValues(alpha: 0.5)
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selecionada ? esquema.primary : esquema.outlineVariant,
              width: selecionada ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.pop(context, valor),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          titulo,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (selecionada)
                        Icon(Icons.check_rounded, color: esquema.primary),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    exemplo,
                    style: TextStyle(color: esquema.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gastos de cartão com base na',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            opcao(
              BaseCartao.fatura,
              'Data da fatura',
              'Exemplo: apenas as compras da fatura que vence em julho entram '
                  'ao selecionar o período de julho.',
            ),
            opcao(
              BaseCartao.compra,
              'Data da compra',
              'Exemplo: todas as compras feitas em julho entram ao selecionar '
                  'o período de julho (independentemente da fatura). Nas compras '
                  'parceladas, cada parcela conta na sua própria data.',
            ),
          ],
        ),
      ),
    );
  }
}
