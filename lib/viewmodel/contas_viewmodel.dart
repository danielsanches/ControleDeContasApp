import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class ContasViewModel extends BaseViewModel {
  ContasViewModel({
    Repositorio? repo,
    ValueListenable<int>? mudancas,
    VoidCallback? aoAlterarDados,
  }) : _repo = repo ?? app.repo,
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;
  final VoidCallback _aoAlterarDados;

  List<Conta> _contas = const [];
  Set<int> _excluiveis = const {};

  List<Conta> get contas => _contas;
  Set<int> get excluiveis => _excluiveis;

  @override
  Future<void> carregar() async {
    final contas = await _repo.listarContas(incluirArquivadas: true);
    final excluiveis = await _repo.contasExcluiveis();
    if (descartado) return;
    _contas = contas;
    _excluiveis = excluiveis;
    notificar();
  }

  Future<void> salvar(Conta conta) async {
    await _repo.salvarConta(conta);
    _aoAlterarDados();
  }

  Future<void> alternarArquivada(Conta conta) async {
    await _repo.definirContaArquivada(conta.id!, !conta.arquivada);
    _aoAlterarDados();
  }

  Future<void> excluir(Conta conta) async {
    await _repo.excluirConta(conta.id!);
    _aoAlterarDados();
  }
}
