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
    this.viewModel,
  });
  final Cartao cartao;
  final int ano;
  final int mes;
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
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final grupo = _vm.grupo;
        return Scaffold(
          appBar: AppBar(title: Text(widget.cartao.nome)),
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
                    _Cabecalho(grupo: grupo, ano: _vm.ano, mes: _vm.mes),
                    if (grupo.pendentes > 0) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _pagarFatura(grupo),
                        icon: const Icon(Icons.payments_rounded),
                        label: Text(
                          'Pagar fatura • ${formatarMoeda(grupo.totalPendente)}',
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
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
    return FaixaDestaque(
      cor: corDe(grupo.cartao.cor),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.credit_card_rounded, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${grupo.cartao.nome} • ${nomeMes(mes)} de $ano',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (grupo.itens.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    emAberto ? 'Em aberto' : 'Paga',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (fechamento != null && vencimento != null) ...[
            const SizedBox(height: 10),
            Text(
              'Fechou em ${_dm(fechamento)} • Vence em ${_dm(vencimento)}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            grupo.cartao.temFatura ? 'Valor da fatura' : 'Total lançado no mês',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatarMoeda(grupo.total),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Mini(
                titulo: 'Pago',
                valor: grupo.totalPago,
                icone: Icons.check_circle_rounded,
              ),
              _Mini(
                titulo: 'Pendente',
                valor: grupo.totalPendente,
                icone: Icons.schedule_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _dm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class _Mini extends StatelessWidget {
  const _Mini({required this.titulo, required this.valor, required this.icone});
  final String titulo;
  final int valor;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    return Expanded(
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
  }
}
