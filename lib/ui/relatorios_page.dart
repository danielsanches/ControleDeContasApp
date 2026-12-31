import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../data/assistente_local.dart';
import '../models.dart';
import '../viewmodel/relatorios_viewmodel.dart';
import 'componentes.dart';
import 'tema.dart';
import 'util.dart';

class RelatoriosPage extends StatefulWidget {
  const RelatoriosPage({super.key, this.viewModel, this.ativo = true});
  final RelatoriosViewModel? viewModel;
  final bool ativo;

  @override
  State<RelatoriosPage> createState() => _RelatoriosPageState();
}

class _RelatoriosPageState extends State<RelatoriosPage> {
  late final RelatoriosViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? RelatoriosViewModel();
    _vm.definirAtivo(widget.ativo);
    if (widget.ativo) {
      _vm.carregar();
    } else {
      _vm.marcarPendente();
    }
  }

  @override
  void didUpdateWidget(covariant RelatoriosPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ativo != widget.ativo) _vm.definirAtivo(widget.ativo);
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _escolherBase() async {
    final escolha = await showModalBottomSheet<BaseCartao>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _BaseCartaoSheet(atual: _vm.filtros.baseCartao),
    );
    if (escolha != null) await _vm.definirBaseCartao(escolha);
  }

  Future<void> _explicarMes(Relatorio rel) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExplicacaoMesSheet(
        ano: _vm.ano,
        mes: _vm.mes,
        futuro: app.assistente.explicarMes(rel, ano: _vm.ano, mes: _vm.mes),
      ),
    );
  }

  Future<void> _abrirFiltros() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _FiltrosSheet(
        filtros: _vm.filtros,
        cartoes: _vm.cartoes,
        categorias: _vm.pais,
        aoAplicar: (editados) {
          Navigator.pop(c);
          _vm.aplicarFiltros(editados);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final rel = _vm.rel;
        final itens = _vm.itens;
        final total = _vm.total;
        final grafico = _vm.grafico;

        return Material(
          color: tema.scaffoldBackgroundColor,
          child: FundoAuraTopo(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: const Text('Relatórios'),
                actions: [
                  IconButton(
                    onPressed: _abrirFiltros,
                    icon: Badge(
                      isLabelVisible: _vm.temFiltro,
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
                        if (_vm.filtros.temPeriodo)
                          _FaixaPeriodo(
                            inicio: _vm.filtros.dataInicio!,
                            fim: _vm.filtros.dataFim!,
                            aoEditar: _abrirFiltros,
                            aoLimpar: _vm.limparPeriodo,
                          )
                        else
                          SeletorMes(
                            ano: _vm.ano,
                            mes: _vm.mes,
                            aoMudar: _vm.trocarMes,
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
                                              _vm.filtros.baseCartao ==
                                                  BaseCartao.fatura
                                              ? 'data da fatura'
                                              : 'data da compra',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            decoration:
                                                TextDecoration.underline,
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
                        if (app.assistente.ativo.value &&
                            !_vm.filtros.temPeriodo) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: () => _explicarMes(rel),
                              icon: const Icon(
                                Icons.auto_awesome_outlined,
                                size: 18,
                              ),
                              label: const Text('Explicar meu mês'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('Despesas')),
                            ButtonSegment(
                              value: false,
                              label: Text('Receitas'),
                            ),
                          ],
                          selected: {_vm.despesas},
                          onSelectionChanged: (s) =>
                              _vm.definirDespesas(s.first),
                        ),
                        const SizedBox(height: 16),
                        if (itens.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(
                              child: Text('Sem dados para o período.'),
                            ),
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
                                              _vm.despesas
                                                  ? 'Despesas'
                                                  : 'Receitas',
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
                              ButtonSegment(
                                value: 'diario',
                                label: Text('Diário'),
                              ),
                              ButtonSegment(
                                value: 'semanal',
                                label: Text('Semanal'),
                              ),
                              ButtonSegment(
                                value: 'mensal',
                                label: Text('Mensal'),
                              ),
                            ],
                            selected: {_vm.periodo},
                            onSelectionChanged: (s) =>
                                _vm.definirPeriodo(s.first),
                          ),
                          const SizedBox(height: 12),
                          if (grafico != null)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: _GraficoEvolucao(
                                  grafico,
                                  _vm.periodo == 'diario',
                                ),
                              ),
                            ),
                        ],
                        if (total == 0) const SizedBox.shrink(),
                      ],
                    ),
            ),
          ),
        );
      },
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
              style: Tema.estiloDisplay(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: cor,
              ),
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

  /// Recebe a cópia editada; fechar o painel sem aplicar descarta a edição.
  final ValueChanged<RelFiltros> aoAplicar;

  @override
  State<_FiltrosSheet> createState() => _FiltrosSheetState();
}

