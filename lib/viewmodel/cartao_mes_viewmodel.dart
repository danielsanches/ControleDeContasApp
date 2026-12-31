import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import '../ui/lancamento_widgets.dart';
import 'base_viewmodel.dart';

class CartaoMesViewModel extends BaseViewModel {
  CartaoMesViewModel({
    required this.cartao,
    required this._ano,
    required this._mes,
    String filtro = '',
    Repositorio? repo,
    ValueListenable<int>? mudancas,
    VoidCallback? aoAlterarDados,
  }) : _filtro = filtro.trim(),
       _repo = repo ?? app.repo,
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       super(mudancas: mudancas ?? app.mudancas);

  final Cartao cartao;
  final Repositorio _repo;
  final VoidCallback _aoAlterarDados;

  int _ano;
  int _mes;
  final String _filtro;
  GrupoCartao? _grupo;

  int get ano => _ano;
  int get mes => _mes;
  String get filtro => _filtro;
  GrupoCartao? get grupo => _grupo;

  @override
  Future<void> carregar() async {
    final dados = await _repo.listarLancamentos(
      _ano,
      _mes,
      _filtro.isEmpty ? null : _filtro,
    );
    final itens =
        dados.itens.where((i) => i.lancamento.cartaoId == cartao.id).toList()
          ..sort((a, b) {
            final porData = b.lancamento.data.compareTo(a.lancamento.data);
            if (porData != 0) return porData;
            return (b.lancamento.id ?? 0).compareTo(a.lancamento.id ?? 0);
          });
    if (descartado) return;
    _grupo = GrupoCartao(cartao, itens);
    notificar();
  }

  Future<void> trocarMes(int ano, int mes) {
    _ano = ano;
    _mes = mes;
    return carregar();
  }

  Future<List<int>> pagarFatura() async {
    final ids = await _repo.pagarFaturaDoMes(cartao.id!, _ano, _mes);
    _aoAlterarDados();
    return ids;
  }

  Future<void> desfazerPagamento(List<int> ids) async {
    await _repo.marcarPendentes(ids);
    _aoAlterarDados();
  }
}
