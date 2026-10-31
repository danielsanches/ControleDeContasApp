import 'package:flutter/material.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'componentes.dart';
import 'util.dart';

class CategoriasPage extends StatefulWidget {
  const CategoriasPage({super.key});

  @override
  State<CategoriasPage> createState() => _CategoriasPageState();
}

class _CategoriasPageState extends State<CategoriasPage>
    with RecarregaAoMudar<CategoriasPage> {
  TipoCategoria _tipo = TipoCategoria.despesa;
  List<Categoria> _pais = [];
  List<Categoria> _arquivadas = [];
  Set<int> _excluiveis = {};

  @override
  Future<void> carregar() async {
    final pais = await app.repo.listarCategorias(_tipo);
    final arquivadas = await app.repo.listarCategoriasArquivadas(_tipo);
    final excluiveis = await app.repo.categoriasExcluiveis();
    if (mounted) {
      setState(() {
        _pais = pais;
        _arquivadas = arquivadas;
        _excluiveis = excluiveis;
      });
    }
  }

  Future<void> _editar({Categoria? categoria, Categoria? pai}) async {
    final nome = TextEditingController(text: categoria?.nome ?? '');
    var icone = categoria?.icone ?? pai?.icone ?? 'bi-tag';
    var cor = categoria?.cor ?? pai?.cor ?? '#6366f1';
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

    await app.repo.salvarCategoria(
      Categoria(
        id: categoria?.id,
        nome: nome.text.trim(),
        tipo: _tipo,
        icone: icone,
        cor: cor,
        paiId: categoria?.paiId ?? pai?.id,
      ),
    );
    app.notificar();
  }

  Future<void> _executar(Future<void> Function() acao) async {
    try {
      await acao();
      app.notificar();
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
              await _executar(() => app.repo.arquivarCategoria(c.id!));
            case 'reativar':
              await _executar(() => app.repo.reativarCategoria(c.id!));
            case 'excluir':
              if (await confirmar(
                context,
                'Excluir categoria',
                'Excluir "${c.nome}"?',
                acao: 'Excluir',
              )) {
                await _executar(() => app.repo.excluirCategoria(c.id!));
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
          if (_excluiveis.contains(c.id))
            const PopupMenuItem(value: 'excluir', child: Text('Excluir')),
        ],
      );

  @override
  Widget build(BuildContext context) {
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
              selected: {_tipo},
              onSelectionChanged: (s) {
                _tipo = s.first;
                carregar();
              },
            ),
          ),
          for (final pai in _pais) ...[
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
          if (_arquivadas.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Text(
                'Arquivadas',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final c in _arquivadas)
              ListTile(
                leading: IconeCategoria(icone: c.icone, cor: c.cor),
                title: Text(c.nome, style: const TextStyle(color: Colors.grey)),
                trailing: _menu(c),
              ),
          ],
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
