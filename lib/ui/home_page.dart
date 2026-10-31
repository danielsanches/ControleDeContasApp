import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
import 'util.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RecarregaAoMudar<HomePage> {
  String _nome = '';
  int _receitas = 0;
  int _despesas = 0;
  List<RelCategoria> _gastos = [];
  bool _pronto = false;

  @override
  Future<void> carregar() async {
    final hoje = DateTime.now();
    final usuario = await app.repo.obterUsuario();
    final (receitas, despesas) = await app.repo.totaisMes(hoje.year, hoje.month);
    final rel = await app.relatorio.obter(hoje.year, hoje.month);
    if (!mounted) return;
    setState(() {
      _nome = usuario.nomeExibicao;
      _receitas = receitas;
      _despesas = despesas;
      _gastos = rel.despesas;
      _pronto = true;
    });
  }

  (String, IconData) _saudacao() {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) return ('Bom dia', Icons.wb_sunny_outlined);
    if (h >= 12 && h < 18) return ('Boa tarde', Icons.wb_cloudy_outlined);
    return ('Boa noite', Icons.nightlight_outlined);
  }

  Future<void> _novo(TipoLancamento tipo) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LancamentoFormPage(tipo: tipo)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final (texto, icone) = _saudacao();
    final top = _gastos.take(5).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Contas Simples')),
      body: !_pronto
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(children: [
                    Expanded(
                      child: Text('$texto, $_nome!', style: tema.textTheme.headlineSmall),
                    ),
                    Icon(icone, color: Colors.amber.shade700),
                  ]),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: _Total('Receitas no mês', _receitas, Colors.green.shade700)),
                    const SizedBox(width: 12),
                    Expanded(child: _Total('Despesas no mês', _despesas, Colors.red.shade700)),
                  ]),
                  const SizedBox(height: 20),
                  Text('Acesso rápido', style: tema.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _novo(TipoLancamento.despesa),
                        icon: const Icon(Icons.payments),
                        label: const Text('Despesa'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _novo(TipoLancamento.receita),
                        icon: const Icon(Icons.savings_outlined),
                        label: const Text('Receita'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  Text('Maiores gastos do mês', style: tema.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (top.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Nenhuma despesa categorizada neste mês.')),
                    )
                  else ...[
                    SizedBox(
                      height: 200,
                      child: PieChart(PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 40,
                        sections: [
                          for (final c in _gastos)
                            PieChartSectionData(
                              value: c.valor.toDouble(),
                              color: corDe(c.cor),
                              showTitle: false,
                              radius: 56,
                            ),
                        ],
                      )),
                    ),
                    const SizedBox(height: 8),
                    for (final c in top)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: IconeCategoria(icone: c.icone, cor: c.cor),
                        title: Text(c.nome),
                        subtitle: Text('${c.percentual.toStringAsFixed(1).replaceAll('.', ',')}%'),
                        trailing: Text(formatarMoeda(c.valor),
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                  ],
                ],
              ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(formatarMoeda(valor),
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(color: cor, fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
    );
  }
}
