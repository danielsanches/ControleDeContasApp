import 'package:flutter/material.dart';

import 'data/assistente_gastos.dart';
import 'data/assistente_local.dart';
import 'data/backup.dart';
import 'data/backup_automatico.dart';
import 'data/destino_plataforma.dart';
import 'data/banco.dart';
import 'data/relatorio.dart';
import 'data/repositorio.dart';
import 'seguranca.dart';

/// Acesso global aos serviços e aviso de mudança de dados para as telas.
class App {
  App._(this.repo, this.relatorio, this.backup)
    : seguranca = Seguranca(repo),
      automatico = BackupAutomatico(repo, backup, DestinoSaf()),
      assistente = AssistenteLocal(repo) {
    perguntasGastos = AssistenteGastos(repo, assistente);
  }

  final Repositorio repo;
  final RelatorioServico relatorio;
  final BackupServico backup;
  final Seguranca seguranca;
  final BackupAutomatico automatico;
  final AssistenteLocal assistente;
  late final AssistenteGastos perguntasGastos;

  /// Incrementado a cada alteração de dados; as telas escutam para recarregar.
  final ValueNotifier<int> mudancas = ValueNotifier(0);

  /// Tema escolhido pelo usuário (automático segue o sistema).
  final ValueNotifier<ThemeMode> tema = ValueNotifier(ThemeMode.system);

  static late App instancia;

  static Future<void> iniciar() async {
    final db = await Banco.abrir();
    instancia = App._(Repositorio(db), RelatorioServico(db), BackupServico(db));
    await instancia.seguranca.carregar();
    await instancia.assistente.carregar();
    final salvo = await instancia.repo.obterPreferencia(_chaveTema);
    instancia.tema.value = ThemeMode.values.firstWhere(
      (m) => m.name == salvo,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> definirTema(ThemeMode modo) async {
    tema.value = modo;
    await repo.salvarPreferencia(_chaveTema, modo.name);
  }

  static const _chaveTema = 'tema';

  void notificar() => mudancas.value++;
}

App get app => App.instancia;
