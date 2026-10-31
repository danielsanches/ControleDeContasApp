import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app.dart';
import '../models.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
import 'tema.dart';
import 'util.dart';

class LancamentosPage extends StatefulWidget {
  const LancamentosPage({super.key});

  @override
  State<LancamentosPage> createState() => _LancamentosPageState();
}

class _LancamentosPageState extends State<LancamentosPage>
    with RecarregaAoMudar<LancamentosPage> {
  late int _ano;
  late int _mes;
  String _filtro = '';
  bool _buscando = false;
  LancamentosMes? _dados;

  @override
  void initState() {
    final hoje = DateTime.now();
    _ano = hoje.year;
    _mes = hoje.month;
    super.initState();
  }

  @override
  Future<void> carregar() async {
    final dados = await app.repo.listarLancamentos(_ano, _mes, _filtro);
    if (mounted) setState(() => _dados = dados);
  }

  void _trocarMes(int ano, int mes) {
    _ano = ano;
    _mes = mes;
    carregar();
  }

  Future<void> _abrir({Lancamento? existente, TipoLancamento? tipo}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LancamentoFormPage(existente: existente, tipo: tipo),
      ),
    );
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
                    color: _corDoTipo(c, t).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_iconeDoTipo(t), color: _corDoTipo(c, t)),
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
    if (tipo != null && mounted) await _abrir(tipo: tipo);
  }

  Future<void> _acoes(LancamentoItem item) async {
    final l = item.lancamento;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l.descricao,
                  style: Theme.of(c).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar'),
              onTap: () => Navigator.pop(c, 'editar'),
            ),
            ListTile(
              leading: Icon(
                l.confirmado ? Icons.undo : Icons.check_circle_outline,
              ),
              title: Text(
                l.confirmado
                    ? 'Marcar como pendente'
                    : (l.tipo == TipoLancamento.receita
                          ? 'Marcar como recebido'
                          : 'Marcar como pago'),
              ),
              onTap: () => Navigator.pop(c, 'alternar'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: c.corDespesa),
              title: Text('Excluir', style: TextStyle(color: c.corDespesa)),
              onTap: () => Navigator.pop(c, 'excluir'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || escolha == null) return;

    switch (escolha) {
      case 'editar':
        await _abrir(existente: l);
      case 'alternar':
        await app.repo.alternarPagamento(l.id!);
        app.notificar();
      case 'excluir':
        if (await confirmar(
          context,
          'Excluir lançamento',
          'Excluir "${l.descricao}"?',
          acao: 'Excluir',
        )) {
          await app.repo.excluirLancamento(l.id!);
          app.notificar();
        }
    }
  }

  /// Agrupa os itens (já ordenados por data) em blocos por dia.
  List<(DateTime, List<LancamentoItem>)> _porDia(List<LancamentoItem> itens) {
    final grupos = <(DateTime, List<LancamentoItem>)>[];
    for (final item in itens) {
      final d = item.lancamento.data;
      final dia = DateTime(d.year, d.month, d.day);
      if (grupos.isNotEmpty && grupos.last.$1 == dia) {
        grupos.last.$2.add(item);
      } else {
        grupos.add((dia, [item]));
      }
    }
    return grupos;
  }

  @override
  Widget build(BuildContext context) {
    final dados = _dados;
    return Scaffold(
      appBar: AppBar(
        title: _buscando
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar lançamentos',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (v) {
                  _filtro = v;
                  carregar();
                },
              )
            : const Text('Lançamentos'),
        actions: [
          IconButton(
            icon: Icon(_buscando ? Icons.close : Icons.search),
            onPressed: () {
              setState(() => _buscando = !_buscando);
              if (!_buscando) {
                _filtro = '';
                carregar();
              }
            },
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
                SeletorMes(ano: _ano, mes: _mes, aoMudar: _trocarMes),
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
                else
                  for (final (dia, itens) in _porDia(dados.itens)) ...[
                    _CabecalhoDia(dia, itens),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < itens.length; i++) ...[
                            if (i > 0) const Divider(indent: 70),
                            _Linha(
                              item: itens[i],
                              aoTocar: () =>
                                  _abrir(existente: itens[i].lancamento),
                              aoSegurar: () => _acoes(itens[i]),
                              aoMarcar: () async {
                                await app.repo.alternarPagamento(
                                  itens[i].lancamento.id!,
                                );
                                app.notificar();
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
              ],
            ),
    );
  }
}

Color _corDoTipo(BuildContext c, TipoLancamento t) => switch (t) {
  TipoLancamento.despesa => c.corDespesa,
  TipoLancamento.receita => c.corReceita,
};

IconData _iconeDoTipo(TipoLancamento t) => switch (t) {
  TipoLancamento.despesa => Icons.south_west_rounded,
  TipoLancamento.receita => Icons.north_east_rounded,
};

class _CabecalhoDia extends StatelessWidget {
  const _CabecalhoDia(this.dia, this.itens);
  final DateTime dia;
  final List<LancamentoItem> itens;

  @override
  Widget build(BuildContext context) {
    final saldo = itens.fold<int>(0, (a, i) {
      final l = i.lancamento;
      return a +
          switch (l.tipo) {
            TipoLancamento.receita => l.valor,
            TipoLancamento.despesa => -l.valor,
          };
    });
    final hoje = DateTime.now();
    final eHoje = dia == DateTime(hoje.year, hoje.month, hoje.day);
    final texto = toBeginningOfSentenceCase(
      DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              eHoje ? 'Hoje • $texto' : texto,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: context.corSuave,
              ),
            ),
          ),
          if (saldo != 0)
            Text(
              formatarMoeda(saldo),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: saldo < 0 ? context.corDespesa : context.corReceita,
              ),
            ),
        ],
      ),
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

class _Linha extends StatelessWidget {
  const _Linha({
    required this.item,
    required this.aoTocar,
    required this.aoSegurar,
    required this.aoMarcar,
  });
  final LancamentoItem item;
  final VoidCallback aoTocar;
  final VoidCallback aoSegurar;
  final VoidCallback aoMarcar;

  @override
  Widget build(BuildContext context) {
    final l = item.lancamento;
    final cor = _corDoTipo(context, l.tipo);
    final detalhe = item.contaNome ?? '';

    return InkWell(
      onTap: aoTocar,
      onLongPress: aoSegurar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            IconeCategoria(icone: item.icone, cor: item.cor, tamanho: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.descricao,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (detalhe.isNotEmpty)
                        Text(
                          detalhe,
                          style: TextStyle(
                            color: context.corSuave,
                            fontSize: 12,
                          ),
                        ),
                      if (l.despesaFixa)
                        Etiqueta(
                          'Fixa',
                          cor: Theme.of(context).colorScheme.primary,
                        ),
                      if (l.parcelas != null)
                        Etiqueta(
                          '${l.parcelas}x',
                          cor: Theme.of(context).colorScheme.tertiary,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  (l.tipo == TipoLancamento.despesa ? '- ' : '') +
                      formatarMoeda(l.valor),
                  style: TextStyle(
                    color: cor,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: aoMarcar,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        l.confirmado
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 14,
                        color: l.confirmado
                            ? context.corReceita
                            : context.corPendente,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        l.confirmado
                            ? (l.tipo == TipoLancamento.receita
                                  ? 'Recebido'
                                  : 'Pago')
                            : 'Pendente',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: l.confirmado
                              ? context.corSuave
                              : context.corPendente,
                        ),
                      ),
                    ],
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
