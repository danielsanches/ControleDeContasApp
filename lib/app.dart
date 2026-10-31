import 'package:flutter/foundation.dart';

import 'data/backup.dart';
import 'data/banco.dart';
import 'data/relatorio.dart';
import 'data/repositorio.dart';

/// Acesso global aos serviços e aviso de mudança de dados para as telas.
class App {
  App._(this.repo, this.relatorio, this.backup);

  final Repositorio repo;
  final RelatorioServico relatorio;
  final BackupServico backup;

  /// Incrementado a cada alteração de dados; as telas escutam para recarregar.
  final ValueNotifier<int> mudancas = ValueNotifier(0);

  static late final App instancia;

  static Future<void> iniciar() async {
    final db = await Banco.abrir();
    instancia = App._(Repositorio(db), RelatorioServico(db), BackupServico(db));
  }

  void notificar() => mudancas.value++;
}

App get app => App.instancia;
