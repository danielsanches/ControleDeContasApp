import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/componentes.dart';
import 'package:contas_simples/ui/lancamento_form_page.dart';
import 'package:contas_simples/ui/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> esperar(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pumpAndSettle();
}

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

void main() {
  sqfliteFfiInit();

  testWidgets('nova despesa inicia com Pago desmarcado e reseta em criar outra', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);

    await tester.pumpWidget(
      const MaterialApp(home: LancamentoFormPage(tipo: TipoLancamento.despesa)),
    );
    await esperar(tester);

    SwitchListTile tilePago() => tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Pago'),
    );

    expect(tilePago().value, isFalse);

    // Marca como pago, salva com "Salvar e criar outra" e verifica reset para false.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descrição'),
      'Mercado',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '5000',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Pago'));
    await tester.pumpAndSettle();
    expect(tilePago().value, isTrue);

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar e criar outra'));
    await esperar(tester);

    expect(tilePago().value, isFalse);

    final gravados = await tester.runAsync(
      () => app.repo.db.query('lancamentos'),
    );
    expect(gravados!.single['confirmado'], 1);
  });

  testWidgets('mostra mes de lancamento baseado no vencimento do cartao', (
    tester,
  ) async {
    late Conta conta;
    late Cartao cartao;
    await tester.runAsync(() async {
      await prepararBanco();
      conta = (await app.repo.listarContas()).first;
      await app.repo.salvarCartao(
        Cartao(nome: 'Ourocard', diaFechamento: 30, diaVencimento: 10),
      );
      cartao = (await app.repo.listarCartoes()).first;
    });

    // Data fixa 15/10/2026 no Ourocard (fecha 30, vence 10) -> Novembro de 2026 (vencimento 10/11).
    final rascunho = Lancamento(
      id: 999,
      descricao: 'Compra teste',
      valor: 10000,
      data: DateTime(2026, 10, 15),
      cartaoId: cartao.id,
      confirmado: false,
    );

    await tester.pumpWidget(
      MaterialApp(home: LancamentoFormPage(existente: rascunho)),
    );
    await esperar(tester);

    expect(
      find.text('Será lançado em Novembro de 2026 (vencimento 10/11)'),
      findsOneWidget,
    );

    // Ao trocar para conta corrente, o aviso do cartão some.
    await tester.tap(find.text('Ourocard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(conta.nome).last);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Será lançado em'),
      findsNothing,
    );
  });

  testWidgets('lista de categorias exibe os icones das categorias', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await prepararBanco();
      final pais = await app.repo.listarCategorias(TipoCategoria.despesa);
      final carro = pais.firstWhere((c) => c.nome == 'Carro');
      await app.repo.salvarCategoria(
        Categoria(
          nome: 'Combustível',
          tipo: TipoCategoria.despesa,
          icone: 'bi-fuel-pump',
          cor: carro.cor,
          paiId: carro.id,
        ),
      );
    });

    await tester.pumpWidget(
      const MaterialApp(home: LancamentoFormPage(tipo: TipoLancamento.despesa)),
    );
    await esperar(tester);

    await tester.tap(find.text('Sem categoria'));
    await tester.pumpAndSettle();

    // Todas as categorias abertas no menu renderizam IconeCategoria.
    expect(find.byType(IconeCategoria), findsWidgets);
    expect(find.text('Combustível'), findsWidgets);

    await tester.tap(find.text('Combustível').last);
    await tester.pumpAndSettle();

    // Selecionada no campo fechado também mantém o ícone sem erro de overflow.
    expect(find.byType(IconeCategoria), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('botoes Salvar e Salvar e criar outra tem a mesma altura', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);

    await tester.pumpWidget(
      MaterialApp(
        theme: Tema.claro(),
        home: const LancamentoFormPage(tipo: TipoLancamento.despesa),
      ),
    );
    await esperar(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();

    final salvarSize = tester.getSize(
      find.widgetWithText(FilledButton, 'Salvar'),
    );
    final outraSize = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Salvar e criar outra'),
    );

    expect(salvarSize.height, outraSize.height);
    expect(salvarSize.width, outraSize.width);
  });

  testWidgets('nao mostra opcao fixa ao editar parcela, mas mostra em avulso', (
    tester,
  ) async {
    late Conta conta;
    await tester.runAsync(() async {
      await prepararBanco();
      conta = (await app.repo.listarContas()).first;
    });

    final parcela = Lancamento(
      id: 10,
      descricao: 'TV',
      valor: 10000,
      data: DateTime(2026, 2, 10),
      contaId: conta.id,
      parcela: 2,
      parcelas: 3,
      serie: 1,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LancamentoFormPage(
          key: const ValueKey('parcela'),
          existente: parcela,
        ),
      ),
    );
    await esperar(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.text('Despesa/receita fixa'), findsNothing);

    final avulso = Lancamento(
      id: 11,
      descricao: 'Mercado',
      valor: 5000,
      data: DateTime(2026, 2, 10),
      contaId: conta.id,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LancamentoFormPage(
          key: const ValueKey('avulso'),
          existente: avulso,
        ),
      ),
    );
    await esperar(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.text('Despesa/receita fixa'), findsOneWidget);
  });
}
