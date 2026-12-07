import 'package:flutter/material.dart';

import '../app.dart';
import '../data/assistente_local.dart';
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
    var cor = categoria?.cor ?? pai?.cor ?? '#6baed6';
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

  Future<void> _abrirAjudaCategorias() async {
    final todas = <Categoria>[
      for (final p in _vm.pais) ...[p, ...p.subcategorias],
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AjudaCategoriasSheet(
        tipo: _vm.tipo,
        futuro: app.assistente.analisarCategorias(todas, tipo: _vm.tipo),
        aoAdicionar: (s) => _vm.salvar(
          Categoria(
            nome: s.nome,
            tipo: s.tipo,
            icone: s.icone,
            cor: s.cor,
            paiId: s.paiId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Categorias'),
            actions: [
              if (app.assistente.ativo.value)
                IconButton(
                  onPressed: _abrirAjudaCategorias,
                  tooltip: 'Dicas e sugestões de categorias',
                  icon: const Icon(Icons.auto_awesome_outlined),
                ),
            ],
          ),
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
                      style: const TextStyle(color: Colors.grey),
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


class _AjudaCategoriasSheet extends StatefulWidget {
  const _AjudaCategoriasSheet({
    required this.tipo,
    required this.futuro,
    required this.aoAdicionar,
  });

  final TipoCategoria tipo;
  final Future<AnaliseCategorias> futuro;
  final Future<void> Function(SugestaoCategoria) aoAdicionar;

  @override
  State<_AjudaCategoriasSheet> createState() => _AjudaCategoriasSheetState();
}

class _AjudaCategoriasSheetState extends State<_AjudaCategoriasSheet> {
  final Set<String> _adicionadas = {};

  Future<void> _criar(SugestaoCategoria s) async {
    await widget.aoAdicionar(s);
    if (!mounted) return;
    final chave = '${s.paiId ?? 0}:${s.nome}';
    setState(() => _adicionadas.add(chave));
    final texto = s.paiNome != null
        ? 'Subcategoria "${s.nome}" adicionada em ${s.paiNome}.'
        : 'Categoria "${s.nome}" adicionada.';
    mostrarMensagem(context, texto);
  }

  Widget _cardSugestao(BuildContext context, SugestaoCategoria s) {
    final chave = '${s.paiId ?? 0}:${s.nome}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: IconeCategoria(icone: s.icone, cor: s.cor, tamanho: 36),
          title: Text(
            s.nome,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(s.motivo, style: const TextStyle(fontSize: 12)),
          trailing: _adicionadas.contains(chave)
              ? Icon(Icons.check_circle_rounded, color: context.corReceita)
              : FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _criar(s),
                  child: const Text('Adicionar'),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: FutureBuilder<AnaliseCategorias>(
          future: widget.futuro,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Analisando suas categorias...'),
                  ],
                ),
              );
            }
            final res = snap.data;
            if (res == null) {
              return const Text('Não foi possível analisar as categorias.');
            }
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Categorias de ${widget.tipo.nome.toLowerCase()}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    res.usouIaLocal
                        ? 'Gerado 100% offline pela IA local'
                        : 'Dica rápida local (100% offline)',
                    style: TextStyle(fontSize: 12, color: context.corSuave),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    res.explicacao,
                    style: const TextStyle(fontSize: 14, height: 1.45),
                  ),
                  if (res.sugestoesSubcategorias.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'SUBCATEGORIAS SUGERIDAS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: context.corSuave,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final s in res.sugestoesSubcategorias)
                      _cardSugestao(context, s),
                  ],
                  if (res.sugestoes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'CATEGORIAS SUGERIDAS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: context.corSuave,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final s in res.sugestoes) _cardSugestao(context, s),
                  ],
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Fechar'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
