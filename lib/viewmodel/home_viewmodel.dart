import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/relatorio.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class HomeViewModel extends BaseViewModel {
  HomeViewModel({
    Repositorio? repo,
    RelatorioServico? relatorio,
    ValueListenable<int>? mudancas,
    DateTime Function()? agora,
  }) : _repo = repo ?? app.repo,
       _relatorio = relatorio ?? app.relatorio,
       _agora = agora ?? DateTime.now,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;
  final RelatorioServico _relatorio;
  final DateTime Function() _agora;

  String _nome = '';
  int _receitas = 0;
  int _despesas = 0;
  List<RelCategoria> _gastos = const [];
  bool _pronto = false;

  String get nome => _nome;
  int get receitas => _receitas;
  int get despesas => _despesas;
  List<RelCategoria> get gastos => _gastos;
  bool get pronto => _pronto;
  DateTime get hoje => _agora();

  @override
  Future<void> carregar() async {
    final data = _agora();
    final usuario = await _repo.obterUsuario();
    final (receitas, despesas) = await _repo.totaisMes(data.year, data.month);
    final rel = await _relatorio.obter(data.year, data.month);
    if (descartado) return;
    _nome = usuario.nomeExibicao;
    _receitas = receitas;
    _despesas = despesas;
    _gastos = rel.despesas;
    _pronto = true;
    notificar();
  }
}
