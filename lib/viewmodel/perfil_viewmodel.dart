import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class PerfilViewModel extends BaseViewModel {
  PerfilViewModel({Repositorio? repo, VoidCallback? aoAlterarDados})
    : _repo = repo ?? app.repo,
      _aoAlterarDados = aoAlterarDados ?? app.notificar;

  final Repositorio _repo;
  final VoidCallback _aoAlterarDados;

  Usuario? _usuario;
  bool _pronto = false;

  Usuario? get usuario => _usuario;
  bool get pronto => _pronto;

  @override
  Future<void> carregar() async {
    final u = await _repo.obterUsuario();
    if (descartado) return;
    _usuario = u;
    _pronto = true;
    notificar();
  }

  Future<void> salvar({
    required String nomeExibicao,
    required String email,
  }) async {
    final atualizado = Usuario(nomeExibicao: nomeExibicao, email: email);
    await _repo.salvarUsuario(atualizado);
    _usuario = atualizado;
    _aoAlterarDados();
    notificar();
  }
}
