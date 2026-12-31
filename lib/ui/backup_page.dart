import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/backup_automatico.dart';
import '../data/destino_plataforma.dart';
import '../data/repositorio.dart';
import '../data/temporarios.dart';
import '../viewmodel/backup_viewmodel.dart';
import 'tema.dart';
import 'util.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.viewModel, this.lerBackup});
  final BackupViewModel? viewModel;

  /// Permite substituir o seletor de arquivo em testes.
  final Future<List<int>?> Function()? lerBackup;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  late final BackupViewModel _vm;
  late final bool _ownsVm;

  @override
  void initState() {
    super.initState();
    _ownsVm = widget.viewModel == null;
    _vm = widget.viewModel ?? BackupViewModel();
    _vm.carregar();
  }

  @override
  void dispose() {
    if (_ownsVm) _vm.dispose();
    super.dispose();
  }

  Future<void> _executar(Future<void> Function() acao) async {
    try {
      await _vm.executar(acao);
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Falha: $e', erro: true);
    }
  }

  /// Escolhe (ou troca) a pasta e liga o backup semanal. A pasta pode estar
  /// sincronizada pelo Google Drive ou OneDrive.
  Future<void> _escolherPasta() => _executar(() async {
    final pasta = await escolherPastaSaf();
    if (pasta == null) return;
    await _vm.ativarAutomatico(pasta.uri, pasta.nome);
    if (mounted) mostrarMensagem(context, 'Backup automático ligado.');
  });

  Future<void> _backupAgora() => _executar(() async {
    await _vm.executarAutomaticoAgora();
    if (mounted) mostrarMensagem(context, 'Backup salvo na pasta.');
  });

  Future<void> _desligarAuto() => _executar(_vm.desativarAutomatico);

  /// Abre o seletor do sistema para o usuário escolher onde guardar o arquivo
  /// (armazenamento interno, cartão SD, Google Drive etc.).
  Future<void> _salvar() => _executar(() async {
    final json = await _vm.exportarJson();
    final destino = await FilePicker.saveFile(
      dialogTitle: 'Salvar backup',
      fileName: _vm.gerarNomeArquivo(),
      bytes: Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
    );
    if (destino != null && mounted) mostrarMensagem(context, 'Backup salvo.');
  });

  Future<void> _compartilhar() => _executar(() async {
    final json = await _vm.exportarJson();
    final dir = await getTemporaryDirectory();
    await limparBackupsTemporarios(dir);
    final arquivo = File('${dir.path}/${_vm.gerarNomeArquivo()}');
    try {
      await arquivo.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(arquivo.path, mimeType: 'application/json')],
          subject: 'Backup Contas Simples',
        ),
      );
    } finally {
      await limparBackupsTemporarios(dir);
    }
  });

  Future<void> _restaurar() async {
    final List<int>? bytes;
    try {
      if (widget.lerBackup != null) {
        bytes = await widget.lerBackup!();
      } else {
        final escolhido = await FilePicker.pickFile();
        if (escolhido == null) return;
        bytes = await escolhido.readAsBytes();
      }
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Falha: $e', erro: true);
      return;
    }
    if (bytes == null || !mounted) return;
    final dados = bytes;
    final ok = await confirmar(
      context,
      'Restaurar backup',
      'Isso substituirá todos os dados atuais pelos do arquivo. Continuar?',
      acao: 'Restaurar',
    );
    if (!ok || !mounted) return;
    await _executar(() async {
      await _vm.restaurarJson(utf8.decode(dados));
      if (mounted) mostrarMensagem(context, 'Backup restaurado com sucesso.');
    });
  }

  Widget _cartaoAutomatico(EstadoBackupAuto e) {
    final ultimo = e.ultimo == null
        ? 'Ainda não houve backup.'
        : 'Último backup: ${formatarData(e.ultimo!)} às '
              '${e.ultimo!.hour.toString().padLeft(2, '0')}:'
              '${e.ultimo!.minute.toString().padLeft(2, '0')}.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backup automático semanal',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              e.ativo
                  ? 'Pasta: ${e.nomePasta ?? ''}\n$ultimo\n'
                        'Guarda os ${BackupAutomatico.manter} backups mais recentes.'
                  : 'Escolha uma pasta (por exemplo, uma pasta sincronizada pelo '
                        'Google Drive ou OneDrive) e o app grava um backup por semana nela.',
            ),
            if (e.atrasado)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Backup atrasado. Alguns aparelhos adiam tarefas em segundo '
                  'plano; abra o app ou use "Fazer backup agora".',
                  style: TextStyle(color: context.corDespesa),
                ),
              ),
            if (e.erro != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Último erro: ${e.erro}',
                  style: TextStyle(color: context.corDespesa),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _vm.ocupado ? null : _escolherPasta,
                  icon: const Icon(Icons.folder_open),
                  label: Text(e.ativo ? 'Trocar pasta' : 'Escolher pasta'),
                ),
                if (e.ativo) ...[
                  OutlinedButton.icon(
                    onPressed: _vm.ocupado ? null : _backupAgora,
                    icon: const Icon(Icons.backup),
                    label: const Text('Fazer backup agora'),
                  ),
                  TextButton(
                    onPressed: _vm.ocupado ? null : _desligarAuto,
                    child: const Text('Desligar'),
                  ),
                ],
              ],
            ),
          ],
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
          appBar: AppBar(title: const Text('Backup e restauração')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_vm.ocupado) const LinearProgressIndicator(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gerar backup',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Exporta lançamentos, contas, cartões e categorias em um arquivo JSON. '
                        '${kIsWeb ? 'O arquivo será baixado pelo navegador.' : 'Você escolhe onde guardar (memória do aparelho, cartão SD, Google Drive...).'}',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _vm.ocupado ? null : _salvar,
                        icon: const Icon(Icons.save_alt),
                        label: const Text('Salvar em...'),
                      ),
                      if (!kIsWeb) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _vm.ocupado ? null : _compartilhar,
                          icon: const Icon(Icons.share),
                          label: const Text('Compartilhar'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_vm.disponivel && _vm.auto != null) ...[
                const SizedBox(height: 12),
                _cartaoAutomatico(_vm.auto!),
              ],
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Restaurar backup',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Substitui todos os dados atuais pelos do arquivo escolhido. '
                        'Aceita também backups gerados pelo sistema web.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: _vm.ocupado ? null : _restaurar,
                        icon: const Icon(Icons.restore),
                        label: const Text('Escolher arquivo'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
