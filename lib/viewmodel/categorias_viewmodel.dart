import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class CategoriasViewModel extends BaseViewModel {
  CategoriasViewModel({
    Repositorio? repo,
    ValueListenable<int>? mudancas,
    VoidCallback? aoAlterarDados,
  }) : _repo = repo ?? app.repo,
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;
  final VoidCallback _aoAlterarDados;

  TipoCategoria _tipo = TipoCategoria.despesa;
  List<Categoria> _pais = const [];
  List<Categoria> _arquivadas = const [];
  Set<int> _excluiveis = const {};

  TipoCategoria get tipo => _tipo;
  List<Categoria> get pais => _pais;
  List<Categoria> get arquivadas => _arquivadas;
  Set<int> get excluiveis => _excluiveis;

  @override
  Future<void> carregar() async {
    final pais = await _repo.listarCategorias(_tipo);
    final arquivadas = await _repo.listarCategoriasArquivadas(_tipo);
    final excluiveis = await _repo.categoriasExcluiveis();
    if (descartado) return;
    _pais = pais;
    _arquivadas = arquivadas;
    _excluiveis = excluiveis;
    notificar();
  }

  Future<void> definirTipo(TipoCategoria novo) {
    _tipo = novo;
    return carregar();
  }

  Future<void> salvar(Categoria categoria) async {
    await _repo.salvarCategoria(categoria);
    _aoAlterarDados();
  }

  Future<void> arquivar(int id) async {
    await _repo.arquivarCategoria(id);
    _aoAlterarDados();
  }

  Future<void> reativar(int id) async {
    await _repo.reativarCategoria(id);
    _aoAlterarDados();
  }

  Future<void> excluir(int id) async {
    await _repo.excluirCategoria(id);
    _aoAlterarDados();
  }
}
