import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'backup.dart';
import 'backup_automatico.dart';
import 'banco.dart';
import 'destino_plataforma.dart';
import 'repositorio.dart';

/// Só o Android agenda o backup semanal em segundo plano.
bool get backupAutomaticoDisponivel =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Ponto de entrada da tarefa em segundo plano (roda em outro isolate).
@pragma('vm:entry-point')
void despachanteBackup() {
  Workmanager().executeTask((nome, dados) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final db = await Banco.abrir();
      final auto = BackupAutomatico(
        Repositorio(db),
        BackupServico(db),
        DestinoSaf(),
      );
      await auto.executarSeVencido();
      return true;
    } catch (_) {
      return false; // o sistema tenta de novo mais tarde
    }
  });
}

Future<void> iniciarTarefaDeBackup() async {
  if (!backupAutomaticoDisponivel) return;
  await Workmanager().initialize(despachanteBackup);
}

/// Liga ou desliga o agendamento semanal.
Future<void> agendarBackupSemanal(bool ligado) async {
  if (!backupAutomaticoDisponivel) return;
  final w = Workmanager();
  if (!ligado) {
    await w.cancelByUniqueName(BackupAutomatico.tarefa);
    return;
  }
  await w.registerPeriodicTask(
    BackupAutomatico.tarefa,
    BackupAutomatico.tarefa,
    frequency: const Duration(days: 7),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}
