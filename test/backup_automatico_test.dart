import 'dart:typed_data';

import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/backup_automatico.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DestinoFalso implements DestinoBackup {
  final arquivos = <String, Uint8List>{};
  bool falhar = false;

  @override
  Future<void> gravar(String pasta, String nome, Uint8List bytes) async {
    if (falhar) throw Exception('sem permissao');
    arquivos[nome] = bytes;
  }

  @override
  Future<List<ArquivoBackup>> listar(String pasta) async => [
    for (final n in arquivos.keys) ArquivoBackup(n, n),
  ];

  @override
  Future<void> apagar(String uri) async => arquivos.remove(uri);
}

Future<BackupAutomatico> preparar(DestinoFalso destino) async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 4,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Daniel');
      },
    ),
  );
  Banco.usar(db);
  await App.iniciar();
  return BackupAutomatico(app.repo, app.backup, destino);
}

void main() {
  sqfliteFfiInit();

  test('desligado por padrao e nao grava nada', () async {
    final destino = DestinoFalso();
    final auto = await preparar(destino);
    expect((await auto.estado()).ativo, isFalse);
    expect(await auto.executarSeVencido(), isFalse);
    expect(destino.arquivos, isEmpty);
  });

  test('grava so quando vencido (6 dias) e registra o ultimo', () async {
    final destino = DestinoFalso();
    final auto = await preparar(destino);
    await auto.definirPasta('uri://pasta', 'Drive');

    final seg = DateTime(2026, 11, 2, 9);
    expect(await auto.executarSeVencido(agora: seg), isTrue);
    expect(destino.arquivos.keys, ['contas-simples-2026-11-02.json']);
    expect((await auto.estado()).ultimo, seg);

    expect(
      await auto.executarSeVencido(agora: seg.add(const Duration(days: 5))),
      isFalse,
    );
    expect(
      await auto.executarSeVencido(agora: seg.add(const Duration(days: 6))),
      isTrue,
    );
    expect(destino.arquivos.length, 2);
  });

  test('mantem so os 8 mais recentes e preserva arquivos de outros nomes', () async {
    final destino = DestinoFalso();
    final auto = await preparar(destino);
    await auto.definirPasta('uri://pasta', 'Drive');
    destino.arquivos['foto.json'] = Uint8List(0);

    var dia = DateTime(2026, 1, 1);
    for (var i = 0; i < 10; i++) {
      await auto.executar(agora: dia);
      dia = dia.add(const Duration(days: 7));
    }
    final nomes = destino.arquivos.keys.toList()..sort();
    expect(nomes.length, 9); // 8 backups + foto.json
    expect(nomes.contains('foto.json'), isTrue);
    expect(nomes.contains('contas-simples-2026-01-01.json'), isFalse);
    expect(nomes.contains('contas-simples-2026-01-08.json'), isFalse);
    expect(nomes.contains('contas-simples-2026-01-15.json'), isTrue);
    expect(nomes.contains('contas-simples-2026-03-05.json'), isTrue);
  });

  test('falha registra o erro, nao atualiza o ultimo e avisa atraso', () async {
    final destino = DestinoFalso();
    final auto = await preparar(destino);
    await auto.definirPasta('uri://pasta', 'Drive');
    destino.falhar = true;

    await expectLater(auto.executar(), throwsException);
    final e = await auto.estado();
    expect(e.ultimo, isNull);
    expect(e.erro, contains('sem permissao'));
    expect(e.atrasado, isTrue);

    destino.falhar = false;
    await auto.executar();
    expect((await auto.estado()).erro, isNull);
  });

  test('desativar limpa a pasta', () async {
    final auto = await preparar(DestinoFalso());
    await auto.definirPasta('uri://pasta', 'Drive');
    await auto.desativar();
    expect((await auto.estado()).ativo, isFalse);
  });
}
