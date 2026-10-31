import 'dart:io';

import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('preferencia e gravada, lida e substituida', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: 2,
        onCreate: (db, _) => Banco.criarEsquema(db),
      ),
    );
    final repo = Repositorio(db);
    expect(await repo.obterPreferencia('tema'), isNull);
    await repo.salvarPreferencia('tema', 'dark');
    expect(await repo.obterPreferencia('tema'), 'dark');
    await repo.salvarPreferencia('tema', 'light');
    expect(await repo.obterPreferencia('tema'), 'light');
  });

  test(
    'migracao da versao 1 cria a tabela de preferencias sem perder dados',
    () async {
      final pasta = Directory.systemTemp.createTempSync('migracao');
      addTearDown(() => pasta.deleteSync(recursive: true));
      final caminho = '${pasta.path}/t.db';
      final v1 = await databaseFactoryFfi.openDatabase(
        caminho,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE contas (id INTEGER PRIMARY KEY, nome TEXT)',
            );
            await db.insert('contas', {'nome': 'Antiga'});
          },
        ),
      );
      await v1.close();
      // Reabre na versao 2 aplicando o mesmo passo de upgrade do app.
      final v2 = await databaseFactoryFfi.openDatabase(
        caminho,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 2,
          onUpgrade: (db, anterior, _) async {
            await db.execute(
              'CREATE TABLE IF NOT EXISTS preferencias (chave TEXT PRIMARY KEY, valor TEXT NOT NULL)',
            );
          },
        ),
      );
      expect((await v2.query('contas')).single['nome'], 'Antiga');
      await v2.insert('preferencias', {'chave': 'tema', 'valor': 'dark'});
      expect((await v2.query('preferencias')).length, 1);
      await v2.close();
    },
  );
}
