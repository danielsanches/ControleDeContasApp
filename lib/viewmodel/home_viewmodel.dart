import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/assistente_local.dart';
import '../data/relatorio.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class HomeViewModel extends BaseViewModel {
  HomeViewModel({
    Repositorio? repo,
    RelatorioServico? relatorio,
    AssistenteLocal? assistente,
    ValueListenable<int>? mudancas,
    DateTime Function()? agora,
  }) : _repo = repo ?? app.repo,
       _relatorio = relatorio ?? app.relatorio,
       _assistente =
           assistente ?? (repo != null ? AssistenteLocal(repo) : app.assistente),
       _agora = agora ?? DateTime.now,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;
  final RelatorioServico _relatorio;
  final AssistenteLocal _assistente;
  final DateTime Function() _agora;

  String _nome = '';
  int _receitas = 0;
  int _despesas = 0;
  List<RelCategoria> _gastos = const [];
  DicaMensal? _dica;
  bool _dicaDispensada = false;
  bool _pronto = false;

  String get nome => _nome;
  int get receitas => _receitas;
  int get despesas => _despesas;
  List<RelCategoria> get gastos => _gastos;
  DicaMensal? get dica =>
      (_dicaDispensada || !_assistente.ativo.value) ? null : _dica;
  bool get pronto => _pronto;
  DateTime get hoje => _agora();

  void dispensarDica() {
    _dicaDispensada = true;
    notificar();
  }

  @override
  Future<void> carregar() async {
    final data = _agora();
    final usuario = await _repo.obterUsuario();
    final (receitas, despesas) = await _repo.totaisMes(data.year, data.month);
    final rel = await _relatorio.obter(data.year, data.month);
    final dica = _assistente.ativo.value
        ? await _assistente.gerarPulsoMensal(data)
        : null;
    if (descartado) return;
    _nome = usuario.nomeExibicao;
    _receitas = receitas;
    _despesas = despesas;
    _gastos = rel.despesas;
    _dica = dica;
    _pronto = true;
    notificar();
  }
}
