import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../data/repositorio.dart';
import '../models.dart';
import 'componentes.dart';
import 'util.dart';

class ContasPage extends StatefulWidget {
  const ContasPage({super.key});

  @override
  State<ContasPage> createState() => _ContasPageState();
}

class _ContasPageState extends State<ContasPage>
    with RecarregaAoMudar<ContasPage> {
  List<Conta> _contas = [];
  Set<int> _excluiveis = {};

  @override
  Future<void> carregar() async {
    final contas = await app.repo.listarContas(incluirArquivadas: true);
    final excluiveis = await app.repo.contasExcluiveis();
    if (mounted) {
      setState(() {
        _contas = contas;
        _excluiveis = excluiveis;
      });
    }
  }

  Future<void> _editar([Conta? conta]) async {
    final nome = TextEditingController(text: conta?.nome ?? '');
    final saldo = TextEditingController(
      text: textoMoedaDe(conta?.saldoInicial ?? 0),
    );
    final chave = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(conta == null ? 'Nova conta' : 'Editar conta'),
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
              TextFormField(
                controller: saldo,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  MoedaFormatter(),
                ],
                decoration: const InputDecoration(
                  labelText: 'Saldo inicial',
                  prefixText: r'R$ ',
                ),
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
    );
    if (ok != true) return;

    await app.repo.salvarConta(
      Conta(
        id: conta?.id,
        nome: nome.text.trim(),
        saldoInicial: centavosDe(saldo.text),
      ),
    );
    app.notificar();
  }

  Future<void> _excluir(Conta c) async {
    if (!await confirmar(
      context,
      'Excluir conta',
      'Excluir "${c.nome}"?',
      acao: 'Excluir',
    )) {
      return;
    }
    try {
      await app.repo.excluirConta(c.id!);
      app.notificar();
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contas')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _editar(),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        children: [
          for (final c in _contas)
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: Text(
                c.nome,
                style: c.arquivada ? const TextStyle(color: Colors.grey) : null,
              ),
              subtitle: Text(
                'Saldo inicial ${formatarMoeda(c.saldoInicial)}${c.arquivada ? ' • Arquivada' : ''}',
              ),
              onTap: () => _editar(c),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'arquivar') {
                    await app.repo.definirContaArquivada(c.id!, !c.arquivada);
                    app.notificar();
                  } else if (v == 'excluir') {
                    await _excluir(c);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'arquivar',
                    child: Text(c.arquivada ? 'Reativar' : 'Arquivar'),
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
