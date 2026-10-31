import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/lancamentos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> esperar(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();

  testWidgets('deslizar a linha revela marcar como pago, editar e excluir', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('pt_BR');
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 3,
          onCreate: (db, _) async {
            await Banco.criarEsquema(db);
            await Banco.semearPadrao(db, 'Daniel');
          },
        ),
      );
      Banco.usar(db);
      await App.iniciar();
      final conta = (await app.repo.listarContas()).first;
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Conta de luz',
          valor: 12000,
          data: DateTime(DateTime.now().year, DateTime.now().month, 5),
          contaId: conta.id,
          confirmado: false,
        ),
      );
    });

    await tester.pumpWidget(const MaterialApp(home: LancamentosPage()));
    await esperar(tester);
    expect(find.text('Conta de luz'), findsOneWidget);
    expect(find.byIcon(Icons.delete_rounded), findsNothing); // fechado

    Future<int> confirmado() async => (await tester.runAsync(() async {
      final r = await app.repo.db.query('lancamentos');
      return r.first['confirmado'] as int;
    }))!;

    // 1) Deslizar para a esquerda mostra os três botões.
    await tester.drag(find.text('Conta de luz'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.thumb_up_alt_rounded), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.delete_rounded), findsOneWidget);

    // 2) Marcar como pago.
    expect(await confirmado(), 0);
    await tester.tap(find.byIcon(Icons.thumb_up_alt_rounded));
    await esperar(tester);
    expect(await confirmado(), 1);

    // 3) Editar abre o formulário do lançamento.
    await tester.drag(find.text('Conta de luz'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500)); // transicao da rota
    expect(find.text('Editar despesa'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await esperar(tester);

    // 4) Excluir pede confirmação e remove o lançamento.
    await tester.drag(find.text('Conta de luz'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Excluir lançamento'), findsOneWidget);
    await tester.tap(find.text('Excluir'));
    await esperar(tester);
    expect(find.text('Conta de luz'), findsNothing);
  });
}
