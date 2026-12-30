import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  final _descricao = TextEditingController();
  final _valor = TextEditingController(text: textoMoedaDe(0));
  final _observacao = TextEditingController();
  final _parcelas = TextEditingController();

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
    _vm.carregar();
  }

  @override
  void dispose() {
    _descricao.dispose();
    _valor.dispose();
    _observacao.dispose();
    _parcelas.dispose();
    if (_ownsVm) _vm.dispose();
    super.dispose();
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
      initialDate: _vm.data,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) _vm.definirData(d);
  }

  Future<void> _salvar({bool criarOutra = false}) async {
    if (!_chave.currentState!.validate()) return;

    var proximos = false;
    if (await _vm.precisaPerguntarEscopo()) {
      if (!mounted) return;
      final escolha = await perguntarEscopo(context, acao: 'Atualizar');
      if (escolha == null) return;
      proximos = escolha;
    }

    try {
      await _vm.salvar(
        descricao: _descricao.text,
        valorCentavos: centavosDe(_valor.text),
        observacao: _observacao.text,
        parcelas: int.tryParse(_parcelas.text),
        proximos: proximos,
        criarOutra: criarOutra,
      );
      if (!mounted) return;
      if (criarOutra) {
        _descricao.clear();
        _valor.text = textoMoedaDe(0);
        _observacao.clear();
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
          appBar: AppBar(title: Text(_vm.titulo)),
          body: !_vm.pronto
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _chave,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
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
                        decoration: InputDecoration(
                          labelText: 'Descrição',
                          border: const OutlineInputBorder(),
                          helperText: _vm.existente?.parcela == null
                              ? null
                              : 'Parcela ${_vm.existente!.parcela} de ${_vm.existente!.parcelas}',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Informe a descrição'
                            : null,
                      ),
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
                          border: OutlineInputBorder(),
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
                            border: OutlineInputBorder(),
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
                          border: const OutlineInputBorder(),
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
                                        : Icons.account_balance_wallet_outlined,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      f.nome,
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
                          border: OutlineInputBorder(),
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
                          border: OutlineInputBorder(),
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
                              border: OutlineInputBorder(),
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
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Salvar'),
                        ),
                      ),
                      if (!_vm.edicao) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _vm.salvando
                              ? null
                              : () => _salvar(criarOutra: true),
                          child: const Text('Salvar e criar outra'),
                        ),
                      ],
                    ],
                  ),
                ),
        );
      },
    );
  }
}
