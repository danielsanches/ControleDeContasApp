import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import '../ui/lancamento_widgets.dart';
import 'base_viewmodel.dart';

class LancamentosViewModel extends BaseViewModel {
  LancamentosViewModel({
    Repositorio? repo,
    ValueListenable<int>? mudancas,
    DateTime? referencia,
  }) : _repo = repo ?? app.repo,
       _ano = (referencia ?? DateTime.now()).year,
       _mes = (referencia ?? DateTime.now()).month,
       super(mudancas: mudancas ?? app.mudancas);

  final Repositorio _repo;

  int _ano;
  int _mes;
  String _filtro = '';
  bool _buscando = false;
  LancamentosMes? _dados;
  List<Cartao> _cartoes = const [];

  int get ano => _ano;
  int get mes => _mes;
  String get filtro => _filtro;
  bool get buscando => _buscando;
  LancamentosMes? get dados => _dados;
  List<Cartao> get cartoes => _cartoes;

  ({List<GrupoCartao> cartoes, List<LancamentoItem> outros}) get separados =>
      separarCartoes(_dados?.itens ?? const [], _cartoes);

  @override
  Future<void> carregar() async {
    final dados = await _repo.listarLancamentos(_ano, _mes, _filtro);
    final cartoes = await _repo.listarCartoes();
    if (descartado) return;
    _dados = dados;
    _cartoes = cartoes;
    notificar();
  }

  Future<void> trocarMes(int ano, int mes) {
    _ano = ano;
    _mes = mes;
    return carregar();
  }

  Future<void> definirFiltro(String valor) {
    _filtro = valor;
    return carregar();
  }

  Future<void> alternarBusca() async {
    _buscando = !_buscando;
    if (!_buscando) {
      _filtro = '';
      notificar();
      await carregar();
    } else {
      notificar();
    }
  }
}
