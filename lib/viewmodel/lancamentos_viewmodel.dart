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
  LancamentosMes? _dadosMes;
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
    final dados = await _repo.listarLancamentos(_ano, _mes, null);
    final cartoes = await _repo.listarCartoes();
    if (descartado) return;
    _dadosMes = dados;
    _cartoes = cartoes;
    _aplicarFiltro();
    notificar();
  }

  void _aplicarFiltro() {
    final base = _dadosMes;
    if (base == null) {
      _dados = null;
      return;
    }
    final termo = _filtro.trim().toLowerCase();
    if (termo.isEmpty) {
      _dados = base;
      return;
    }
    final itens = base.itens.where((item) {
      final l = item.lancamento;
      return l.descricaoExibicao.toLowerCase().contains(termo) ||
          (l.observacao?.toLowerCase().contains(termo) ?? false) ||
          (item.categoriaNome?.toLowerCase().contains(termo) ?? false) ||
          (item.contaNome?.toLowerCase().contains(termo) ?? false) ||
          (item.subDescricao?.toLowerCase().contains(termo) ?? false);
    }).toList();
    _dados = LancamentosMes(itens: itens, resumo: base.resumo);
  }

  Future<void> trocarMes(int ano, int mes) {
    _ano = ano;
    _mes = mes;
    return carregar();
  }

  Future<void> definirFiltro(String valor) async {
    _filtro = valor;
    _aplicarFiltro();
    notificar();
  }

  Future<void> alternarBusca() async {
    _buscando = !_buscando;
    if (!_buscando) {
      _filtro = '';
      _aplicarFiltro();
    }
    notificar();
  }
}
