import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/assistente_local.dart';
import '../data/leitor_comprovante.dart';
import '../data/repositorio.dart';
import '../models.dart';
import '../ui/util.dart';
import 'base_viewmodel.dart';

/// Conta ou cartão selecionável como origem de um lançamento.
class FonteLancamento {
  FonteLancamento.conta(Conta c)
    : contaId = c.id,
      cartaoId = null,
      cartao = null,
      nome = c.nome,
      ehCartao = false;

  FonteLancamento.cartao(Cartao c)
    : contaId = null,
      cartaoId = c.id,
      cartao = c,
      nome = c.nome,
      ehCartao = true;

  final int? contaId;
  final int? cartaoId;
  final Cartao? cartao;
  final String nome;
  final bool ehCartao;

  String get chave => ehCartao ? 'cartao:$cartaoId' : 'conta:$contaId';
}

class LancamentoFormViewModel extends BaseViewModel {
  LancamentoFormViewModel({
    this.existente,
    TipoLancamento? tipo,
    Repositorio? repo,
    AssistenteLocal? assistente,
    VoidCallback? aoAlterarDados,
    DateTime Function()? agora,
  }) : _repo = repo ?? app.repo,
       _assistente =
           assistente ?? (repo != null ? AssistenteLocal(repo) : app.assistente),
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       _agora = agora ?? DateTime.now,
       _tipo = existente?.tipo ?? tipo ?? TipoLancamento.despesa,
       _data = existente?.data ?? (agora ?? DateTime.now)();

  final Lancamento? existente;
  final Repositorio _repo;
  final AssistenteLocal _assistente;
  final VoidCallback _aoAlterarDados;
  final DateTime Function() _agora;

  TipoLancamento _tipo;
  DateTime _data;
  bool _confirmado = false;
  bool _fixa = false;
  bool _parcelado = false;
  String? _origem;
  int? _categoriaId;
  bool _faturaAlterada = false;
  DateTime? _faturaManual;

  List<FonteLancamento> _fontes = const [];
  List<Conta> _contas = const [];
  List<Cartao> _cartoes = const [];
  List<Categoria> _categorias = const [];
  List<Lancamento> _recentes = const [];
  SugestaoHistorico? _sugestao;
  bool _pronto = false;
  bool _salvando = false;

  bool get edicao => existente != null;
  bool get ehParcela =>
      existente != null &&
      (existente!.parcela != null || (existente!.parcelas ?? 1) > 1);
  TipoLancamento get tipo => _tipo;
  DateTime get data => _data;
  bool get confirmado => _confirmado;
  bool get fixa => _fixa;
  bool get parcelado => _parcelado;
  String? get origem => _origem;
  int? get categoriaId => _categoriaId;
  bool get pronto => _pronto;
  bool get salvando => _salvando;
  bool get assistenteAtivo => _assistente.ativo.value;
  bool get leituraCupomDisponivel => _assistente.leituraCupomDisponivel;
  SugestaoHistorico? get sugestao => _sugestao;

  String get titulo => '${edicao ? 'Editar' : 'Nova'} ${_tipo.nome.toLowerCase()}';

  /// Receita só entra em conta; despesa aceita também cartão.
  List<FonteLancamento> get fontesOrigem => _tipo == TipoLancamento.receita
      ? _fontes.where((f) => !f.ehCartao).toList()
      : _fontes;

  List<Categoria> get categoriasDoTipo {
    final tipoCat = _tipo == TipoLancamento.receita
        ? TipoCategoria.receita
        : TipoCategoria.despesa;
    final doTipo = _categorias.where((c) => c.tipo == tipoCat).toList();
    final pais = doTipo.where((c) => c.paiId == null).toList();
    final ordenadas = <Categoria>[];
    for (final pai in pais) {
      ordenadas.add(pai);
      ordenadas.addAll(doTipo.where((c) => c.paiId == pai.id));
    }
    return ordenadas;
  }

  FonteLancamento? acharFonte(String? chave) {
    for (final f in _fontes) {
      if (f.chave == chave) return f;
    }
    return null;
  }

  Cartao? get cartaoSelecionado =>
      _tipo == TipoLancamento.despesa ? acharFonte(_origem)?.cartao : null;

  bool get podeMoverFatura {
    final e = existente;
    return edicao &&
        _tipo == TipoLancamento.despesa &&
        e?.cartaoId != null &&
        cartaoSelecionado?.id == e!.cartaoId &&
        formatarDataIso(_data) == formatarDataIso(e.data);
  }

