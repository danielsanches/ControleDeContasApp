import 'package:flutter/material.dart';

import '../models.dart';
import '../viewmodel/lancamentos_viewmodel.dart';
import 'componentes.dart';
import 'cartao_mes_page.dart';
import 'lancamento_widgets.dart';
import 'tema.dart';
import 'util.dart';

class LancamentosPage extends StatefulWidget {
  const LancamentosPage({super.key, this.viewModel});
  final LancamentosViewModel? viewModel;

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
    _vm.carregar();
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
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final dados = _vm.dados;
        final separados = _vm.separados;
        return Scaffold(
          appBar: AppBar(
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
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _novo,
            icon: const Icon(Icons.add),
            label: const Text(
              'Novo',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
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
    Widget mini(String titulo, int valor, IconData icone) => Expanded(
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icone, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatarMoeda(valor),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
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
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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
                    const Text(
                      'Saldo atual',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatarMoeda(r.saldo),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Previsto',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  Text(
                    formatarMoeda(r.previsto),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              mini('Receitas', r.receitaRealizada, Icons.north_east_rounded),
              mini('Despesas', r.despesaRealizada, Icons.south_west_rounded),
            ],
          ),
          if (r.saldoAnterior != 0) ...[
            const SizedBox(height: 10),
            Text(
              'Saldo anterior: ${formatarMoeda(r.saldoAnterior)}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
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
                color: context.corDespesa,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.corSuave),
          ],
        ),
      ),
    );
  }
}
