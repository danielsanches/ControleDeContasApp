import 'dart:async';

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
      ehCartao = false,
      arquivado = c.arquivada;

  FonteLancamento.cartao(Cartao c)
    : contaId = null,
      cartaoId = c.id,
      cartao = c,
      nome = c.nome,
      ehCartao = true,
      arquivado = c.arquivado;

  final int? contaId;
  final int? cartaoId;
  final Cartao? cartao;
  final String nome;
  final bool ehCartao;
  final bool arquivado;

  String get rotulo => arquivado ? '$nome (arquivado)' : nome;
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
           assistente ??
           (repo != null ? AssistenteLocal(repo) : app.assistente),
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
  SugestaoHistorico? _sugestao;
  Timer? _timerSugestao;
  Completer<void>? _aguardandoSugestao;
  int _versaoSugestao = 0;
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

  String get titulo =>
      '${edicao ? 'Editar' : 'Nova'} ${_tipo.nome.toLowerCase()}';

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
    final contas = (await _repo.listarContas()).toList();
    final cartoes = (await _repo.listarCartoes(incluirArquivados: false))
        .toList();
    final cats = (await _repo.listarTodasCategoriasAtivas()).toList();
    final e = existente;

    if (e != null) {
      // Na edição, mantém visíveis a conta, o cartão e a categoria históricos
      // mesmo que já tenham sido arquivados.
      if (e.contaId != null && !contas.any((c) => c.id == e.contaId)) {
        final todas = await _repo.listarContas(incluirArquivadas: true);
        for (final c in todas) {
          if (c.id == e.contaId) {
            contas.add(c);
            break;
          }
        }
      }
      if (e.cartaoId != null && !cartoes.any((c) => c.id == e.cartaoId)) {
        final todos = await _repo.listarCartoes();
        for (final c in todos) {
          if (c.id == e.cartaoId) {
            cartoes.add(c);
            break;
          }
        }
      }
      if (e.categoriaId != null) {
        final atual = cats.where((c) => c.id == e.categoriaId).firstOrNull;
        final faltaPai =
            atual?.paiId != null && !cats.any((c) => c.id == atual!.paiId);
        if (atual == null || faltaPai) {
          final todas = await _repo.listarTodasCategorias();
          if (atual == null) {
            final cat = todas.where((c) => c.id == e.categoriaId).firstOrNull;
            if (cat != null) {
              cats.add(cat);
              if (cat.paiId != null && !cats.any((c) => c.id == cat.paiId)) {
                final pai = todas.where((c) => c.id == cat.paiId).firstOrNull;
                if (pai != null) cats.add(pai);
              }
            }
          } else if (faltaPai) {
            final pai = todas.where((c) => c.id == atual.paiId).firstOrNull;
            if (pai != null) cats.add(pai);
          }
        }
      }
    }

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
    _cancelarSugestaoPendente();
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

  void _cancelarSugestaoPendente() {
    _timerSugestao?.cancel();
    _timerSugestao = null;
    _versaoSugestao++;
    final aguardando = _aguardandoSugestao;
    if (aguardando != null && !aguardando.isCompleted) {
      aguardando.complete();
    }
    _aguardandoSugestao = null;
  }

  Future<void> atualizarSugestao(String descricao) {
    _timerSugestao?.cancel();
    final aguardandoAnterior = _aguardandoSugestao;
    if (aguardandoAnterior != null && !aguardandoAnterior.isCompleted) {
      aguardandoAnterior.complete();
    }
    _aguardandoSugestao = null;
    final versao = ++_versaoSugestao;

    if (edicao || !_assistente.ativo.value) {
      if (_sugestao != null) {
        _sugestao = null;
        notificar();
      }
      return Future.value();
    }

    final completer = Completer<void>();
    _aguardandoSugestao = completer;
    _timerSugestao = Timer(const Duration(milliseconds: 200), () async {
      _timerSugestao = null;
      try {
        final sug = await _assistente.sugerirPorDescricao(
          descricao,
          tipo: _tipo,
          categorias: _categorias,
          contas: _contas,
          cartoes: _cartoes,
        );
        if (descartado || versao != _versaoSugestao) return;
        final jaAplicada =
            sug != null &&
            (sug.categoriaId == null || sug.categoriaId == _categoriaId) &&
            (sug.origemChave == null || sug.origemChave == _origem);
        _sugestao = jaAplicada ? null : sug;
        notificar();
      } finally {
        if (!completer.isCompleted) completer.complete();
        if (identical(_aguardandoSugestao, completer)) {
          _aguardandoSugestao = null;
        }
      }
    });
    return completer.future;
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
    _cancelarSugestaoPendente();
    _sugestao = null;
    notificar();
  }

  Future<Lancamento?> buscarPossivelDuplicidade({
    required String descricao,
    required int valorCentavos,
  }) async {
    if (edicao || !_assistente.ativo.value) return null;
    return _assistente.buscarPossivelDuplicidade(
      tipo: _tipo,
      descricao: descricao,
      valorCentavos: valorCentavos,
      data: _data,
    );
  }

  Future<bool> precisaPerguntarEscopo() async {
    if (!edicao || existente?.id == null) return false;
    final e = existente!;
    if (e.despesaFixa && e.serie != null) {
      if (!await _repo.serieEncerrada(e.serie!)) return true;
    }
    return _repo.temOcorrenciasPosteriores(e.id!);
  }

  Future<Lancamento?> _salvarInterno({
    required String descricao,
    required int valorCentavos,
    String? observacao,
    int? parcelas,
    bool proximos = false,
    bool criarOutra = false,
    bool verificarDuplicidade = false,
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
      if (verificarDuplicidade) {
        final duplicado = await _repo.salvarLancamentoSeSemDuplicidade(
          l,
          proximos: proximos,
          manterFaturaInformada: manterFaturaManual,
        );
        if (duplicado != null) return duplicado;
      } else {
        await _repo.salvarLancamento(
          l,
          proximos: proximos,
          manterFaturaInformada: manterFaturaManual,
        );
      }
      _aoAlterarDados();
      if (criarOutra) {
        _confirmado = false;
        _fixa = false;
        _parcelado = false;
        _sugestao = null;
        _cancelarSugestaoPendente();
      }
      return null;
    } finally {
      _salvando = false;
      notificar();
    }
  }

  Future<void> salvar({
    required String descricao,
    required int valorCentavos,
    String? observacao,
    int? parcelas,
    bool proximos = false,
    bool criarOutra = false,
  }) async {
    await _salvarInterno(
      descricao: descricao,
      valorCentavos: valorCentavos,
      observacao: observacao,
      parcelas: parcelas,
      proximos: proximos,
      criarOutra: criarOutra,
    );
  }

  /// Salva em uma transação só; se houver repetido, não grava e devolve o
  /// lançamento encontrado para a tela confirmar. Com o assistente desligado,
  /// grava direto (como [salvar]).
  Future<Lancamento?> salvarVerificandoDuplicidade({
    required String descricao,
    required int valorCentavos,
    String? observacao,
    int? parcelas,
    bool proximos = false,
    bool criarOutra = false,
  }) {
    if (edicao || !_assistente.ativo.value) {
      return _salvarInterno(
        descricao: descricao,
        valorCentavos: valorCentavos,
        observacao: observacao,
        parcelas: parcelas,
        proximos: proximos,
        criarOutra: criarOutra,
      );
    }
    return _salvarInterno(
      descricao: descricao,
      valorCentavos: valorCentavos,
      observacao: observacao,
      parcelas: parcelas,
      proximos: proximos,
      criarOutra: criarOutra,
      verificarDuplicidade: true,
    );
  }

  @override
  void dispose() {
    _cancelarSugestaoPendente();
    super.dispose();
  }
}