  String? get textoMesCartao {
    if (_tipo != TipoLancamento.despesa) return null;
    final cartao = cartaoSelecionado;
    if (cartao == null) return null;

    final e = existente;
    final DateTime? vencimento;
    if (_faturaAlterada && podeMoverFatura) {
      vencimento = _faturaManual;
    } else {
      final mantemFatura =
          e != null &&
          e.fatura != null &&
          e.cartaoId == cartao.id &&
          formatarDataIso(e.data) == formatarDataIso(_data);
      vencimento = mantemFatura ? e.fatura : faturaDe(cartao, _data);
    }

    if (vencimento == null) {
      return 'Será lançado em ${nomeMes(_data.month)} de ${_data.year}';
    }
    final diaMes =
        '${vencimento.day.toString().padLeft(2, '0')}/${vencimento.month.toString().padLeft(2, '0')}';
    return 'Será lançado em ${nomeMes(vencimento.month)} de ${vencimento.year} (vencimento $diaMes)';
  }

  void moverFatura(int meses) {
    if (!podeMoverFatura || meses == 0) return;
    final base = existente!.copiar()
      ..data = DateTime(_data.year, _data.month, _data.day)
      ..fatura = _faturaAlterada ? _faturaManual : existente!.fatura;
    _faturaManual = deslocarFatura(base, cartaoSelecionado, meses);
    _faturaAlterada = true;
    notificar();
  }

  @override
  Future<void> carregar() async {
    final contas = await _repo.listarContas();
    final cartoes = await _repo.listarCartoes(incluirArquivados: false);
    final cats = await _repo.listarTodasCategoriasAtivas();
    final e = existente;

    _contas = contas;
    _cartoes = cartoes;
    _fontes = [
      ...contas.map(FonteLancamento.conta),
      ...cartoes.map(FonteLancamento.cartao),
    ];
    _categorias = cats;

    if (e != null) {
      _confirmado = e.confirmado;
      _fixa = ehParcela ? false : e.despesaFixa;
      _categoriaId = e.categoriaId;
      _origem = e.cartaoId != null
          ? 'cartao:${e.cartaoId}'
          : (e.contaId != null ? 'conta:${e.contaId}' : null);
    } else if (_tipo == TipoLancamento.despesa) {
      final (contaId, cartaoId) = await _repo.formaPagamentoDespesaPreferida();
      _origem = cartaoId != null
          ? 'cartao:$cartaoId'
          : (contaId != null ? 'conta:$contaId' : null);
    }
    _origem ??= fontesOrigem.isNotEmpty ? fontesOrigem.first.chave : null;
    if (e == null && _assistente.ativo.value) {
      _recentes = await _assistente.listarRecentes(_data);
    }

    if (descartado) return;
    _pronto = true;
    notificar();
  }

  void definirTipo(TipoLancamento novo) {
    _tipo = novo;
    if (_tipo == TipoLancamento.despesa) _confirmado = false;
    _categoriaId = null;
    if (acharFonte(_origem) == null ||
        !fontesOrigem.any((f) => f.chave == _origem)) {
      _origem = fontesOrigem.isNotEmpty ? fontesOrigem.first.chave : null;
    }
    notificar();
  }

  void definirData(DateTime nova) {
    _data = nova;
    _faturaAlterada = false;
    _faturaManual = null;
    notificar();
  }

  void definirOrigem(String? chave) {
    _origem = chave;
    _faturaAlterada = false;
    _faturaManual = null;
    notificar();
  }

  void definirCategoria(int? id) {
    _categoriaId = id;
    notificar();
  }

  void definirConfirmado(bool valor) {
    _confirmado = valor;
    notificar();
  }

  void definirFixa(bool valor) {
    if (ehParcela && valor) return;
    _fixa = valor;
    if (valor) _parcelado = false;
    notificar();
  }

  void definirParcelado(bool valor) {
    _parcelado = valor;
    notificar();
  }

  void _aplicarRascunhoNoEstado(RascunhoLancamento rascunho) {
    if (rascunho.tipo != _tipo) {
      definirTipo(rascunho.tipo);
    }
    if (rascunho.data != null) _data = rascunho.data!;
    if (rascunho.origemChave != null &&
        fontesOrigem.any((f) => f.chave == rascunho.origemChave)) {
      _origem = rascunho.origemChave;
    }
    if (rascunho.categoriaId != null &&
        categoriasDoTipo.any((c) => c.id == rascunho.categoriaId)) {
      _categoriaId = rascunho.categoriaId;
    }
    if (rascunho.parcelas != null && rascunho.parcelas! >= 2) {
      _fixa = false;
      _parcelado = true;
    } else if (rascunho.fixa) {
      _fixa = true;
      _parcelado = false;
    } else {
      _parcelado = false;
    }
    _sugestao = null;
    notificar();
  }

