import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:intl/intl.dart';

import '../app.dart';
import '../models.dart';
import 'componentes.dart';
import 'lancamento_form_page.dart';
import 'tema.dart';
import 'util.dart';

Color corDoTipo(BuildContext c, TipoLancamento t) => switch (t) {
  TipoLancamento.despesa => c.corDespesa,
  TipoLancamento.receita => c.corReceita,
};

IconData iconeDoTipo(TipoLancamento t) => switch (t) {
  TipoLancamento.despesa => Icons.south_west_rounded,
  TipoLancamento.receita => Icons.north_east_rounded,
};

/// Agrupa os itens (já ordenados por data) em blocos por dia.
List<(DateTime, List<LancamentoItem>)> agruparPorDia(
  List<LancamentoItem> itens,
) {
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

/// Compras de um cartão em um mês, resumidas em um total.
class GrupoCartao {
  GrupoCartao(this.cartao, this.itens);
  final Cartao cartao;
  final List<LancamentoItem> itens;

  int get total => itens.fold(0, (a, i) => a + i.lancamento.valor);
  int get pendentes => itens.where((i) => !i.lancamento.confirmado).length;
  int get totalPago => itens
      .where((i) => i.lancamento.confirmado)
      .fold(0, (a, i) => a + i.lancamento.valor);
  int get totalPendente => total - totalPago;
}

/// Separa os itens pagos no cartão (um grupo por cartão) dos demais.
({List<GrupoCartao> cartoes, List<LancamentoItem> outros}) separarCartoes(
  List<LancamentoItem> itens,
  List<Cartao> cartoes,
) {
  final porCartao = <int, List<LancamentoItem>>{};
  final outros = <LancamentoItem>[];
  for (final item in itens) {
    final id = item.lancamento.cartaoId;
    if (id == null) {
      outros.add(item);
    } else {
      porCartao.putIfAbsent(id, () => []).add(item);
    }
  }
  final grupos = <GrupoCartao>[
    for (final c in cartoes)
      if (porCartao.containsKey(c.id)) GrupoCartao(c, porCartao[c.id]!),
  ];
  return (cartoes: grupos, outros: outros);
}

Future<void> abrirFormulario(
  BuildContext context, {
  Lancamento? existente,
  TipoLancamento? tipo,
}) async {
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => LancamentoFormPage(existente: existente, tipo: tipo),
    ),
  );
}

/// Menu de ações de um lançamento (editar, marcar como pago, excluir).
Future<void> mostrarAcoesLancamento(
  BuildContext context,
  LancamentoItem item,
) async {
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
                l.descricaoExibicao,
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
          if (l.cartaoId != null) ...[
            ListTile(
              leading: const Icon(Icons.arrow_back_rounded),
              title: const Text('Enviar para fatura anterior'),
              onTap: () => Navigator.pop(c, 'fatura_anterior'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_forward_rounded),
              title: const Text('Enviar para próxima fatura'),
              onTap: () => Navigator.pop(c, 'proxima_fatura'),
            ),
          ],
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
  if (!context.mounted || escolha == null) return;

  switch (escolha) {
    case 'editar':
      await abrirFormulario(context, existente: l);
    case 'fatura_anterior':
      await _moverParaFaturaComFeedback(context, l, -1);
    case 'proxima_fatura':
      await _moverParaFaturaComFeedback(context, l, 1);
    case 'alternar':
      await app.repo.alternarPagamento(l.id!);
      app.notificar();
    case 'excluir':
      await excluirComConfirmacao(context, l);
  }
}

Future<void> _moverParaFaturaComFeedback(
  BuildContext context,
  Lancamento l,
  int meses,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final mov = await app.repo.moverParaFatura(l.id!, meses);
  app.notificar();
  final dest =
      '${nomeMes(mov.faturaEfetiva.month)} de ${mov.faturaEfetiva.year}';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('Movido para a fatura de $dest.'),
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () async {
            await app.repo.desfazerMovimentacaoFatura(l.id!, mov);
            app.notificar();
          },
        ),
      ),
    );
}

