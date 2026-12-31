import 'package:flutter/material.dart';

import '../models.dart';
import '../viewmodel/lancamentos_viewmodel.dart';
import 'componentes.dart';
import 'cartao_mes_page.dart';
import 'lancamento_widgets.dart';
import 'tema.dart';
import 'util.dart';

class LancamentosPage extends StatefulWidget {
  const LancamentosPage({super.key, this.viewModel, this.ativo = true});
  final LancamentosViewModel? viewModel;
  final bool ativo;

  @override
  State<LancamentosPage> createState() => _LancamentosPageState();
}

class _LancamentosPageState extends State<LancamentosPage> {
  late final LancamentosViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? LancamentosViewModel();
    _vm.definirAtivo(widget.ativo);
    if (widget.ativo) {
      _vm.carregar();
    } else {
      _vm.marcarPendente();
    }
  }

  @override
  void didUpdateWidget(covariant LancamentosPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ativo != widget.ativo) _vm.definirAtivo(widget.ativo);
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _novo() async {
    final tipo = await showModalBottomSheet<TipoLancamento>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in TipoLancamento.values)
              ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: corDoTipo(c, t).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(iconeDoTipo(t), color: corDoTipo(c, t)),
                ),
                title: Text(
                  t.nome,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(c, t),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (tipo != null && mounted) await abrirFormulario(context, tipo: tipo);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final dados = _vm.dados;
        final separados = _vm.separados;
        return Material(
          color: tema.scaffoldBackgroundColor,
          child: FundoAuraTopo(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: _vm.buscando
                    ? TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'Buscar lançamentos',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onChanged: _vm.definirFiltro,
                      )
                    : const Text('Lançamentos'),
                actions: [
                  IconButton(
                    icon: Icon(_vm.buscando ? Icons.close : Icons.search),
                    onPressed: _vm.alternarBusca,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
              floatingActionButton: FloatingActionButton(
                onPressed: _novo,
                tooltip: 'Novo lançamento',
                child: const Icon(Icons.add),
              ),
              body: dados == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                      children: [
                        SeletorMes(
                          ano: _vm.ano,
                          mes: _vm.mes,
                          aoMudar: _vm.trocarMes,
                        ),
                        _Resumo(dados.resumo),
                        const SizedBox(height: 16),
                        if (dados.itens.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  size: 48,
                                  color: context.corSuave,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Nenhum lançamento neste mês.',
                                  style: TextStyle(color: context.corSuave),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          if (separados.cartoes.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                              child: Text(
                                'CARTÕES DE CRÉDITO',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: context.corSuave,
                                ),
                              ),
                            ),
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < separados.cartoes.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const Divider(indent: 70),
                                    _LinhaCartao(
                                      grupo: separados.cartoes[i],
                                      aoTocar: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => CartaoMesPage(
                                            cartao: separados.cartoes[i].cartao,
                                            ano: _vm.ano,
                                            mes: _vm.mes,
                                            filtro: _vm.filtro,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                          ListaPorDia(itens: separados.outros),
                        ],
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Resumo extends StatelessWidget {
  const _Resumo(this.r);
  final ResumoMensal r;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    Widget mini(String titulo, int valor, IconData icone, Color cor) =>
        Expanded(
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icone, size: 15, color: cor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(color: context.corSuave, fontSize: 11),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatarMoeda(valor),
                        style: Tema.estiloDisplay(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

    return FaixaDestaque(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saldo atual',
                      style: TextStyle(color: context.corSuave, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    ValorMoedaDestaque(valor: r.saldo, tamanho: 28),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Previsto',
                    style: TextStyle(color: context.corSuave, fontSize: 12),
                  ),
                  Text(
                    formatarMoeda(r.previsto),
                    style: Tema.estiloDisplay(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: onSurface,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              mini(
                'Receitas',
                r.receitaRealizada,
                Icons.north_east_rounded,
                context.corReceita,
              ),
              mini(
                'Despesas',
                r.despesaRealizada,
                Icons.south_west_rounded,
                context.corDespesa,
              ),
            ],
          ),
          if (r.saldoAnterior != 0) ...[
            const SizedBox(height: 10),
            Text(
              'Saldo anterior: ${formatarMoeda(r.saldoAnterior)}',
              style: TextStyle(color: context.corSuave, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _LinhaCartao extends StatelessWidget {
  const _LinhaCartao({required this.grupo, required this.aoTocar});
  final GrupoCartao grupo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final n = grupo.itens.length;
    final partes = [
      '$n ${n == 1 ? 'lançamento' : 'lançamentos'}',
      if (grupo.pendentes > 0)
        '${grupo.pendentes} ${grupo.pendentes == 1 ? 'pendente' : 'pendentes'}',
    ];
    return InkWell(
      onTap: aoTocar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            IconeCategoria(
              icone: 'bi-credit-card',
              cor: grupo.cartao.cor,
              tamanho: 42,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    grupo.cartao.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    partes.join(' • '),
                    style: TextStyle(color: context.corSuave, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '- ${formatarMoeda(grupo.total)}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                fontFeatures: Tema.numerosTabulares,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.corSuave),
          ],
        ),
      ),
    );
  }
}
