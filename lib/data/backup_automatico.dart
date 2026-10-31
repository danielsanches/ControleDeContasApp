import 'dart:convert';
import 'dart:typed_data';

import 'backup.dart';
import 'repositorio.dart';

/// Arquivo existente na pasta de backups.
class ArquivoBackup {
  ArquivoBackup(this.nome, this.uri);
  final String nome;
  final String uri;
}

/// Onde os backups são gravados. Separado para poder ser trocado nos testes.
abstract class DestinoBackup {
  Future<void> gravar(String pasta, String nome, Uint8List bytes);
  Future<List<ArquivoBackup>> listar(String pasta);
  Future<void> apagar(String uri);
}

class EstadoBackupAuto {
  const EstadoBackupAuto({
    required this.ativo,
    this.pasta,
    this.nomePasta,
    this.ultimo,
    this.erro,
  });
  final bool ativo;
  final String? pasta;
  final String? nomePasta;
  final DateTime? ultimo;
  final String? erro;

  /// Sem backup há mais de uma semana e meia (a tarefa do sistema pode atrasar).
  bool get atrasado =>
      ativo &&
      (ultimo == null ||
          DateTime.now().difference(ultimo!) > BackupAutomatico.limiteAtraso);
}

/// Backup semanal em uma pasta escolhida pelo usuário.
class BackupAutomatico {
  BackupAutomatico(this.repo, this.backup, this.destino);

  final Repositorio repo;
  final BackupServico backup;
  final DestinoBackup destino;

  static const tarefa = 'backup-semanal';

  /// A tarefa periódica do sistema não tem hora exata; 6 dias evita pular uma
  /// semana quando ela dispara um pouco antes dos 7 dias.
  static const vence = Duration(days: 6);
  static const limiteAtraso = Duration(days: 9);
  static const manter = 8;
  static const _prefixo = 'contas-simples-';

  static const _kPasta = 'backup_auto_pasta';
  static const _kNome = 'backup_auto_nome';
  static const _kUltimo = 'backup_auto_ultimo';
  static const _kErro = 'backup_auto_erro';

  Future<EstadoBackupAuto> estado() async {
    final pasta = await repo.obterPreferencia(_kPasta);
    final ultimo = await repo.obterPreferencia(_kUltimo);
    final erro = await repo.obterPreferencia(_kErro);
    return EstadoBackupAuto(
      ativo: pasta != null && pasta.isNotEmpty,
      pasta: pasta,
      nomePasta: await repo.obterPreferencia(_kNome),
      ultimo: ultimo == null || ultimo.isEmpty ? null : DateTime.parse(ultimo),
      erro: erro == null || erro.isEmpty ? null : erro,
    );
  }

  Future<void> definirPasta(String uri, String nome) async {
    await repo.salvarPreferencia(_kPasta, uri);
    await repo.salvarPreferencia(_kNome, nome);
    await repo.salvarPreferencia(_kErro, '');
  }

  Future<void> desativar() async {
    await repo.salvarPreferencia(_kPasta, '');
    await repo.salvarPreferencia(_kNome, '');
    await repo.salvarPreferencia(_kErro, '');
  }

  static String nomeDoArquivo(DateTime d) {
    String dois(int v) => v.toString().padLeft(2, '0');
    return '$_prefixo${d.year}-${dois(d.month)}-${dois(d.day)}.json';
  }

  /// Grava o backup agora e apaga os mais antigos. Falhas ficam registradas
  /// para a tela mostrar e voltam como exceção.
  Future<void> executar({DateTime? agora}) async {
    final estadoAtual = await estado();
    if (!estadoAtual.ativo) return;
    final momento = agora ?? DateTime.now();
    try {
      final json = await backup.exportar();
      await destino.gravar(
        estadoAtual.pasta!,
        nomeDoArquivo(momento),
        Uint8List.fromList(utf8.encode(json)),
      );
      await repo.salvarPreferencia(_kUltimo, momento.toIso8601String());
      await repo.salvarPreferencia(_kErro, '');
    } catch (e) {
      await repo.salvarPreferencia(_kErro, '$e');
      rethrow;
    }
    // Limpar é um extra: se falhar, o backup já foi gravado.
    try {
      await _limparAntigos(estadoAtual.pasta!);
    } catch (_) {}
  }

  /// Faz o backup só se estiver ativo e vencido. Devolve se gravou.
  Future<bool> executarSeVencido({DateTime? agora}) async {
    final e = await estado();
    if (!e.ativo) return false;
    final momento = agora ?? DateTime.now();
    if (e.ultimo != null && momento.difference(e.ultimo!) < vence) return false;
    await executar(agora: momento);
    return true;
  }

  Future<void> _limparAntigos(String pasta) async {
    final nossos =
        (await destino.listar(pasta))
            .where((a) => a.nome.startsWith(_prefixo) && a.nome.endsWith('.json'))
            .toList()
          ..sort((a, b) => b.nome.compareTo(a.nome));
    for (final velho in nossos.skip(manter)) {
      await destino.apagar(velho.uri);
    }
  }
}
