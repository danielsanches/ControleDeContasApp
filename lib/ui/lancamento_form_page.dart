import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/assistente_local.dart';
import '../data/leitor_comprovante.dart';
import '../data/repositorio.dart';
import '../models.dart';
import '../viewmodel/lancamento_form_viewmodel.dart';
import 'componentes.dart';
import 'util.dart';

class LancamentoFormPage extends StatefulWidget {
  const LancamentoFormPage({
    super.key,
    this.existente,
    this.tipo,
    this.viewModel,
  });
  final Lancamento? existente;
  final TipoLancamento? tipo;
  final LancamentoFormViewModel? viewModel;

  @override
  State<LancamentoFormPage> createState() => _LancamentoFormPageState();
}

class _LancamentoFormPageState extends State<LancamentoFormPage> {
  final _chave = GlobalKey<FormState>();
  final _textoRapido = TextEditingController();
  final _descricao = TextEditingController();
  final _valor = TextEditingController(text: textoMoedaDe(0));
  final _observacao = TextEditingController();
  final _parcelas = TextEditingController();
  var _mostrarTextoRapido = false;
  var _lendoCupom = false;

  late final LancamentoFormViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm =
        widget.viewModel ??
        LancamentoFormViewModel(existente: widget.existente, tipo: widget.tipo);
    final e = _vm.existente;
    if (e != null) {
      _descricao.text = e.descricao;
      _valor.text = textoMoedaDe(e.valor);
      _observacao.text = e.observacao ?? '';
    }
    _vm.carregar().then((_) {
      if (mounted && !_vm.edicao && _vm.leituraCupomDisponivel) {
        _recuperarCupomPendente();
      }
    });
  }

  Future<void> _recuperarCupomPendente() async {
    final res = await _vm.recuperarComprovantePendente();
    if (!mounted || res == null || !res.rascunho.temAlgoUtil) return;
    _preencherDoComprovante(res);
  }

  void _preencherDoComprovante(ResultadoComprovante res) {
    final r = res.rascunho;
    if (r.descricao != null) _descricao.text = r.descricao!;
    if (r.valorCentavos != null && r.valorCentavos! > 0) {
      _valor.text = textoMoedaDe(r.valorCentavos!);
    }
    _parcelas.text = r.parcelas != null ? '${r.parcelas}' : '';
    if (_descricao.text.trim().length >= 3) {
      _vm.atualizarSugestao(_descricao.text);
    }
    mostrarMensagem(
      context,
      'Cupom lido: ${res.resumoPagamento}. Confira antes de salvar.',
    );
  }

  @override
  void dispose() {
    _textoRapido.dispose();
    _descricao.dispose();
    _valor.dispose();
    _observacao.dispose();
    _parcelas.dispose();
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _lerCupom() async {
    if (_lendoCupom) return;
    final origem = await showModalBottomSheet<OrigemImagemComprovante>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar foto do cupom'),
              subtitle: const Text(
                'Lê valor, data e se foi à vista ou parcelado',
              ),
              onTap: () => Navigator.pop(c, OrigemImagemComprovante.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Escolher da galeria'),
              subtitle: const Text('Ideal para print de Pix ou comprovante'),
              onTap: () => Navigator.pop(c, OrigemImagemComprovante.galeria),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (origem == null || !mounted) return;

    setState(() => _lendoCupom = true);
    try {
      final res = await _vm.lerComprovante(origem);
      if (!mounted) return;
      if (res == null || !res.rascunho.temAlgoUtil) {
        mostrarMensagem(
          context,
          'Não consegui ler os dados desse cupom. Tente uma foto mais nítida.',
        );
        return;
      }
      _preencherDoComprovante(res);
    } catch (e) {
      if (mounted) {
        mostrarMensagem(context, 'Erro ao ler o cupom: $e', erro: true);
      }
    } finally {
      if (mounted) setState(() => _lendoCupom = false);
    }
  }

  Future<void> _aplicarTextoRapido() async {
    final texto = _textoRapido.text.trim();
    if (texto.isEmpty) return;
    final rascunho = await _vm.aplicarTextoRapido(texto);
    if (!mounted) return;
    if (!rascunho.temAlgoUtil) {
      mostrarMensagem(
        context,
        'Não consegui identificar campos. Tente ex.: "mercado 85,50 ontem".',
      );
      return;
    }
    if (rascunho.descricao != null) _descricao.text = rascunho.descricao!;
    if (rascunho.valorCentavos != null && rascunho.valorCentavos! > 0) {
      _valor.text = textoMoedaDe(rascunho.valorCentavos!);
    }
    if (rascunho.parcelas != null) {
      _parcelas.text = '${rascunho.parcelas}';
    }
    _textoRapido.clear();
    setState(() => _mostrarTextoRapido = false);
    if (_descricao.text.trim().length >= 3) {
      _vm.atualizarSugestao(_descricao.text);
    }
  }

  Widget _itemCategoria(Categoria c, {required bool recuarSub}) => Row(
    children: [
      if (recuarSub && c.paiId != null) const SizedBox(width: 16),
      IconeCategoria(icone: c.icone, cor: c.cor, tamanho: 24),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          c.arquivada ? '${c.nome} (arquivado)' : c.nome,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _vm.data,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) _vm.definirData(d);
  }

  Future<void> _salvar({bool criarOutra = false}) async {
    if (!_chave.currentState!.validate()) return;

    final descricao = _descricao.text;
    final valorCentavos = centavosDe(_valor.text);
    final observacao = _observacao.text;
    final parcelas = int.tryParse(_parcelas.text);

    var proximos = false;
    if (_vm.edicao && await _vm.precisaPerguntarEscopo()) {
      if (!mounted) return;
      final escolha = await perguntarEscopo(context, acao: 'Atualizar');
      if (escolha == null) return;
      proximos = escolha;
    }

    try {
      if (!_vm.edicao) {
        final repetido = await _vm.salvarVerificandoDuplicidade(
          descricao: descricao,
          valorCentavos: valorCentavos,
          observacao: observacao,
          parcelas: parcelas,
          criarOutra: criarOutra,
        );
        if (repetido != null) {
          if (!mounted) return;
          final continuar = await confirmar(
            context,
            'Possível lançamento repetido',
            'Já existe "${repetido.descricao}" de ${formatarMoeda(repetido.valor)} '
                'em ${formatarData(repetido.data)}. Deseja salvar mesmo assim?',
            acao: 'Salvar mesmo assim',
          );
          if (!continuar) return;
          await _vm.salvar(
            descricao: descricao,
            valorCentavos: valorCentavos,
            observacao: observacao,
            parcelas: parcelas,
            criarOutra: criarOutra,
          );
        }
      } else {
        await _vm.salvar(
          descricao: descricao,
          valorCentavos: valorCentavos,
          observacao: observacao,
          parcelas: parcelas,
          proximos: proximos,
          criarOutra: criarOutra,
        );
      }
      if (!mounted) return;
      if (criarOutra) {
        _descricao.clear();
        _valor.text = textoMoedaDe(0);
        _observacao.clear();
        _parcelas.clear();
        _textoRapido.clear();
        mostrarMensagem(context, 'Lançamento salvo.');
      } else {
        Navigator.pop(context);
      }
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final fontesOrigem = _vm.fontesOrigem;
        final categoriasDoTipo = _vm.categoriasDoTipo;
        return Scaffold(
          appBar: AppBar(
            title: Text(_vm.titulo),
            actions: [
              if (!_vm.edicao && _vm.leituraCupomDisponivel)
                IconButton(
                  onPressed: _lendoCupom ? null : _lerCupom,
                  tooltip: 'Ler cupom ou comprovante',
                  icon: _lendoCupom
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.document_scanner_outlined),
                ),
              if (!_vm.edicao && _vm.assistenteAtivo)
                IconButton(
                  onPressed: () => setState(
                    () => _mostrarTextoRapido = !_mostrarTextoRapido,
                  ),
                  tooltip: 'Preenchimento rápido',
                  icon: Icon(
                    _mostrarTextoRapido
                        ? Icons.auto_awesome
                        : Icons.auto_awesome_outlined,
                  ),
                ),
            ],
          ),
          body: !_vm.pronto
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  top: false,
                  child: Form(
                    key: _chave,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      children: [
                        if (!_vm.edicao &&
                            _vm.assistenteAtivo &&
                            _mostrarTextoRapido) ...[
                          TextField(
                            controller: _textoRapido,
                            autofocus: true,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _aplicarTextoRapido(),
                            decoration: InputDecoration(
                              labelText: 'Preenchimento rápido',
                              hintText: 'Ex: mercado 85,50 no cartão ontem',
                              prefixIcon: const Icon(
                                Icons.auto_awesome_outlined,
                                size: 20,
                              ),
                              suffixIcon: IconButton(
                                onPressed: _aplicarTextoRapido,
                                tooltip: 'Preencher campos',
                                icon: const Icon(Icons.arrow_forward_rounded),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (!_vm.edicao)
                          SegmentedButton<TipoLancamento>(
                            segments: [
                              for (final t in TipoLancamento.values)
                                ButtonSegment(value: t, label: Text(t.nome)),
                            ],
                            selected: {_vm.tipo},
                            onSelectionChanged: (s) => _vm.definirTipo(s.first),
                          ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _descricao,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: _vm.atualizarSugestao,
                          decoration: InputDecoration(
                            labelText: 'Descrição',
                            helperText: _vm.existente?.parcela == null
                                ? null
                                : 'Parcela ${_vm.existente!.parcela} de ${_vm.existente!.parcelas}',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Informe a descrição'
                              : null,
                        ),
                        if (!_vm.edicao && _vm.sugestao != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(
                              avatar: const Icon(
                                Icons.lightbulb_outline_rounded,
                                size: 16,
                              ),
                              label: Text('Sugestão: ${_vm.sugestao!.rotulo}'),
                              onPressed: _vm.aplicarSugestao,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _valor,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            MoedaFormatter(),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Valor',
                            prefixText: r'R$ ',
                          ),
                          validator: (v) => centavosDe(v ?? '') <= 0
                              ? 'Informe um valor maior que zero'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _escolherData,
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Data',
                              suffixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                            child: Text(formatarData(_vm.data)),
                          ),
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          key: ValueKey('origem-${_vm.tipo.name}'),
                          isExpanded: true,
                          initialValue:
                              fontesOrigem.any((f) => f.chave == _vm.origem)
                              ? _vm.origem
                              : null,
                          decoration: InputDecoration(
                            labelText: switch (_vm.tipo) {
                              TipoLancamento.despesa => 'Pago com',
                              TipoLancamento.receita => 'Conta',
                            },
                            helperText: _vm.textoMesCartao,
                            helperMaxLines: 2,
                          ),
                          items: [
                            for (final f in fontesOrigem)
                              DropdownMenuItem(
                                value: f.chave,
                                child: Row(
                                  children: [
                                    Icon(
                                      f.ehCartao
                                          ? Icons.credit_card
                                          : Icons
                                                .account_balance_wallet_outlined,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        f.rotulo,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: _vm.definirOrigem,
                          validator: (v) =>
                              v == null ? 'Selecione uma opção' : null,
                        ),
                        if (_vm.podeMoverFatura) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _vm.moverFatura(-1),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Fatura anterior'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _vm.moverFatura(1),
                                  icon: const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Próxima fatura'),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        DropdownButtonFormField<int?>(
                          key: ValueKey('categoria-${_vm.tipo.name}'),
                          isExpanded: true,
                          initialValue:
                              categoriasDoTipo.any(
                                (c) => c.id == _vm.categoriaId,
                              )
                              ? _vm.categoriaId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Categoria',
                          ),
                          selectedItemBuilder: (_) => [
                            const Text('Sem categoria'),
                            for (final c in categoriasDoTipo)
                              _itemCategoria(c, recuarSub: false),
                          ],
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Sem categoria'),
                            ),
                            for (final c in categoriasDoTipo)
                              DropdownMenuItem<int?>(
                                value: c.id,
                                child: _itemCategoria(c, recuarSub: true),
                              ),
                          ],
                          onChanged: _vm.definirCategoria,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _observacao,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Observação',
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            _vm.tipo == TipoLancamento.receita
                                ? 'Recebido'
                                : 'Pago',
                          ),
                          value: _vm.confirmado,
                          onChanged: _vm.definirConfirmado,
                        ),
                        if (!_vm.ehParcela)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Despesa/receita fixa'),
                            subtitle: const Text('Repete todo mês'),
                            value: _vm.fixa,
                            onChanged: _vm.definirFixa,
                          ),
                        if (!_vm.edicao && !_vm.fixa) ...[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Parcelado'),
                            value: _vm.parcelado,
                            onChanged: _vm.definirParcelado,
                          ),
                          if (_vm.parcelado)
                            TextFormField(
                              controller: _parcelas,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Número de parcelas (2 a 120)',
                              ),
                              validator: (v) {
                                final n = int.tryParse(v ?? '');
                                return (n == null || n < 2 || n > 120)
                                    ? 'Informe entre 2 e 120 parcelas'
                                    : null;
                              },
                            ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _vm.salvando ? null : () => _salvar(),
                          child: const Text('Salvar'),
                        ),
                        if (!_vm.edicao) ...[
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _vm.salvando
                                ? null
                                : () => _salvar(criarOutra: true),
                            child: const Text('Salvar e criar outra'),
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
