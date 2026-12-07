import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/assistente_local.dart';
import '../models.dart';
import '../viewmodel/home_viewmodel.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
import 'tema.dart';
import 'util.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.viewModel});
  final HomeViewModel? viewModel;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final HomeViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? HomeViewModel();
    _vm.carregar();
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  (String, IconData) _saudacao(DateTime agora) {
    final h = agora.hour;
    if (h >= 5 && h < 12) return ('Bom dia', Icons.wb_sunny_rounded);
    if (h >= 12 && h < 18) return ('Boa tarde', Icons.wb_cloudy_rounded);
    return ('Boa noite', Icons.nightlight_round);
  }

  Future<void> _novo(TipoLancamento tipo) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => LancamentoFormPage(tipo: tipo)),
  );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final hoje = _vm.hoje;
        return Scaffold(
          body: SafeArea(
            child: !_vm.pronto
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _vm.carregar,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        _Destaque(
                          saudacao: _saudacao(hoje),
                          nome: _vm.nome,
                          mes: '${nomeMes(hoje.month)} de ${hoje.year}',
                          receitas: _vm.receitas,
                          despesas: _vm.despesas,
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: _Atalho(
                                icone: Icons.south_west_rounded,
                                rotulo: 'Despesa',
                                cor: context.corDespesa,
                                aoTocar: () => _novo(TipoLancamento.despesa),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Atalho(
                                icone: Icons.north_east_rounded,
                                rotulo: 'Receita',
                                cor: context.corReceita,
                                aoTocar: () => _novo(TipoLancamento.receita),
                              ),
                            ),
                          ],
                        ),
                        if (_vm.dica != null) ...[
                          const SizedBox(height: 16),
                          _CardPulso(
                            dica: _vm.dica!,
                            aoFechar: _vm.dispensarDica,
                          ),
                        ],
                        const SizedBox(height: 24),
                        Text(
                          'Maiores gastos do mês',
                          style: tema.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _GastosCard(gastos: _vm.gastos, total: _vm.despesas),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _Destaque extends StatelessWidget {
  const _Destaque({
    required this.saudacao,
    required this.nome,
    required this.mes,
    required this.receitas,
    required this.despesas,
  });
  final (String, IconData) saudacao;
  final String nome;
  final String mes;
  final int receitas;
  final int despesas;

  @override
  Widget build(BuildContext context) {
    final saldo = receitas - despesas;
    return FaixaDestaque(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(saudacao.$2, color: Colors.amber.shade300, size: 20),
              const SizedBox(width: 8),
              Text(
                saudacao.$1,
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            nome,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Resultado de $mes',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatarMoeda(saldo),
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Pilula(
                  icone: Icons.north_east_rounded,
                  rotulo: 'Receitas',
                  valor: receitas,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Pilula(
                  icone: Icons.south_west_rounded,
                  rotulo: 'Despesas',
                  valor: despesas,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pilula extends StatelessWidget {
  const _Pilula({
    required this.icone,
    required this.rotulo,
    required this.valor,
  });
  final IconData icone;
  final String rotulo;
  final int valor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: Icon(icone, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rotulo,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatarMoeda(valor),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Atalho extends StatelessWidget {
  const _Atalho({
    required this.icone,
    required this.rotulo,
    required this.cor,
    required this.aoTocar,
  });
  final IconData icone;
  final String rotulo;
  final Color cor;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icone, color: cor),
              ),
              const SizedBox(height: 8),
              Text(
                rotulo,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardPulso extends StatelessWidget {
  const _CardPulso({required this.dica, required this.aoFechar});
  final DicaMensal dica;
  final VoidCallback aoFechar;

  @override
  Widget build(BuildContext context) {
    final (cor, icone) = switch (dica.tom) {
      TomDica.positivo => (context.corReceita, Icons.check_circle_outline),
      TomDica.atencao => (context.corPendente, Icons.insights_rounded),
      TomDica.neutro => (
        Theme.of(context).colorScheme.primary,
        Icons.auto_awesome_outlined,
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icone, color: cor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dica.titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dica.mensagem,
                    style: TextStyle(
                      color: context.corSuave,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: aoFechar,
              tooltip: 'Dispensar',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded, size: 18, color: context.corSuave),
            ),
          ],
        ),
      ),
    );
  }
}

class _GastosCard extends StatelessWidget {
  const _GastosCard({required this.gastos, required this.total});
  final List<RelCategoria> gastos;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (gastos.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.donut_large_rounded,
                  size: 40,
                  color: context.corSuave,
                ),
                const SizedBox(height: 8),
                Text(
                  'Nenhuma despesa categorizada neste mês.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.corSuave),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final top = gastos.take(5).toList();
    return Card(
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
                        for (final c in gastos)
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
                        'Total',
                        style: TextStyle(color: context.corSuave, fontSize: 12),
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
            const SizedBox(height: 12),
            for (final c in top) ...[
              Row(
                children: [
                  IconeCategoria(icone: c.icone, cor: c.cor, tamanho: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.nome,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (c.percentual / 100).clamp(0, 1).toDouble(),
                            minHeight: 6,
                            color: corDe(c.cor),
                            backgroundColor: corDe(c.cor)
                                .withValues(alpha: 0.14),
                          ),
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
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '${c.percentual.toStringAsFixed(1).replaceAll('.', ',')}%',
                        style: TextStyle(color: context.corSuave, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
              if (c != top.last) const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}
