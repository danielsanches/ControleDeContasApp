import 'package:flutter/foundation.dart';

import '../app.dart';
import '../data/backup.dart';
import '../data/backup_automatico.dart';
import '../data/backup_tarefa.dart';
import 'base_viewmodel.dart';

class BackupViewModel extends BaseViewModel {
  BackupViewModel({
    BackupServico? backup,
    BackupAutomatico? automatico,
    VoidCallback? aoAlterarDados,
    bool? disponivel,
    Future<void> Function(bool ativo)? agendar,
    DateTime Function()? agora,
  }) : _backup = backup ?? app.backup,
       _automatico = automatico ?? app.automatico,
       _aoAlterarDados = aoAlterarDados ?? app.notificar,
       disponivel = disponivel ?? backupAutomaticoDisponivel,
       _agendar = agendar ?? agendarBackupSemanal,
       _agora = agora ?? DateTime.now;

  final BackupServico _backup;
  final BackupAutomatico _automatico;
  final VoidCallback _aoAlterarDados;
  final bool disponivel;
  final Future<void> Function(bool ativo) _agendar;
  final DateTime Function() _agora;

  bool _ocupado = false;
  EstadoBackupAuto? _auto;

  bool get ocupado => _ocupado;
  EstadoBackupAuto? get auto => _auto;

  String gerarNomeArquivo() {
    final n = _agora();
    String d(int v) => v.toString().padLeft(2, '0');
    return 'backup-contas-${n.year}${d(n.month)}${d(n.day)}-${d(n.hour)}${d(n.minute)}${d(n.second)}.json';
  }

  @override
  Future<void> carregar() async {
    if (!disponivel) return;
    final e = await _automatico.estado();
    if (descartado) return;
    _auto = e;
    notificar();
  }

  Future<T> executar<T>(Future<T> Function() acao) async {
    _ocupado = true;
    notificar();
    try {
      return await acao();
    } finally {
      _ocupado = false;
      notificar();
    }
  }

  Future<void> ativarAutomatico(String uri, String nome) async {
    await _automatico.definirPasta(uri, nome);
    await _agendar(true);
    await _automatico.executar();
    await carregar();
  }

  Future<void> executarAutomaticoAgora() async {
    await _automatico.executar();
    await carregar();
  }

  Future<void> desativarAutomatico() async {
    await _automatico.desativar();
    await _agendar(false);
    await carregar();
  }

  Future<String> exportarJson() => _backup.exportar();

  Future<void> restaurarJson(String json) async {
    await _backup.restaurar(json);
    _aoAlterarDados();
  }
}
