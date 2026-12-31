import 'dart:io';

import 'package:path/path.dart' as p;

const prefixoBackupTemporario = 'backup-contas-';

/// Remove cópias temporárias de backups exportados para compartilhamento.
Future<void> limparBackupsTemporarios(Directory diretorio) async {
  try {
    if (!await diretorio.exists()) return;
    await for (final entidade in diretorio.list(followLinks: false)) {
      if (entidade is! File) continue;
      final nome = p.basename(entidade.path);
      if (nome.startsWith(prefixoBackupTemporario) && nome.endsWith('.json')) {
        try {
          await entidade.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}

Future<void> removerArquivoSeExistir(String caminho) async {
  try {
    final arquivo = File(caminho);
    if (await arquivo.exists()) await arquivo.delete();
  } catch (_) {}
}
