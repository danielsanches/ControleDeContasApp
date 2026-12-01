import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'componentes.dart';
import 'util.dart';

/// Conta ou cartão selecionável.
class _Fonte {
  _Fonte.conta(Conta c)
      : contaId = c.id,
        cartaoId = null,
        cartao = null,
        nome = c.nome,
        ehCartao = false;
  _Fonte.cartao(Cartao c)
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

class LancamentoFormPage extends StatefulWidget {
  const LancamentoFormPage({super.key, this.existente, this.tipo});
  final Lancamento? existente;
  final TipoLancamento? tipo;

  @override
  State<LancamentoFormPage> createState() => _LancamentoFormPageState();
}

class _LancamentoFormPageState extends State<LancamentoFormPage> {
  final _chave = GlobalKey<FormState>();
  final _descricao = TextEditingController();
  final _valor = TextEditingController(text: textoMoedaDe(0));
  final _observacao = TextEditingController();
  final _parcelas = TextEditingController();

  late TipoLancamento _tipo;
  late DateTime _data;
  bool _confirmado = false;
  bool _fixa = false;
  bool _parcelado = false;
  String? _origem; // chave de _Fonte
  int? _categoriaId;

  List<_Fonte> _fontes = [];
  List<Categoria> _categorias = [];
  bool _pronto = false;
  bool _salvando = false;

  bool get _edicao => widget.existente != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    _tipo = e?.tipo ?? widget.tipo ?? TipoLancamento.despesa;
    _data = e?.data ?? DateTime.now();
    _iniciar();
  }

  Future<void> _iniciar() async {
    final contas = await app.repo.listarContas();
    final cartoes = await app.repo.listarCartoes(incluirArquivados: false);
    final cats = await app.repo.listarTodasCategoriasAtivas();
    final e = widget.existente;

    _fontes = [
      ...contas.map(_Fonte.conta),
      ...cartoes.map(_Fonte.cartao),
    ];
    _categorias = cats;

    if (e != null) {
      _descricao.text = e.descricao;
      _valor.text = textoMoedaDe(e.valor);
      _observacao.text = e.observacao ?? '';
      _confirmado = e.confirmado;
      _fixa = e.despesaFixa;
      _categoriaId = e.categoriaId;
      _origem = e.cartaoId != null
          ? 'cartao:${e.cartaoId}'
          : (e.contaId != null ? 'conta:${e.contaId}' : null);
    } else if (_tipo == TipoLancamento.despesa) {
      final (contaId, cartaoId) = await app.repo.formaPagamentoDespesaPreferida();
      _origem = cartaoId != null
          ? 'cartao:$cartaoId'
          : (contaId != null ? 'conta:$contaId' : null);
    }
    _origem ??= _fontesOrigem.isNotEmpty ? _fontesOrigem.first.chave : null;

    if (mounted) setState(() => _pronto = true);
  }

  /// Receita só entra em conta; despesa aceita também cartão.
  List<_Fonte> get _fontesOrigem => _tipo == TipoLancamento.receita
      ? _fontes.where((f) => !f.ehCartao).toList()
      : _fontes;

  List<Categoria> get _categoriasDoTipo {
    final tipo = _tipo == TipoLancamento.receita ? TipoCategoria.receita : TipoCategoria.despesa;
    final doTipo = _categorias.where((c) => c.tipo == tipo).toList();
    final pais = doTipo.where((c) => c.paiId == null).toList();
    final ordenadas = <Categoria>[];
    for (final pai in pais) {
      ordenadas.add(pai);
      ordenadas.addAll(doTipo.where((c) => c.paiId == pai.id));
    }
    return ordenadas;
  }

  _Fonte? _achar(String? chave) {
    for (final f in _fontes) {
      if (f.chave == chave) return f;
    }
    return null;
  }

  String? _textoMesCartao() {
    if (_tipo != TipoLancamento.despesa) return null;
    final cartao = _achar(_origem)?.cartao;
    if (cartao == null) return null;

    final e = widget.existente;
    final mantemFatura = e != null &&
        e.fatura != null &&
        e.cartaoId == cartao.id &&
        formatarDataIso(e.data) == formatarDataIso(_data);
    final vencimento = mantemFatura ? e.fatura : faturaDe(cartao, _data);

    if (vencimento == null) {
      return 'Será lançado em ${nomeMes(_data.month)} de ${_data.year}';
    }
    final diaMes =
        '${vencimento.day.toString().padLeft(2, '0')}/${vencimento.month.toString().padLeft(2, '0')}';
    return 'Será lançado em ${nomeMes(vencimento.month)} de ${vencimento.year} (vencimento $diaMes)';
  }

