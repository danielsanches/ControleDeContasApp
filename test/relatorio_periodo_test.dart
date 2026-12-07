import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/componentes.dart';
import 'package:contas_simples/ui/relatorios_page.dart';
import 'package:contas_simples/ui/tema.dart';
import 'package:contas_simples/viewmodel/relatorios_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> prepararBanco() async {
  await initializeDateFormatting('pt_BR');
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 5,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Daniel');
      },
    ),
  );
  Banco.usar(db);
  await App.iniciar();
}

Future<void> esperar(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();

  test('RelatorioServico filtra intervalo cruzando meses e monta evolucao', () async {
    await prepararBanco();
    final conta = (await app.repo.listarContas()).first;
    final cat = (await app.repo.listarCategorias(TipoCategoria.despesa)).first;

    // 3 lançamentos: jan, fev e mar de 2026
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Gasto Jan',
        valor: 10000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        categoriaId: cat.id,
        confirmado: true,
      ),
    );
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Gasto Fev',
        valor: 25000,
        data: DateTime(2026, 2, 15),
        contaId: conta.id,
        categoriaId: cat.id,
        confirmado: true,
      ),
    );
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Gasto Mar',
        valor: 40000,
        data: DateTime(2026, 3, 20),
        contaId: conta.id,
        categoriaId: cat.id,
        confirmado: true,
      ),
    );

    // Período de 01/01/2026 a 28/02/2026 -> deve somar apenas Jan + Fev (350,00).
    final rel = await app.relatorio.obter(
      2026,
      3,
      RelFiltros(
        dataInicio: DateTime(2026, 1, 1),
        dataFim: DateTime(2026, 2, 28),
      ),
    );

    expect(rel.totalDespesas, 35000);
    expect(rel.evolucaoDespesas.mensal.labels, ['Jan', 'Fev']);
    expect(rel.evolucaoDespesas.mensal.series.single.valores, [10000, 25000]);
  });

  testWidgets('RelatoriosPage aplica atalho de periodo, exibe faixa e limpa', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    final vm = RelatoriosViewModel(referencia: DateTime(2026, 12, 7));

    await tester.pumpWidget(
      MaterialApp(
        theme: Tema.claro(),
        home: RelatoriosPage(viewModel: vm),
      ),
    );
    await esperar(tester);

    // Inicialmente exibe SeletorMes.
    expect(find.byType(SeletorMes), findsOneWidget);

    // Abre filtros e escolhe atalho "30 dias".
    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();

    // Botões Limpar e Aplicar seguem o mesmo padrão de altura do tema.
    final limparSize = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Limpar'),
    );
    final aplicarSize = tester.getSize(
      find.widgetWithText(FilledButton, 'Aplicar'),
    );
    expect(limparSize.height, aplicarSize.height);

    await tester.tap(find.text('30 dias'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aplicar'));
    await esperar(tester);

    // SeletorMes sai e entra a faixa de período com botão de limpar.
    expect(find.byType(SeletorMes), findsNothing);
    expect(find.byTooltip('Voltar para visão mensal'), findsOneWidget);
    expect(vm.filtros.temPeriodo, isTrue);

    // Limpa o período pelo botão X e volta ao SeletorMes.
    await tester.tap(find.byTooltip('Voltar para visão mensal'));
    await esperar(tester);

    expect(find.byType(SeletorMes), findsOneWidget);
    expect(vm.filtros.temPeriodo, isFalse);
  });

  test('periodo dentro de um mes: barra do mes conta so o intervalo', () async {
    await prepararBanco();
    final conta = (await app.repo.listarContas()).first;
    final cat = (await app.repo.listarCategorias(TipoCategoria.despesa)).first;
    for (final (dia, valor) in [(5, 10000), (15, 20000), (25, 40000)]) {
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Gasto $dia',
          valor: valor,
          data: DateTime(2026, 3, dia),
          contaId: conta.id,
          categoriaId: cat.id,
          confirmado: true,
        ),
      );
    }

    final rel = await app.relatorio.obter(
      2026,
      3,
      RelFiltros(
        dataInicio: DateTime(2026, 3, 10),
        dataFim: DateTime(2026, 3, 20),
      ),
    );

    expect(rel.totalDespesas, 20000);
    expect(rel.evolucaoDespesas.mensal.series.single.valores.last, 20000);
  });

  testWidgets('fechar o painel de filtros sem Aplicar descarta a edicao', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    final vm = RelatoriosViewModel(referencia: DateTime(2026, 12, 7));

    await tester.pumpWidget(
      MaterialApp(
        theme: Tema.claro(),
        home: RelatoriosPage(viewModel: vm),
      ),
    );
    await esperar(tester);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 dias'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.text('30 dias'))).pop();
    await esperar(tester);

    expect(vm.filtros.temPeriodo, isFalse);
    expect(find.byType(SeletorMes), findsOneWidget);
  });
}
