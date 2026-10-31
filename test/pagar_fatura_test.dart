import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/cartao_mes_page.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> preparar() async {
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
}

Future<int> confirmados(String descricao) async {
  final r = await app.repo.db.query(
    'lancamentos',
    where: 'descricao = ?',
    whereArgs: [descricao],
  );
  return r.first['confirmado'] as int;
}

void main() {
  sqfliteFfiInit();

  Future<(Cartao, Cartao)> semear() async {
    await app.repo.salvarCartao(Cartao(nome: 'BB'));
    await app.repo.salvarCartao(Cartao(nome: 'Inter'));
    final cartoes = await app.repo.listarCartoes();
    final bb = cartoes.firstWhere((c) => c.nome == 'BB');
    final inter = cartoes.firstWhere((c) => c.nome == 'Inter');
    final h = DateTime.now();
    Future<void> add(String d, int v, Cartao c, DateTime data, bool ok) =>
        app.repo.salvarLancamento(Lancamento(
          descricao: d,
          valor: v,
          data: data,
          cartaoId: c.id,
          confirmado: ok,
        ));
    final mes = DateTime(h.year, h.month, 10);
    final proximo = DateTime(h.year, h.month + 1, 10);
    await add('BB pendente 1', 10000, bb, mes, false);
    await add('BB pendente 2', 5000, bb, mes, false);
    await add('BB ja paga', 2000, bb, mes, true);
    await add('BB mes seguinte', 7000, bb, proximo, false);
    await add('Inter pendente', 3000, inter, mes, false);
    return (bb, inter);
  }

  test('pagar fatura marca so o cartao e o mes certos e permite desfazer', () async {
    await preparar();
    final (bb, _) = await semear();
    final h = DateTime.now();

    final ids = await app.repo.pagarFaturaDoMes(bb.id!, h.year, h.month);
    expect(ids, hasLength(2)); // so as pendentes do BB neste mes

    expect(await confirmados('BB pendente 1'), 1);
    expect(await confirmados('BB pendente 2'), 1);
    expect(await confirmados('BB mes seguinte'), 0); // outro mes
    expect(await confirmados('Inter pendente'), 0); // outro cartao

    // Sem pendentes, nada muda.
    expect(await app.repo.pagarFaturaDoMes(bb.id!, h.year, h.month), isEmpty);

    await app.repo.marcarPendentes(ids);
    expect(await confirmados('BB pendente 1'), 0);
    expect(await confirmados('BB pendente 2'), 0);
    expect(await confirmados('BB ja paga'), 1); // ja estava paga: intacta
  });

  testWidgets('botao Pagar fatura paga todas as pendentes e desfaz', (tester) async {
    late Cartao bb;
    await tester.runAsync(() async {
      await preparar();
      bb = (await semear()).$1;
    });
    final h = DateTime.now();

    Future<void> esperar() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.pumpWidget(MaterialApp(
      home: CartaoMesPage(cartao: bb, ano: h.year, mes: h.month),
    ));
    await esperar();

    expect(find.text('Em aberto'), findsOneWidget);
    // Pendente: 100,00 + 50,00 = 150,00 (a compra paga nao entra).
    final rotulo = 'Pagar fatura • ${formatarMoeda(15000)}';
    expect(find.text(rotulo), findsOneWidget);

    await tester.tap(find.text(rotulo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pagar fatura'), findsWidgets); // titulo do dialogo
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar fatura'));
    await tester.pump();
    await esperar();

    expect(find.text('Paga'), findsOneWidget);
    expect(find.text('Em aberto'), findsNothing);
    expect(find.textContaining('Pagar fatura •'), findsNothing);
    expect(find.text('Fatura paga (2 compras).'), findsOneWidget);

    await tester.tap(find.text('Desfazer'));
    await tester.pump();
    await esperar();

    expect(find.text('Em aberto'), findsOneWidget);
    expect(find.text(rotulo), findsOneWidget);
  });
}
