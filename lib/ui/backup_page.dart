import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'dart:io';

import '../app.dart';
import '../data/repositorio.dart';
import 'util.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _ocupado = false;

  String get _nomeArquivo {
    final n = DateTime.now();
    String d(int v) => v.toString().padLeft(2, '0');
    return 'backup-contas-${n.year}${d(n.month)}${d(n.day)}-${d(n.hour)}${d(n.minute)}${d(n.second)}.json';
  }

  Future<void> _executar(Future<void> Function() acao) async {
    setState(() => _ocupado = true);
    try {
      await acao();
    } on RegraNegocioException catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem, erro: true);
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Falha: $e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Abre o seletor do sistema para o usuário escolher onde guardar o arquivo
  /// (armazenamento interno, cartão SD, Google Drive etc.).
  Future<void> _salvar() => _executar(() async {
    final json = await app.backup.exportar();
    final destino = await FilePicker.saveFile(
      dialogTitle: 'Salvar backup',
      fileName: _nomeArquivo,
      bytes: Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
    );
    if (destino != null && mounted) mostrarMensagem(context, 'Backup salvo.');
  });

  Future<void> _compartilhar() => _executar(() async {
    final json = await app.backup.exportar();
    final dir = await getTemporaryDirectory();
    final arquivo = File('${dir.path}/$_nomeArquivo');
    await arquivo.writeAsString(json);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(arquivo.path, mimeType: 'application/json')],
        subject: 'Backup Contas Simples',
      ),
    );
  });

  Future<void> _restaurar() => _executar(() async {
    final escolhido = await FilePicker.pickFile();
    if (escolhido == null) return;
    final bytes = await escolhido.readAsBytes();
    if (!mounted) return;
    final ok = await confirmar(
      context,
      'Restaurar backup',
      'Isso substituirá todos os dados atuais pelos do arquivo. Continuar?',
      acao: 'Restaurar',
    );
    if (!ok) return;
    await app.backup.restaurar(utf8.decode(bytes));
    app.notificar();
    if (mounted) mostrarMensagem(context, 'Backup restaurado com sucesso.');
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup e restauração')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_ocupado) const LinearProgressIndicator(),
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
                    onPressed: _ocupado ? null : _salvar,
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Salvar em...'),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _ocupado ? null : _compartilhar,
                      icon: const Icon(Icons.share),
                      label: const Text('Compartilhar'),
                    ),
                  ],
                ],
              ),
            ),
          ),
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
                    onPressed: _ocupado ? null : _restaurar,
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
  }
}