/// Pede confirmação e exclui o lançamento. Se ele se repete (fixo ou
/// parcelas seguintes), pergunta se exclui só este ou também os próximos.
Future<void> excluirComConfirmacao(BuildContext context, Lancamento l) async {
  final repete =
      l.despesaFixa ||
      ((l.parcelas ?? 1) > 1 &&
          await app.repo.temOcorrenciasPosteriores(l.id!));
  if (!context.mounted) return;
  var proximos = false;
  if (repete) {
    final escolha = await perguntarEscopo(context, acao: 'Excluir');
    if (escolha == null) return;
    proximos = escolha;
  } else if (!await confirmar(
    context,
    'Excluir lançamento',
    'Excluir "${l.descricaoExibicao}"?',
    acao: 'Excluir',
  )) {
    return;
  }
  await app.repo.excluirLancamento(l.id!, proximos: proximos);
  app.notificar();
}

/// Lista de lançamentos agrupada por dia, com os cartões arredondados.
class ListaPorDia extends StatelessWidget {
  const ListaPorDia({super.key, required this.itens, this.mostrarOrigem = true});
  final List<LancamentoItem> itens;
  final bool mostrarOrigem;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (dia, doDia) in agruparPorDia(itens)) ...[
          CabecalhoDia(dia, doDia),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < doDia.length; i++) ...[
                  if (i > 0) const Divider(indent: 70),
                  LinhaLancamento(
                    item: doDia[i],
                    mostrarOrigem: mostrarOrigem,
                    aoTocar: () =>
                        abrirFormulario(context, existente: doDia[i].lancamento),
                    aoSegurar: () => mostrarAcoesLancamento(context, doDia[i]),
                    aoMarcar: () async {
                      await app.repo.alternarPagamento(doDia[i].lancamento.id!);
                      app.notificar();
                    },
                    aoExcluir: () =>
                        excluirComConfirmacao(context, doDia[i].lancamento),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class CabecalhoDia extends StatelessWidget {
  const CabecalhoDia(this.dia, this.itens, {super.key});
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
                fontFeatures: Tema.numerosTabulares,
              ),
            ),
        ],
      ),
    );
  }
}

class LinhaLancamento extends StatelessWidget {
  const LinhaLancamento({
    super.key,
    required this.item,
    required this.aoTocar,
    required this.aoSegurar,
    required this.aoMarcar,
    required this.aoExcluir,
    this.mostrarOrigem = true,
  });
  final LancamentoItem item;
  final VoidCallback aoTocar;
  final VoidCallback aoSegurar;
  final VoidCallback aoMarcar;
  final VoidCallback aoExcluir;

  /// Mostra a conta/cartão abaixo da descrição (some no detalhe do cartão).
  final bool mostrarOrigem;

  @override
  Widget build(BuildContext context) {
    final l = item.lancamento;
    final cor = corDoTipo(context, l.tipo);
    final detalhe = mostrarOrigem ? (item.contaNome ?? '') : '';
    final esquema = Theme.of(context).colorScheme;

    // Deslizar para a esquerda revela: marcar como pago, editar e excluir.
    return Slidable(
      key: ValueKey('lancamento-${l.id}'),
      groupTag: 'lancamentos',
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        extentRatio: 0.55,
        children: [
          SlidableAction(
            onPressed: (_) => aoMarcar(),
            backgroundColor: esquema.secondaryContainer,
            foregroundColor: esquema.onSecondaryContainer,
            icon: l.confirmado ? Icons.undo_rounded : Icons.thumb_up_alt_rounded,
          ),
          SlidableAction(
            onPressed: (_) => aoTocar(),
            backgroundColor: esquema.surfaceContainerHighest,
            foregroundColor: esquema.onSurface,
            icon: Icons.edit_rounded,
          ),
          SlidableAction(
            onPressed: (_) => aoExcluir(),
            backgroundColor: esquema.error,
            foregroundColor: esquema.onError,
            icon: Icons.delete_rounded,
          ),
        ],
      ),
      child: _conteudo(context, l, cor, detalhe),
    );
  }

  Widget _conteudo(
    BuildContext context,
    Lancamento l,
    Color cor,
    String detalhe,
  ) {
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
                          l.numeroParcela ?? '${l.parcelas}x',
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
                    color: l.tipo == TipoLancamento.despesa
                        ? Theme.of(context).colorScheme.onSurface
                        : cor,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    fontFeatures: Tema.numerosTabulares,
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
