import 'package:flutter/material.dart';

import '../viewmodel/perfil_viewmodel.dart';
import 'util.dart';

class PerfilPage extends StatefulWidget {
  const PerfilPage({super.key, this.viewModel});
  final PerfilViewModel? viewModel;

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  final _chave = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();

  late final PerfilViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? PerfilViewModel();
    _vm.carregar().then((_) {
      final u = _vm.usuario;
      if (!mounted || u == null) return;
      _nome.text = u.nomeExibicao;
      _email.text = u.email;
    });
  }

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (!_chave.currentState!.validate()) return;
    await _vm.salvar(nomeExibicao: _nome.text, email: _email.text);
    if (mounted) mostrarMensagem(context, 'Dados atualizados com sucesso.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Meu perfil')),
          body: !_vm.pronto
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
                          return RegExp(
                                r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                              ).hasMatch(t)
                              ? null
                              : 'E-mail inválido';
                        },
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _salvar,
                        child: const Text('Salvar'),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