  Widget _itemCategoria(Categoria c, {required bool recuarSub}) => Row(
        children: [
          if (recuarSub && c.paiId != null) const SizedBox(width: 16),
          IconeCategoria(icone: c.icone, cor: c.cor, tamanho: 24),
          const SizedBox(width: 8),
          Flexible(child: Text(c.nome, overflow: TextOverflow.ellipsis)),
        ],
      );

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _data = d);
  }

  Future<void> _salvar({bool criarOutra = false}) async {
    if (!_chave.currentState!.validate()) return;

    final origem = _achar(_origem);
    final l = widget.existente?.copiar() ?? Lancamento();
    l
      ..descricao = _descricao.text.trim()
      ..valor = centavosDe(_valor.text)
      ..data = DateTime(_data.year, _data.month, _data.day)
      ..tipo = _tipo
      ..contaId = origem?.contaId
      ..cartaoId = origem?.cartaoId
      ..categoriaId = _categoriaId
      ..observacao = _observacao.text.trim().isEmpty ? null : _observacao.text.trim()
      ..confirmado = _confirmado
      ..despesaFixa = _fixa
      ..parcelas = _edicao
          ? widget.existente!.parcelas
          : ((_parcelado && !_fixa) ? int.tryParse(_parcelas.text) : null);

    var proximos = false;
    if (_edicao && await app.repo.temOcorrenciasPosteriores(l.id!)) {
      if (!mounted) return;
      final escolha = await perguntarEscopo(context, acao: 'Atualizar');
      if (escolha == null) return;
      proximos = escolha;
    }

    setState(() => _salvando = true);
    try {
      await app.repo.salvarLancamento(l, proximos: proximos);
      app.notificar();
      if (!mounted) return;
      if (criarOutra) {
        _descricao.clear();
        _valor.text = textoMoedaDe(0);
        _observacao.clear();
        setState(() {
          _confirmado = false;
          _salvando = false;
        });
        mostrarMensagem(context, 'Lançamento salvo.');
      } else {
        Navigator.pop(context);
      }
    } on RegraNegocioException catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = '${_edicao ? 'Editar' : 'Nova'} ${_tipo.nome.toLowerCase()}';

    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: !_pronto
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _chave,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!_edicao)
                    SegmentedButton<TipoLancamento>(
                      segments: [
                        for (final t in TipoLancamento.values)
                          ButtonSegment(value: t, label: Text(t.nome)),
                      ],
                      selected: {_tipo},
                      onSelectionChanged: (s) => setState(() {
                        _tipo = s.first;
                        if (_tipo == TipoLancamento.despesa) _confirmado = false;
                        _categoriaId = null;
                        if (_achar(_origem) == null ||
                            !_fontesOrigem.any((f) => f.chave == _origem)) {
                          _origem = _fontesOrigem.isNotEmpty ? _fontesOrigem.first.chave : null;
                        }
                      }),
                    ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descricao,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Descrição',
                      border: const OutlineInputBorder(),
                      helperText: widget.existente?.parcela == null
                          ? null
                          : 'Parcela ${widget.existente!.parcela} de ${widget.existente!.parcelas}',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Informe a descrição' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _valor,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, MoedaFormatter()],
                    decoration: const InputDecoration(
                        labelText: 'Valor', prefixText: r'R$ ', border: OutlineInputBorder()),
                    validator: (v) =>
                        centavosDe(v ?? '') <= 0 ? 'Informe um valor maior que zero' : null,
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: _escolherData,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'Data',
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.calendar_today_outlined)),
                      child: Text(formatarData(_data)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('origem-${_tipo.name}'),
                    isExpanded: true,
                    initialValue: _fontesOrigem.any((f) => f.chave == _origem) ? _origem : null,
                    decoration: InputDecoration(
                      labelText: switch (_tipo) {
                        TipoLancamento.despesa => 'Pago com',
                        TipoLancamento.receita => 'Conta',
                      },
                      border: const OutlineInputBorder(),
                      helperText: _textoMesCartao(),
                      helperMaxLines: 2,
                    ),
                    items: [
                      for (final f in _fontesOrigem)
                        DropdownMenuItem(
                          value: f.chave,
                          child: Row(children: [
                            Icon(f.ehCartao ? Icons.credit_card : Icons.account_balance_wallet_outlined,
                                size: 18),
                            const SizedBox(width: 8),
                            Flexible(child: Text(f.nome, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                    ],
                    onChanged: (v) => setState(() => _origem = v),
                    validator: (v) => v == null ? 'Selecione uma opção' : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int?>(
                    key: ValueKey('categoria-${_tipo.name}'),
                    isExpanded: true,
                    initialValue: _categoriasDoTipo.any((c) => c.id == _categoriaId)
                        ? _categoriaId
                        : null,
                    decoration: const InputDecoration(
                        labelText: 'Categoria', border: OutlineInputBorder()),
                    selectedItemBuilder: (_) => [
                      const Text('Sem categoria'),
                      for (final c in _categoriasDoTipo) _itemCategoria(c, recuarSub: false),
                    ],
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Sem categoria')),
                      for (final c in _categoriasDoTipo)
                        DropdownMenuItem<int?>(
                          value: c.id,
                          child: _itemCategoria(c, recuarSub: true),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoriaId = v),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _observacao,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Observação', border: OutlineInputBorder()),
                  ),
                  ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_tipo == TipoLancamento.receita ? 'Recebido' : 'Pago'),
                      value: _confirmado,
                      onChanged: (v) => setState(() => _confirmado = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Despesa/receita fixa'),
                      subtitle: const Text('Repete todo mês'),
                      value: _fixa,
                      onChanged: (v) => setState(() {
                        _fixa = v;
                        if (v) _parcelado = false;
                      }),
                    ),
                    if (!_edicao && !_fixa) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Parcelado'),
                        value: _parcelado,
                        onChanged: (v) => setState(() => _parcelado = v),
                      ),
                      if (_parcelado)
                        TextFormField(
                          controller: _parcelas,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                              labelText: 'Número de parcelas (2 a 120)',
                              border: OutlineInputBorder()),
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            return (n == null || n < 2 || n > 120)
                                ? 'Informe entre 2 e 120 parcelas'
                                : null;
                          },
                        ),
                    ],
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _salvando ? null : () => _salvar(),
                    child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12), child: Text('Salvar')),
                  ),
                  if (!_edicao) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _salvando ? null : () => _salvar(criarOutra: true),
                      child: const Text('Salvar e criar outra'),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