  Future<RascunhoLancamento> aplicarTextoRapido(String texto) async {
    final rascunho = await _assistente.interpretarTextoInteligente(
      texto,
      tipoPadrao: _tipo,
      hoje: _agora(),
      categorias: _categorias,
      contas: _contas,
      cartoes: _cartoes,
    );
    if (descartado || !rascunho.temAlgoUtil) return rascunho;
    _aplicarRascunhoNoEstado(rascunho);
    return rascunho;
  }

  Future<ResultadoComprovante?> lerComprovante(
    OrigemImagemComprovante origem,
  ) async {
    final textoOcr = await _assistente.leitorComprovante.lerTexto(origem);
    if (descartado || textoOcr == null || textoOcr.trim().isEmpty) return null;
    final res = await _assistente.interpretarTextoComprovante(
      textoOcr,
      hoje: _agora(),
      categorias: _categorias,
      contas: _contas,
      cartoes: _cartoes,
    );
    if (descartado) return null;
    if (res.rascunho.temAlgoUtil) {
      _aplicarRascunhoNoEstado(res.rascunho);
    }
    return res;
  }

  Future<ResultadoComprovante?> recuperarComprovantePendente() async {
    if (edicao || !leituraCupomDisponivel) return null;
    final textoOcr = await _assistente.leitorComprovante
        .recuperarTextoPendente();
    if (descartado || textoOcr == null || textoOcr.trim().isEmpty) return null;
    final res = await _assistente.interpretarTextoComprovante(
      textoOcr,
      hoje: _agora(),
      categorias: _categorias,
      contas: _contas,
      cartoes: _cartoes,
    );
    if (descartado) return null;
    if (res.rascunho.temAlgoUtil) {
      _aplicarRascunhoNoEstado(res.rascunho);
    }
    return res;
  }

  Future<void> atualizarSugestao(String descricao) async {
    if (edicao || !_assistente.ativo.value) {
      if (_sugestao != null) {
        _sugestao = null;
        notificar();
      }
      return;
    }
    final sug = await _assistente.sugerirPorDescricao(
      descricao,
      tipo: _tipo,
      categorias: _categorias,
      contas: _contas,
      cartoes: _cartoes,
    );
    if (descartado) return;
    final jaAplicada =
        sug != null &&
        (sug.categoriaId == null || sug.categoriaId == _categoriaId) &&
        (sug.origemChave == null || sug.origemChave == _origem);
    _sugestao = jaAplicada ? null : sug;
    notificar();
  }

  void aplicarSugestao() {
    final sug = _sugestao;
    if (sug == null) return;
    if (sug.categoriaId != null &&
        categoriasDoTipo.any((c) => c.id == sug.categoriaId)) {
      _categoriaId = sug.categoriaId;
    }
    if (sug.origemChave != null &&
        fontesOrigem.any((f) => f.chave == sug.origemChave)) {
      _origem = sug.origemChave;
    }
    _sugestao = null;
    notificar();
  }

  Lancamento? buscarPossivelDuplicidade({
    required String descricao,
    required int valorCentavos,
  }) {
    if (edicao || !_assistente.ativo.value) return null;
    return AssistenteLocal.acharDuplicidadeEmLista(
      _recentes,
      tipo: _tipo,
      descricao: descricao,
      valorCentavos: valorCentavos,
      data: _data,
    );
  }

  Future<bool> precisaPerguntarEscopo() async {
    if (!edicao || existente?.id == null) return false;
    return _repo.temOcorrenciasPosteriores(existente!.id!);
  }

  Future<void> salvar({
    required String descricao,
    required int valorCentavos,
    String? observacao,
    int? parcelas,
    bool proximos = false,
    bool criarOutra = false,
  }) async {
    final fonte = acharFonte(_origem);
    final obs = observacao?.trim() ?? '';
    final l = existente?.copiar() ?? Lancamento();
    l
      ..descricao = descricao.trim()
      ..valor = valorCentavos
      ..data = DateTime(_data.year, _data.month, _data.day)
      ..tipo = _tipo
      ..contaId = fonte?.contaId
      ..cartaoId = fonte?.cartaoId
      ..categoriaId = _categoriaId
      ..observacao = obs.isEmpty ? null : obs
      ..confirmado = _confirmado
      ..despesaFixa = ehParcela ? false : _fixa
      ..parcelas = edicao
          ? existente!.parcelas
          : ((_parcelado && !_fixa) ? parcelas : null);

    final manterFaturaManual = _faturaAlterada && podeMoverFatura;
    if (manterFaturaManual) {
      l.fatura = _faturaManual;
    }

    _salvando = true;
    notificar();
    try {
      await _repo.salvarLancamento(
        l,
        proximos: proximos,
        manterFaturaInformada: manterFaturaManual,
      );
      _aoAlterarDados();
      if (criarOutra) {
        _confirmado = false;
        _recentes = [..._recentes, l];
      }
    } finally {
      _salvando = false;
      notificar();
    }
  }
}
