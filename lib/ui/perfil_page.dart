import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import 'util.dart';

class PerfilPage extends StatefulWidget {
  const PerfilPage({super.key});

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  final _chave = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  bool _pronto = false;

  @override
  void initState() {
    super.initState();
    app.repo.obterUsuario().then((u) {
      if (!mounted) return;
      setState(() {
        _nome.text = u.nomeExibicao;
        _email.text = u.email;
        _pronto = true;
      });
    });
  }

  Future<void> _salvar() async {
    if (!_chave.currentState!.validate()) return;
    await app.repo.salvarUsuario(
      Usuario(nomeExibicao: _nome.text, email: _email.text),
    );
    app.notificar();
    if (mounted) mostrarMensagem(context, 'Dados atualizados com sucesso.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meu perfil')),
      body: !_pronto
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _chave,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _nome,
                    decoration: const InputDecoration(
                      labelText: 'Nome de exibição',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Informe seu nome'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.isEmpty) return null;
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                          ? null
                          : 'E-mail inválido';
                    },
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _salvar, child: const Text('Salvar')),
                ],
              ),
            ),
    );
  }
}
