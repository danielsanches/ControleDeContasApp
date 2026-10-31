import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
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
          builder: (_) => LancamentoFormPage(existente: existente, tipo: tipo)),
    );
  }

  Future<void> _novo() async {
    final tipo = await showModalBottomSheet<TipoLancamento>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final t in TipoLancamento.values)
            ListTile(
              leading: Icon(switch (t) {
                TipoLancamento.despesa => Icons.payments_outlined,
                TipoLancamento.receita => Icons.savings_outlined,
                TipoLancamento.transferencia => Icons.swap_horiz,
              }),
              title: Text(t.nome),
              onTap: () => Navigator.pop(c, t),
            ),
        ]),
      ),
    );
    if (tipo != null && mounted) await _abrir(tipo: tipo);
  }

  Future<void> _acoes(LancamentoItem item) async {
    final l = item.lancamento;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Editar'),
            onTap: () => Navigator.pop(c, 'editar'),
          ),
          if (l.tipo != TipoLancamento.transferencia)
            ListTile(
              leading: Icon(l.confirmado ? Icons.undo : Icons.check_circle_outline),
              title: Text(l.confirmado
                  ? 'Marcar como pendente'
                  : (l.tipo == TipoLancamento.receita ? 'Marcar como recebido' : 'Marcar como pago')),
              onTap: () => Navigator.pop(c, 'alternar'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('Excluir', style: TextStyle(color: Colors.red)),
            onTap: () => Navigator.pop(c, 'excluir'),
          ),
        ]),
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
        if (await confirmar(context, 'Excluir lançamento',
            'Excluir "${l.descricao}"?', acao: 'Excluir')) {
          await app.repo.excluirLancamento(l.id!);
          app.notificar();
        }
    }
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
                    hintText: 'Buscar lançamentos', border: InputBorder.none),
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
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _novo,
        icon: const Icon(Icons.add),
        label: const Text('Novo'),
      ),
      body: dados == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              SeletorMes(ano: _ano, mes: _mes, aoMudar: _trocarMes),
              _Resumo(dados.resumo),
              Expanded(
                child: dados.itens.isEmpty
                    ? const Center(child: Text('Nenhum lançamento neste mês.'))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: dados.itens.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) => _Linha(
                          item: dados.itens[i],
                          aoTocar: () => _abrir(existente: dados.itens[i].lancamento),
                          aoSegurar: () => _acoes(dados.itens[i]),
                          aoMarcar: () async {
                            await app.repo.alternarPagamento(dados.itens[i].lancamento.id!);
                            app.notificar();
                          },
                        ),
                      ),
              ),
            ]),
    );
  }
}

class _Resumo extends StatelessWidget {
  const _Resumo(this.r);
  final ResumoMensal r;

  @override
  Widget build(BuildContext context) {
    Widget celula(String titulo, int valor, {Color? cor}) => Expanded(
          child: Column(children: [
            Text(titulo, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatarMoeda(valor),
                  style: TextStyle(fontWeight: FontWeight.w600, color: cor)),
            ),
          ]),
        );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(children: [
          Row(children: [
            celula('Saldo anterior', r.saldoAnterior),
            celula('Receitas', r.receitaRealizada, cor: Colors.green.shade700),
            celula('Despesas', r.despesaRealizada, cor: Colors.red.shade700),
          ]),
          const Divider(height: 20),
          Row(children: [
            celula('Saldo', r.saldo,
                cor: r.saldo < 0 ? Colors.red.shade700 : Colors.green.shade700),
            celula('Previsto', r.previsto,
                cor: r.previsto < 0 ? Colors.red.shade700 : null),
          ]),
        ]),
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
    final cor = switch (l.tipo) {
      TipoLancamento.despesa => Colors.red.shade700,
      TipoLancamento.receita => Colors.green.shade700,
      TipoLancamento.transferencia => Colors.blueGrey,
    };
    final partes = <String>[
      formatarData(l.data),
      if (item.contaNome != null) item.contaNome!,
      if (l.tipo == TipoLancamento.transferencia && item.destinoNome != null)
        '→ ${item.destinoNome}',
      if (l.despesaFixa) 'Fixa',
    ];

    return ListTile(
      leading: IconeCategoria(icone: item.icone, cor: item.cor),
      title: Text(l.descricao, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(partes.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(
          (l.tipo == TipoLancamento.despesa ? '-' : '') + formatarMoeda(l.valor),
          style: TextStyle(color: cor, fontWeight: FontWeight.w600),
        ),
        if (l.tipo != TipoLancamento.transferencia)
          IconButton(
            tooltip: l.confirmado ? 'Confirmado' : 'Pendente',
            onPressed: aoMarcar,
            icon: Icon(
              l.confirmado ? Icons.check_circle : Icons.radio_button_unchecked,
              color: l.confirmado ? Colors.green : Colors.grey,
            ),
          ),
      ]),
      onTap: aoTocar,
      onLongPress: aoSegurar,
    );
  }
}
