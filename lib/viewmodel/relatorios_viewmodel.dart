import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/relatorio.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'base_viewmodel.dart';

class RelatoriosViewModel extends BaseViewModel {
  RelatoriosViewModel({
    Repositorio? repo,
    RelatorioServico? relatorio,
    ValueListenable<int>? mudancas,
    DateTime? referencia,
  }) : _repo = repo ?? app.repo,
       _relatorio = relatorio ?? app.relatorio,
       _ano = (referencia ?? DateTime.now()).year,
       _mes = (referencia ?? DateTime.now()).month,
       super(mudancas: mudancas ?? app.mudancas);

  static const chaveBase = 'relatorio_base_cartao';

  final Repositorio _repo;
  final RelatorioServico _relatorio;

  int _ano;
  int _mes;
  bool _despesas = true;
  String _periodo = 'mensal';
  final RelFiltros filtros = RelFiltros();
  Relatorio? _rel;
  List<Cartao> _cartoes = const [];
  List<Categoria> _pais = const [];
  bool _baseLida = false;

  int get ano => _ano;
  int get mes => _mes;
  bool get despesas => _despesas;
  String get periodo => _periodo;
  Relatorio? get rel => _rel;
  List<Cartao> get cartoes => _cartoes;
  List<Categoria> get pais => _pais;

  bool get temFiltro =>
      filtros.temPeriodo ||
      filtros.categoriaPaiId != null ||
      filtros.subCategoriaId != null ||
      filtros.cartaoId != null ||
      filtros.confirmado != null;

  List<RelCategoria> get itens {
    final r = _rel;
    if (r == null) return const [];
    return _despesas ? r.despesas : r.receitas;
  }

  int get total {
    final r = _rel;
    if (r == null) return 0;
    return _despesas ? r.totalDespesas : r.totalReceitas;
  }

  RelGrafico? get grafico {
    final r = _rel;
    if (r == null) return null;
    final evolucao = _despesas ? r.evolucaoDespesas : r.evolucaoReceitas;
    return switch (_periodo) {
      'diario' => evolucao.diario,
      'semanal' => evolucao.semanal,
      _ => evolucao.mensal,
    };
  }

  @override
  Future<void> carregar() async {
    if (!_baseLida) {
      // A escolha "fatura x compra" fica salva no aparelho.
      final salvo = await _repo.obterPreferencia(chaveBase);
      filtros.baseCartao = salvo == BaseCartao.compra.name
          ? BaseCartao.compra
          : BaseCartao.fatura;
      _baseLida = true;
    }
    final rel = await _relatorio.obter(_ano, _mes, filtros);
    final cartoes = await _repo.listarCartoes();
    final pais = await _repo.listarCategorias(
      _despesas ? TipoCategoria.despesa : TipoCategoria.receita,
    );
    if (descartado) return;
    _rel = rel;
    _cartoes = cartoes;
    _pais = pais;
    notificar();
  }

  Future<void> trocarMes(int ano, int mes) {
    _ano = ano;
    _mes = mes;
    filtros.dataInicio = null;
    filtros.dataFim = null;
    return carregar();
  }

  Future<void> aplicarFiltros(RelFiltros editados) {
    filtros.copiarDe(editados);
    return carregar();
  }

  Future<void> limparPeriodo() {
    filtros.dataInicio = null;
    filtros.dataFim = null;
    return carregar();
  }

  Future<void> definirBaseCartao(BaseCartao escolha) async {
    if (escolha == filtros.baseCartao) return;
    filtros.baseCartao = escolha;
    await _repo.salvarPreferencia(chaveBase, escolha.name);
    await carregar();
  }

  Future<void> definirDespesas(bool valor) {
    _despesas = valor;
    filtros.categoriaPaiId = null;
    filtros.subCategoriaId = null;
    return carregar();
  }

  void definirPeriodo(String novo) {
    _periodo = novo;
    notificar();
  }
}
