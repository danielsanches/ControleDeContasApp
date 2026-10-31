import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/relatorios_page.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Conta (R$ 30) e compra no cartao (R$ 100, fatura no mes seguinte), ambas
/// na categoria Casa e no mes atual.
Future<void> preparar() async {
  await initializeDateFormatting('pt_BR');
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

  final conta = (await app.repo.listarContas()).first;
  await app.repo.salvarCartao(
    Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
  );
  final bb = (await app.repo.listarCartoes()).first;
  final casa = (await app.repo.listarCategorias(
    TipoCategoria.despesa,
  )).firstWhere((c) => c.nome == 'Casa');
  final h = DateTime.now();
  await app.repo.salvarLancamento(
    Lancamento(
      descricao: 'Luz',
      valor: 3000,
      data: DateTime(h.year, h.month, 20),
      contaId: conta.id,
      categoriaId: casa.id,
    ),
  );
  await app.repo.salvarLancamento(
    Lancamento(
      descricao: 'Compra no cartao',
      valor: 10000,
      data: DateTime(h.year, h.month, 15),
      cartaoId: bb.id,
      categoriaId: casa.id,
    ),
  );
}

void main() {
  sqfliteFfiInit();

  test('relatorio conta o cartao pela fatura ou pela data da compra', () async {
    await preparar();
    final h = DateTime.now();
    final proximo = DateTime(h.year, h.month + 1, 1);

    final fatura = await app.relatorio.obter(h.year, h.month);
    expect(fatura.totalDespesas, 3000); // compra so entra no mes da fatura

    final compra = await app.relatorio.obter(
      h.year,
      h.month,
      RelFiltros(baseCartao: BaseCartao.compra),
    );
    expect(compra.totalDespesas, 13000); // compra conta na data da compra

    final proxFatura = await app.relatorio.obter(proximo.year, proximo.month);
    expect(proxFatura.totalDespesas, 10000);
    final proxCompra = await app.relatorio.obter(
      proximo.year,
      proximo.month,
      RelFiltros(baseCartao: BaseCartao.compra),
    );
    expect(proxCompra.totalDespesas, 0);
  });

  testWidgets('escolher a base no painel muda o total e e lembrado', (
    tester,
  ) async {
    await tester.runAsync(preparar);

    Future<void> esperar() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.pumpWidget(const MaterialApp(home: RelatoriosPage()));
    await esperar();

    // Padrao: fatura. O mes atual so mostra a despesa da conta (R$ 30,00).
    expect(
      find.textContaining('data da fatura', findRichText: true),
      findsOneWidget,
    );
    expect(find.text(formatarMoeda(3000)), findsWidgets);
    expect(find.text(formatarMoeda(13000)), findsNothing);

    await tester.tap(find.textContaining('data da fatura', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Gastos de cartão com base na'), findsOneWidget);
    expect(find.text('Data da fatura'), findsOneWidget);
    expect(find.text('Data da compra'), findsOneWidget);

    await tester.tap(find.text('Data da compra'));
    await tester.pump();
    await esperar();

    expect(
      find.textContaining('data da compra', findRichText: true),
      findsOneWidget,
    );
    expect(find.text(formatarMoeda(13000)), findsWidgets); // conta + cartao

    final salvo = await tester.runAsync(
      () => app.repo.obterPreferencia('relatorio_base_cartao'),
    );
    expect(salvo, 'compra');
  });
}
