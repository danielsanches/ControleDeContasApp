import 'dart:io';

import 'package:contas_simples/data/banco.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('migracao v3 remove transferencias e preserva receitas e despesas', () async {
    final pasta = Directory.systemTemp.createTempSync('migracao3');
    addTearDown(() => pasta.deleteSync(recursive: true));
    final db = await databaseFactoryFfi.openDatabase(
      '${pasta.path}/t.db',
      options: OpenDatabaseOptions(singleInstance: false, version: 1),
    );
    await db.execute(
        'CREATE TABLE lancamentos (id INTEGER PRIMARY KEY, descricao TEXT, '
        'tipo INTEGER, data TEXT, conta_id INTEGER, cartao_id INTEGER, '
        'categoria_id INTEGER, despesa_fixa INTEGER DEFAULT 0, parcelas INTEGER)');
    // O passo v4 (executado em seguida) acrescenta colunas nas duas tabelas.
    await db.execute('CREATE TABLE cartoes (id INTEGER PRIMARY KEY, nome TEXT)');
    await db.insert('lancamentos', {'descricao': 'Mercado', 'tipo': 1});
    await db.insert('lancamentos', {'descricao': 'Salario', 'tipo': 2});
    await db.insert('lancamentos', {'descricao': 'Pix', 'tipo': 3});

    // A tabela de preferencias entra na v2; aqui basta o passo v3.
    await Banco.migrar(db, 2);

    final restantes = (await db.query('lancamentos', orderBy: 'id'))
        .map((r) => r['descricao'])
        .toList();
    expect(restantes, ['Mercado', 'Salario']);
    await db.close();
  });
}
