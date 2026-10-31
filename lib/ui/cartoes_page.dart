import 'package:flutter/material.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'componentes.dart';
import 'util.dart';

class CartoesPage extends StatefulWidget {
  const CartoesPage({super.key});

  @override
  State<CartoesPage> createState() => _CartoesPageState();
}

class _CartoesPageState extends State<CartoesPage>
    with RecarregaAoMudar<CartoesPage> {
  List<Cartao> _cartoes = [];
  Set<int> _excluiveis = {};

  @override
  Future<void> carregar() async {
    final cartoes = await app.repo.listarCartoes();
    final excluiveis = await app.repo.cartoesExcluiveis();
    if (mounted) {
      setState(() {
        _cartoes = cartoes;
        _excluiveis = excluiveis;
      });
    }
  }

  Future<void> _editar([Cartao? cartao]) async {
    final nome = TextEditingController(text: cartao?.nome ?? '');
    var cor = cartao?.cor ?? '#f97316';
    final chave = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: Text(cartao == null ? 'Novo cartão' : 'Editar cartão'),
          content: Form(
            key: chave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nome,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe o nome' : null,
                ),
                const SizedBox(height: 16),
                SeletorCor(
                  selecionada: cor,
                  aoEscolher: (v) => setLocal(() => cor = v),
                ),
              ],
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

    await app.repo.salvarCartao(
      Cartao(id: cartao?.id, nome: nome.text.trim(), cor: cor),
    );
    app.notificar();
  }

  Future<void> _excluir(Cartao c) async {
    if (!await confirmar(
      context,
      'Excluir cartão',
      'Excluir "${c.nome}"?',
      acao: 'Excluir',
    )) {
      return;
    }
    try {
      await app.repo.excluirCartao(c.id!);
      app.notificar();
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cartões de crédito')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _editar(),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        children: [
          for (final c in _cartoes)
            ListTile(
              leading: IconeCategoria(icone: 'bi-credit-card', cor: c.cor),
              title: Text(
                c.nome,
                style: c.arquivado ? const TextStyle(color: Colors.grey) : null,
              ),
              subtitle: c.arquivado ? const Text('Arquivado') : null,
              onTap: () => _editar(c),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'arquivar') {
                    await app.repo.definirCartaoArquivado(c.id!, !c.arquivado);
                    app.notificar();
                  } else if (v == 'excluir') {
                    await _excluir(c);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'arquivar',
                    child: Text(c.arquivado ? 'Reativar' : 'Arquivar'),
                  ),
                  if (_excluiveis.contains(c.id))
                    const PopupMenuItem(
                      value: 'excluir',
                      child: Text('Excluir'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
