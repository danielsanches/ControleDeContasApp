import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class CartoesViewModel extends BaseViewModel {
  CartoesViewModel({
    Repositorio? repo,
    ValueListenable<int>? mudancas,
    VoidCallback? aoAlterarDados,
  }) : _repo = repo ?? app.repo,
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;
  final VoidCallback _aoAlterarDados;

  List<Cartao> _cartoes = const [];
  Set<int> _excluiveis = const {};

  List<Cartao> get cartoes => _cartoes;
  Set<int> get excluiveis => _excluiveis;

  @override
  Future<void> carregar() async {
    final cartoes = await _repo.listarCartoes();
    final excluiveis = await _repo.cartoesExcluiveis();
    if (descartado) return;
    _cartoes = cartoes;
    _excluiveis = excluiveis;
    notificar();
  }

  Future<void> salvar(Cartao cartao) async {
    await _repo.salvarCartao(cartao);
    _aoAlterarDados();
  }

  Future<void> alternarArquivado(Cartao cartao) async {
    await _repo.definirCartaoArquivado(cartao.id!, !cartao.arquivado);
    _aoAlterarDados();
  }

  Future<void> excluir(Cartao cartao) async {
    await _repo.excluirCartao(cartao.id!);
    _aoAlterarDados();
  }
}
