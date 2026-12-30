import 'package:flutter/material.dart';

import '../data/repositorio.dart';
import '../models.dart';
import '../viewmodel/categorias_viewmodel.dart';
import 'componentes.dart';
import 'tema.dart';
import 'util.dart';

class CategoriasPage extends StatefulWidget {
  const CategoriasPage({super.key, this.viewModel});
  final CategoriasViewModel? viewModel;

  @override
  State<CategoriasPage> createState() => _CategoriasPageState();
}

class _CategoriasPageState extends State<CategoriasPage> {
  late final CategoriasViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? CategoriasViewModel();
    _vm.carregar();
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _editar({Categoria? categoria, Categoria? pai}) async {
    final nome = TextEditingController(text: categoria?.nome ?? '');
    var icone = categoria?.icone ?? pai?.icone ?? 'bi-tag';
    var cor = categoria?.cor ?? pai?.cor ?? '#148a80';
    final chave = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: Text(
            categoria == null
                ? (pai == null
                      ? 'Nova categoria'
                      : 'Nova subcategoria de ${pai.nome}')
                : 'Editar categoria',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: chave,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nome,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Nome'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Informe o nome'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  SeletorCor(
                    selecionada: cor,
                    aoEscolher: (v) => setLocal(() => cor = v),
                  ),
                  const SizedBox(height: 16),
                  SeletorIcone(
                    selecionado: icone,
                    cor: cor,
                    aoEscolher: (v) => setLocal(() => icone = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (chave.currentState!.validate()) Navigator.pop(c, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    await _vm.salvar(
      Categoria(
        id: categoria?.id,
        nome: nome.text.trim(),
        tipo: _vm.tipo,
        icone: icone,
        cor: cor,
        paiId: categoria?.paiId ?? pai?.id,
      ),
    );
  }

  Future<void> _executar(Future<void> Function() acao) async {
    try {
      await acao();
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  Widget _menu(Categoria c, {bool podeSubcategoria = false}) =>
      PopupMenuButton<String>(
        onSelected: (v) async {
          switch (v) {
            case 'sub':
              await _editar(pai: c);
            case 'arquivar':
              await _executar(() => _vm.arquivar(c.id!));
            case 'reativar':
              await _executar(() => _vm.reativar(c.id!));
            case 'excluir':
              if (await confirmar(
                context,
                'Excluir categoria',
                'Excluir "${c.nome}"?',
                acao: 'Excluir',
              )) {
                await _executar(() => _vm.excluir(c.id!));
              }
          }
        },
        itemBuilder: (_) => [
          if (podeSubcategoria)
            const PopupMenuItem(value: 'sub', child: Text('Nova subcategoria')),
          if (!c.arquivada)
            const PopupMenuItem(value: 'arquivar', child: Text('Arquivar'))
          else
            const PopupMenuItem(value: 'reativar', child: Text('Reativar')),
          if (_vm.excluiveis.contains(c.id))
            const PopupMenuItem(value: 'excluir', child: Text('Excluir')),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Categorias')),
          floatingActionButton: FloatingActionButton(
            onPressed: () => _editar(),
            child: const Icon(Icons.add),
          ),
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedButton<TipoCategoria>(
                  segments: const [
                    ButtonSegment(
                      value: TipoCategoria.despesa,
                      label: Text('Despesas'),
                    ),
                    ButtonSegment(
                      value: TipoCategoria.receita,
                      label: Text('Receitas'),
                    ),
                  ],
                  selected: {_vm.tipo},
                  onSelectionChanged: (s) => _vm.definirTipo(s.first),
                ),
              ),
              for (final pai in _vm.pais) ...[
                ListTile(
                  leading: IconeCategoria(icone: pai.icone, cor: pai.cor),
                  title: Text(pai.nome),
                  onTap: () => _editar(categoria: pai),
                  trailing: _menu(pai, podeSubcategoria: true),
                ),
                for (final sub in pai.subcategorias)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 40, right: 16),
                    leading: IconeCategoria(
                      icone: sub.icone,
                      cor: sub.cor,
                      tamanho: 32,
                    ),
                    title: Text(sub.nome),
                    onTap: () => _editar(categoria: sub),
                    trailing: _menu(sub),
                  ),
              ],
              if (_vm.arquivadas.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 20, 16, 4),
                  child: Text(
                    'Arquivadas',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                for (final c in _vm.arquivadas)
                  ListTile(
                    leading: IconeCategoria(icone: c.icone, cor: c.cor),
                    title: Text(
                      c.nome,
                      style: TextStyle(color: context.corSuave),
                    ),
                    trailing: _menu(c),
                  ),
              ],
              const SizedBox(height: 80),
            ],
          ),
        );
      },
    );
  }
}
