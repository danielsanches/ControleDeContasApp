import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../data/assistente_local.dart';
import '../models.dart';
import '../viewmodel/home_viewmodel.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
import 'perguntas_gastos_page.dart';
import 'tema.dart';
import 'util.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.viewModel, this.ativo = true});
  final HomeViewModel? viewModel;
  final bool ativo;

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
    _vm.definirAtivo(widget.ativo);
    if (widget.ativo) {
      _vm.carregar();
    } else {
      _vm.marcarPendente();
    }
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ativo != widget.ativo) _vm.definirAtivo(widget.ativo);
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  (String, IconData) _saudacao(DateTime agora) {
    final h = agora.hour;
    if (h >= 5 && h < 12) return ('Bom dia', Icons.wb_sunny_outlined);
    if (h >= 12 && h < 18) return ('Boa tarde', Icons.wb_cloudy_outlined);
    return ('Boa noite', Icons.nightlight_outlined);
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
        final saudacao = _saudacao(hoje);
        return Material(
          color: tema.scaffoldBackgroundColor,
          child: FundoAuraTopo(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: SafeArea(
                child: !_vm.pronto
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _vm.carregar,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            _CabecalhoUsuario(
                              saudacao: saudacao,
                              nome: _vm.nome,
                              mes: '${nomeMes(hoje.month)} ${hoje.year}',
                            ),
                            const SizedBox(height: 16),
                            _Destaque(
                              mes: '${nomeMes(hoje.month)} de ${hoje.year}',
                              receitas: _vm.receitas,
                              despesas: _vm.despesas,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _Atalho(
                                    icone: Icons.south_west_rounded,
                                    rotulo: 'Despesa',
                                    primario: false,
                                    aoTocar: () =>
                                        _novo(TipoLancamento.despesa),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _Atalho(
                                    icone: Icons.north_east_rounded,
                                    rotulo: 'Receita',
                                    primario: true,
                                    aoTocar: () =>
                                        _novo(TipoLancamento.receita),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PerguntasGastosPage(
                                      servico: app.perguntasGastos,
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.forum_outlined,
                                  size: 18,
                                ),
                                label: const Text('Perguntar aos meus gastos'),
                              ),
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
                              style: Tema.estiloDisplay(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: tema.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _GastosCard(
                              gastos: _vm.gastos,
                              total: _vm.despesas,
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CabecalhoUsuario extends StatelessWidget {
  const _CabecalhoUsuario({
    required this.saudacao,
    required this.nome,
    required this.mes,
  });
  final (String, IconData) saudacao;
  final String nome;
  final String mes;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final inicial = nome.trim().isEmpty ? 'U' : nome.trim()[0].toUpperCase();

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: esquema.surface,
            shape: BoxShape.circle,
            border: Border.all(color: esquema.outlineVariant),
          ),
          child: Text(
            inicial,
            style: Tema.estiloDisplay(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: esquema.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(saudacao.$2, size: 14, color: context.corSuave),
                  const SizedBox(width: 4),
                  Text(
                    saudacao.$1,
                    style: TextStyle(
                      color: context.corSuave,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Text(
                nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tema.estiloDisplay(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: esquema.onSurface,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: esquema.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: esquema.outlineVariant),
          ),
          child: Text(
            mes,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.corSuave,
            ),
          ),
        ),
      ],
    );
  }
}

class _Destaque extends StatelessWidget {
  const _Destaque({
    required this.mes,
    required this.receitas,
    required this.despesas,
  });
  final String mes;
  final int receitas;
  final int despesas;

  @override
  Widget build(BuildContext context) {
    final saldo = receitas - despesas;
    return FaixaDestaque(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resultado de $mes',
            style: TextStyle(
              color: context.corSuave,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          ValorMoedaDestaque(valor: saldo, tamanho: 34),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _Pilula(
                  icone: Icons.north_east_rounded,
                  rotulo: 'Receitas',
                  valor: receitas,
                  corValor: context.corReceita,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Pilula(
                  icone: Icons.south_west_rounded,
                  rotulo: 'Despesas',
                  valor: despesas,
                  corValor: context.corDespesa,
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
    required this.corValor,
  });
  final IconData icone;
  final String rotulo;
  final int valor;
  final Color corValor;

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: escuro
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: escuro
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.9),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: corValor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icone, size: 16, color: corValor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rotulo,
                  style: TextStyle(color: context.corSuave, fontSize: 11),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatarMoeda(valor),
                    style: Tema.estiloDisplay(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurface,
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
    required this.primario,
    required this.aoTocar,
  });
  final IconData icone;
  final String rotulo;
  final bool primario;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    if (primario) {
      return FilledButton.icon(
        onPressed: aoTocar,
        icon: Icon(icone, size: 18),
        label: Text(rotulo),
      );
    }
    return OutlinedButton.icon(
      onPressed: aoTocar,
      style: OutlinedButton.styleFrom(
        backgroundColor: esquema.surface,
        foregroundColor: esquema.onSurface,
        side: BorderSide(color: esquema.outlineVariant),
      ),
      icon: Icon(icone, size: 18, color: context.corIconeNeutro),
      label: Text(rotulo),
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
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: context.corSuave,
              ),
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
                  'Nenhuma despesa neste mês.',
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
                            radius: 24,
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
                        style: Tema.estiloDisplay(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: Theme.of(context).colorScheme.onSurface,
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
                            backgroundColor: context.corFundoIcone,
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
                          fontFeatures: Tema.numerosTabulares,
                        ),
                      ),
                      Text(
                        '${c.percentual.toStringAsFixed(1).replaceAll('.', ',')}%',
                        style: TextStyle(
                          color: context.corSuave,
                          fontSize: 11,
                          fontFeatures: Tema.numerosTabulares,
                        ),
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
