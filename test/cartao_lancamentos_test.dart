import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/lancamentos_page.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('compras de cartao viram uma linha com total e abrem o detalhe',
      (tester) async {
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
      await app.repo.salvarCartao(Cartao(nome: 'BB', cor: '#f97316'));
      await app.repo.salvarCartao(Cartao(nome: 'Vazio', cor: '#3b82f6'));
      final bb = (await app.repo.listarCartoes()).firstWhere((c) => c.nome == 'BB');
      final hoje = DateTime.now();
      final dia = DateTime(hoje.year, hoje.month, 10);

      await app.repo.salvarLancamento(Lancamento(
          descricao: 'Mercado conta', valor: 20000, data: dia, contaId: conta.id));
      await app.repo.salvarLancamento(Lancamento(
          descricao: 'Compra A', valor: 10000, data: dia, cartaoId: bb.id));
      await app.repo.salvarLancamento(Lancamento(
          descricao: 'Compra B',
          valor: 5000,
          data: dia,
          cartaoId: bb.id,
          confirmado: false));
    });

    await tester.pumpWidget(const MaterialApp(home: LancamentosPage()));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    // Lançamento da conta continua na lista; o do cartão não aparece avulso.
    expect(find.text('Mercado conta'), findsOneWidget);
    expect(find.text('Compra A'), findsNothing);
    expect(find.text('Compra B'), findsNothing);

    // Uma linha por cartão com o total do mês (R$ 150,00) e quantidade.
    expect(find.text('CARTÕES DE CRÉDITO'), findsOneWidget);
    expect(find.text('BB'), findsOneWidget);
    expect(find.text('Vazio'), findsNothing); // sem compras no mês
    expect(find.text('- ${formatarMoeda(15000)}'), findsOneWidget);
    expect(find.text('2 lançamentos • 1 pendente'), findsOneWidget);

    // Ao tocar, abre o detalhe com as compras e o total.
    await tester.tap(find.text('BB'));
    await tester.pump();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    expect(find.text('Compra A'), findsOneWidget);
    expect(find.text('Compra B'), findsOneWidget);
    expect(find.text('Mercado conta'), findsNothing);
    expect(find.text(formatarMoeda(15000)), findsOneWidget); // total no topo
    expect(find.text('Em aberto'), findsOneWidget); // há compra pendente
    expect(find.text('Total lançado no mês'), findsOneWidget);
  });
}
