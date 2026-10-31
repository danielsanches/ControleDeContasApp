import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/ui/mais_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets('escolher o tema atualiza o app e e lembrado ao reabrir', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 2,
          onCreate: (db, _) async {
            await Banco.criarEsquema(db);
            await Banco.semearPadrao(db, 'Teste');
          },
        ),
      );
      Banco.usar(db);
      await App.iniciar();
    });
    expect(app.tema.value, ThemeMode.system);

    await tester.pumpWidget(const MaterialApp(home: MaisPage()));
    expect(find.text('Tema'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Escuro'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(app.tema.value, ThemeMode.dark);

    // "Reabre" o app: o tema escolhido deve ser carregado do banco.
    await tester.runAsync(() async {
      app.tema.value = ThemeMode.system;
      await App.iniciar();
    });
    expect(app.tema.value, ThemeMode.dark);

    await tester.runAsync(() async {
      await tester.tap(find.text('Claro'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(app.tema.value, ThemeMode.light);
  });
}