class _FiltrosSheetState extends State<_FiltrosSheet> {
  late final RelFiltros f = widget.filtros.copia();

  DateTime get _hoje {
    final agora = DateTime.now();
    return DateTime(agora.year, agora.month, agora.day);
  }

  bool _mesmoDia(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  bool _ehAtalho(DateTime inicio, DateTime fim) =>
      _mesmoDia(f.dataInicio, inicio) && _mesmoDia(f.dataFim, fim);

  void _aplicarAtalho(DateTime inicio, DateTime fim) {
    setState(() {
      f.dataInicio = inicio;
      f.dataFim = fim;
    });
  }

  Future<void> _escolherData({required bool inicio}) async {
    final atual = inicio ? (f.dataInicio ?? _hoje) : (f.dataFim ?? _hoje);
    final escolhida = await showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (escolhida == null) return;
    setState(() {
      if (inicio) {
        f.dataInicio = escolhida;
        if (f.dataFim == null || f.dataFim!.isBefore(escolhida)) {
          f.dataFim = escolhida.isBefore(_hoje) ? _hoje : escolhida;
        }
      } else {
        f.dataFim = escolhida;
        if (f.dataInicio == null || f.dataInicio!.isAfter(escolhida)) {
          f.dataInicio = escolhida;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pai = widget.categorias
        .where((c) => c.id == f.categoriaPaiId)
        .firstOrNull;
    final hoje = _hoje;
    final atalhos = [
      ('30 dias', DateTime(hoje.year, hoje.month, hoje.day - 29), hoje),
      ('3 meses', DateTime(hoje.year, hoje.month - 2, 1), hoje),
      ('6 meses', DateTime(hoje.year, hoje.month - 5, 1), hoje),
      (
        'Ano ${hoje.year}',
        DateTime(hoje.year, 1, 1),
        DateTime(hoje.year, 12, 31),
      ),
    ];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Text(
                'Filtros',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text(
                  'Período',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const Spacer(),
                if (f.temPeriodo)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => setState(() {
                      f.dataInicio = null;
                      f.dataFim = null;
                    }),
                    child: const Text('Usar mês'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (rotulo, ini, fim) in atalhos)
                  ChoiceChip(
                    label: Text(rotulo),
                    selected: _ehAtalho(ini, fim),
                    onSelected: (_) => _aplicarAtalho(ini, fim),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _escolherData(inicio: true),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'De',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                      child: Text(
                        f.dataInicio == null
                            ? 'Início'
                            : formatarData(f.dataInicio!),
                        style: f.dataInicio == null
                            ? TextStyle(color: context.corSuave)
                            : null,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _escolherData(inicio: false),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Até',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                      child: Text(
                        f.dataFim == null ? 'Fim' : formatarData(f.dataFim!),
                        style: f.dataFim == null
                            ? TextStyle(color: context.corSuave)
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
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
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Todas'),
                  ),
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
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      f.dataInicio = null;
                      f.dataFim = null;
                      f.categoriaPaiId = null;
                      f.subCategoriaId = null;
                      f.cartaoId = null;
                      f.confirmado = null;
                      widget.aoAplicar(f);
                    },
                    child: const Text('Limpar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => widget.aoAplicar(f),
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FaixaPeriodo extends StatelessWidget {
  const _FaixaPeriodo({
    required this.inicio,
    required this.fim,
    required this.aoEditar,
    required this.aoLimpar,
  });

  final DateTime inicio;
  final DateTime fim;
  final VoidCallback aoEditar;
  final VoidCallback aoLimpar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: esquema.primaryContainer.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: esquema.primary.withValues(alpha: 0.25)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: aoEditar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
            child: Row(
              children: [
                Icon(
                  Icons.date_range_rounded,
                  size: 18,
                  color: esquema.onPrimaryContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${formatarData(inicio)} a ${formatarData(fim)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: esquema.onPrimaryContainer,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: aoLimpar,
                  tooltip: 'Voltar para visão mensal',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: esquema.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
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
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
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

class _ExplicacaoMesSheet extends StatelessWidget {
  const _ExplicacaoMesSheet({
    required this.ano,
    required this.mes,
    required this.futuro,
  });

  final int ano;
  final int mes;
  final Future<ExplicacaoMensal> futuro;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: FutureBuilder<ExplicacaoMensal>(
          future: futuro,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Analisando seus números no aparelho...'),
                  ],
                ),
              );
            }
            final res = snap.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Resumo de ${nomeMes(mes)} de $ano',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  res?.usouIaLocal == true
                      ? 'Gerado 100% offline pela IA local'
                      : 'Resumo rápido local (100% offline)',
                  style: TextStyle(fontSize: 12, color: context.corSuave),
                ),
                const SizedBox(height: 14),
                Text(
                  res?.texto ?? 'Não foi possível gerar o resumo deste mês.',
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Entendi'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
