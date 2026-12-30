import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/repositorio.dart';
import '../models.dart';
import '../viewmodel/cartoes_viewmodel.dart';
import 'componentes.dart';
import 'tema.dart';
import 'util.dart';

class CartoesPage extends StatefulWidget {
  const CartoesPage({super.key, this.viewModel});
  final CartoesViewModel? viewModel;

  @override
  State<CartoesPage> createState() => _CartoesPageState();
}

class _CartoesPageState extends State<CartoesPage> {
  late final CartoesViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? CartoesViewModel();
    _vm.carregar();
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _editar([Cartao? cartao]) async {
    final nome = TextEditingController(text: cartao?.nome ?? '');
    var cor = cartao?.cor ?? '#148a80';
    final fecha = TextEditingController(
      text: cartao?.diaFechamento?.toString() ?? '',
    );
    final vence = TextEditingController(
      text: cartao?.diaVencimento?.toString() ?? '',
    );
    final chave = GlobalKey<FormState>();

    String? validarDia(String? v) {
      final t = (v ?? '').trim();
      if (t.isEmpty) return null;
      final n = int.tryParse(t);
      return (n == null || n < 1 || n > 31) ? 'Dia de 1 a 31' : null;
    }

    // Fechamento e vencimento andam juntos: ou os dois, ou nenhum.
    String? exigirPar(String? v, TextEditingController outro) {
      final erro = validarDia(v);
      if (erro != null) return erro;
      final preenchido = (v ?? '').trim().isNotEmpty;
      final outroPreenchido = outro.text.trim().isNotEmpty;
      return (preenchido != outroPreenchido) ? 'Informe os dois dias' : null;
    }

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
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: fecha,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Fecha dia',
                        ),
                        validator: (v) => exigirPar(v, vence),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: vence,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Vence dia',
                        ),
                        validator: (v) => exigirPar(v, fecha),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Opcional. Com os dois dias, o gasto conta no mês da fatura. '
                    'Vale para novas compras.',
                    style: TextStyle(fontSize: 12),
                  ),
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

    await _vm.salvar(
      Cartao(
        id: cartao?.id,
        nome: nome.text.trim(),
        cor: cor,
        diaFechamento: int.tryParse(fecha.text.trim()),
        diaVencimento: int.tryParse(vence.text.trim()),
      ),
    );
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
      await _vm.excluir(c);
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Cartões de crédito')),
          floatingActionButton: FloatingActionButton(
            onPressed: () => _editar(),
            child: const Icon(Icons.add),
          ),
          body: ListView(
            children: [
              for (final c in _vm.cartoes)
                ListTile(
                  leading: IconeCategoria(icone: 'bi-credit-card', cor: c.cor),
                  title: Text(
                    c.nome,
                    style: c.arquivado
                        ? TextStyle(color: context.corSuave)
                        : null,
                  ),
                  subtitle: Text(
                    [
                      if (c.temFatura)
                        'Fecha dia ${c.diaFechamento} • vence dia ${c.diaVencimento}',
                      if (c.arquivado) 'Arquivado',
                    ].join(' • '),
                  ),
                  onTap: () => _editar(c),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'arquivar') {
                        await _vm.alternarArquivado(c);
                      } else if (v == 'excluir') {
                        await _excluir(c);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'arquivar',
                        child: Text(c.arquivado ? 'Reativar' : 'Arquivar'),
                      ),
                      if (_vm.excluiveis.contains(c.id))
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
      },
    );
  }
}
