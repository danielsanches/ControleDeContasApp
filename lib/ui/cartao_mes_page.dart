import 'package:flutter/material.dart';

import '../models.dart';
import '../viewmodel/cartao_mes_viewmodel.dart';
import 'componentes.dart';
import 'lancamento_widgets.dart';
import 'tema.dart';
import 'util.dart';

/// Compras de um cartão em um mês, com o total no topo.
class CartaoMesPage extends StatefulWidget {
  const CartaoMesPage({
    super.key,
    required this.cartao,
    required this.ano,
    required this.mes,
    this.filtro = '',
    this.viewModel,
  });
  final Cartao cartao;
  final int ano;
  final int mes;
  final String filtro;
  final CartaoMesViewModel? viewModel;

  @override
  State<CartaoMesPage> createState() => _CartaoMesPageState();
}

class _CartaoMesPageState extends State<CartaoMesPage> {
  late final CartaoMesViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm =
        widget.viewModel ??
        CartaoMesViewModel(
          cartao: widget.cartao,
          ano: widget.ano,
          mes: widget.mes,
          filtro: widget.filtro,
        );
    _vm.carregar();
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _pagarFatura(GrupoCartao grupo) async {
    final n = grupo.pendentes;
    final confirmou = await confirmar(
      context,
      'Pagar fatura',
      'Marcar como pagas as $n ${n == 1 ? 'compra pendente' : 'compras pendentes'} '
          '(${formatarMoeda(grupo.totalPendente)}) de ${widget.cartao.nome} '
          'em ${nomeMes(_vm.mes)} de ${_vm.ano}?',
      acao: 'Pagar fatura',
    );
    if (!confirmou) return;

    final ids = await _vm.pagarFatura();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ids.length == 1
                ? 'Fatura paga (1 compra).'
                : 'Fatura paga (${ids.length} compras).',
          ),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => _vm.desfazerPagamento(ids),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final grupo = _vm.grupo;
        return Material(
          color: tema.scaffoldBackgroundColor,
          child: FundoAuraTopo(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: Text(widget.cartao.nome),
              ),
              body: grupo == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      children: [
                        SeletorMes(
                          ano: _vm.ano,
                          mes: _vm.mes,
                          aoMudar: _vm.trocarMes,
                        ),
                        if (_vm.filtro.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.search,
                                size: 18,
                                color: context.corSuave,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Busca: ${_vm.filtro}',
                                  style: TextStyle(
                                    color: context.corSuave,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        _Cabecalho(grupo: grupo, ano: _vm.ano, mes: _vm.mes),
                        if (grupo.pendentes > 0) ...[
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => _pagarFatura(grupo),
                            icon: const Icon(Icons.payments_rounded),
                            label: Text(
                              'Pagar fatura • ${formatarMoeda(grupo.totalPendente)}',
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        if (grupo.itens.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.credit_card_off_outlined,
                                  size: 48,
                                  color: context.corSuave,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Nenhuma compra neste mês.',
                                  style: TextStyle(color: context.corSuave),
                                ),
                              ],
                            ),
                          )
                        else
                          ListaPorDia(itens: grupo.itens, mostrarOrigem: false),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.grupo, required this.ano, required this.mes});
  final GrupoCartao grupo;
  final int ano;
  final int mes;

  @override
  Widget build(BuildContext context) {
    final emAberto = grupo.pendentes > 0;
    final cartao = grupo.cartao;
    // Vencimento da fatura do mês exibido (só com fechamento/vencimento).
    final vencimento = cartao.temFatura
        ? DateTime(
            ano,
            mes,
            cartao.diaVencimento!.clamp(1, DateTime(ano, mes + 1, 0).day),
          )
        : null;
    final fechamento = vencimento == null
        ? null
        : fechamentoDaFatura(cartao, vencimento);
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final total = grupo.total;
    final fracPago = total > 0
        ? (grupo.totalPago / total).clamp(0.0, 1.0)
        : 0.0;
    final fracPendente = total > 0
        ? (grupo.totalPendente / total).clamp(0.0, 1.0)
        : 0.0;
    final corStatus = emAberto ? context.corPendente : context.corReceita;

    return FaixaDestaque(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.credit_card_rounded,
                size: 18,
                color: context.corSuave,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${grupo.cartao.nome} • ${nomeMes(mes)} de $ano',
                  style: TextStyle(
                    color: context.corSuave,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (grupo.itens.isNotEmpty)
                Etiqueta(emAberto ? 'Em aberto' : 'Paga', cor: corStatus),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            grupo.cartao.temFatura ? 'Valor da fatura' : 'Total lançado no mês',
            style: TextStyle(color: context.corSuave, fontSize: 12),
          ),
          const SizedBox(height: 2),
          ValorMoedaDestaque(valor: grupo.total, tamanho: 32),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              color: escuro
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
              child: Row(
                children: [
                  if (fracPago > 0)
                    Expanded(
                      flex: (fracPago * 1000).round().clamp(1, 1000),
                      child: Container(color: context.corReceita),
                    ),
                  if (fracPendente > 0)
                    Expanded(
                      flex: (fracPendente * 1000).round().clamp(1, 1000),
                      child: Container(color: context.corDespesa),
                    ),
                  if (total == 0) const Spacer(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Mini(
                titulo: 'Pago',
                valor: grupo.totalPago,
                cor: context.corReceita,
                alinhadoDireita: false,
              ),
              _Mini(
                titulo: 'Pendente',
                valor: grupo.totalPendente,
                cor: context.corDespesa,
                alinhadoDireita: true,
              ),
            ],
          ),
          if (fechamento != null && vencimento != null) ...[
            const SizedBox(height: 14),
            Divider(
              color: escuro
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            const SizedBox(height: 10),
            Text(
              'Fechou em ${_dm(fechamento)} • Vence em ${_dm(vencimento)}',
              style: TextStyle(color: context.corSuave, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

String _dm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class _Mini extends StatelessWidget {
  const _Mini({
    required this.titulo,
    required this.valor,
    required this.cor,
    required this.alinhadoDireita,
  });
  final String titulo;
  final int valor;
  final Color cor;
  final bool alinhadoDireita;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: alinhadoDireita
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(color: context.corSuave, fontSize: 11)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatarMoeda(valor),
              style: Tema.estiloDisplay(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: cor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
