import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/cartao_mes_page.dart';
import 'package:contas_simples/ui/lancamento_form_page.dart';
import 'package:contas_simples/viewmodel/lancamento_form_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repositorio> novoRepo() async {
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
  return Repositorio(db);
}

Future<void> prepararApp() async {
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

  group('deslocarFatura', () {
    test('cartao com vencimento mantem o dia correto sem deriva apos fevereiro', () {
      final cartao = Cartao(nome: 'C', diaFechamento: 25, diaVencimento: 31);
      final jan = Lancamento(
        descricao: 'Compra',
        valor: 1000,
        data: DateTime(2026, 1, 10),
        fatura: DateTime(2026, 1, 31),
      );
      final fev = deslocarFatura(jan, cartao, 1)!;
      expect(fev, DateTime(2026, 2, 28));

      final janComFaturaFev = jan.copiar()..fatura = fev;
      final mar = deslocarFatura(janComFaturaFev, cartao, 1)!;
      expect(mar, DateTime(2026, 3, 31));
    });

    test('cartao sem configuracao devolve null ao voltar ao mes da compra', () {
      final simples = Cartao(nome: 'Simples');
      final l = Lancamento(
        descricao: 'Compra',
        valor: 1000,
        data: DateTime(2026, 10, 15),
      );
      final prox = deslocarFatura(l, simples, 1);
      expect(prox, DateTime(2026, 11, 15));

      final movido = l.copiar()..fatura = prox;
      expect(deslocarFatura(movido, simples, -1), isNull);
    });
  });

  group('Repositorio.moverParaFatura', () {
    test('move entre faturas preservando data da compra e atualiza totais', () async {
      final repo = await novoRepo();
      await repo.salvarCartao(
        Cartao(nome: 'Ouro', diaFechamento: 30, diaVencimento: 10),
      );
      final ouro = (await repo.listarCartoes()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Notebook',
          valor: 50000,
          data: DateTime(2026, 10, 15), // fatura inicial: 10/11/2026
          cartaoId: ouro.id,
          confirmado: false,
        ),
      );
      final id = (await repo.listarLancamentos(2026, 11, null))
          .itens
          .single
          .lancamento
          .id!;

      // Envia para a próxima fatura (dez/2026)
      final mov = await repo.moverParaFatura(id, 1);
      expect(mov.faturaEfetiva, DateTime(2026, 12, 10));
      expect((await repo.totaisMes(2026, 11)).$2, 0);
      expect((await repo.totaisMes(2026, 12)).$2, 50000);

      final salvo = (await repo.obterLancamento(id))!;
      expect(salvo.data, DateTime(2026, 10, 15)); // data da compra preservada
      expect(salvo.fatura, DateTime(2026, 12, 10));

      // Pagar fatura agora encontra no novo mês (dez/2026)
      expect(await repo.pagarFaturaDoMes(ouro.id!, 2026, 11), isEmpty);
      expect(await repo.pagarFaturaDoMes(ouro.id!, 2026, 12), hasLength(1));

      // Desfazer volta para nov/2026
      await repo.desfazerMovimentacaoFatura(id, mov);
      expect((await repo.totaisMes(2026, 11)).$2, 50000);
      expect((await repo.totaisMes(2026, 12)).$2, 0);

      // Move para fatura anterior (out/2026)
      final movAnt = await repo.moverParaFatura(id, -1);
      expect(movAnt.faturaEfetiva, DateTime(2026, 10, 10));
      expect((await repo.totaisMes(2026, 10)).$2, 50000);
    });

    test('cartao sem fechamento/vencimento usa fatura e limpa ao voltar', () async {
      final repo = await novoRepo();
      await repo.salvarCartao(Cartao(nome: 'Simples'));
      final s = (await repo.listarCartoes()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Cafe',
          valor: 1500,
          data: DateTime(2026, 10, 12),
          cartaoId: s.id,
        ),
      );
      final id = (await repo.listarLancamentos(2026, 10, null))
          .itens
          .single
          .lancamento
          .id!;

      await repo.moverParaFatura(id, 1);
      expect((await repo.totaisMes(2026, 10)).$2, 0);
      expect((await repo.totaisMes(2026, 11)).$2, 1500);
      final moved = (await repo.obterLancamento(id))!;
      expect(moved.data, DateTime(2026, 10, 12));
      expect(moved.fatura, DateTime(2026, 11, 12));

      await repo.moverParaFatura(id, -1);
      expect((await repo.totaisMes(2026, 10)).$2, 1500);
      expect((await repo.obterLancamento(id))!.fatura, isNull);
    });

    test('despesa fixa movida nao duplica ao revisitar mes e undo limpa exclusao', () async {
      final repo = await novoRepo();
      await repo.salvarCartao(
        Cartao(nome: 'Ouro', diaFechamento: 30, diaVencimento: 10),
      );
      final ouro = (await repo.listarCartoes()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Streaming',
          valor: 4000,
          data: DateTime(2026, 10, 15), // fatura nov/2026
          cartaoId: ouro.id,
          despesaFixa: true,
        ),
      );
      final id = (await repo.listarLancamentos(2026, 11, null))
          .itens
          .single
          .lancamento
          .id!;

      final mov = await repo.moverParaFatura(id, 1); // nov -> dez
      // Revisitar nov não deve recriar a despesa fixa no mês de origem
      expect((await repo.listarLancamentos(2026, 11, null)).itens, isEmpty);
      expect((await repo.listarLancamentos(2026, 12, null)).itens, hasLength(2));

      await repo.desfazerMovimentacaoFatura(id, mov);
      expect((await repo.listarLancamentos(2026, 11, null)).itens, hasLength(1));
      final exclusoes = await repo.db.query('recorrencias_excluidas');
      expect(exclusoes, isEmpty);
    });

    test('recusa mover lancamento de conta bancaria', () async {
      final repo = await novoRepo();
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Luz',
          valor: 10000,
          data: DateTime(2026, 10, 10),
          contaId: conta.id,
        ),
      );
      final id = (await repo.listarLancamentos(2026, 10, null))
          .itens
          .single
          .lancamento
          .id!;

      expect(
        () => repo.moverParaFatura(id, 1),
        throwsA(isA<RegraNegocioException>()),
      );
    });
  });

  test('LancamentoFormViewModel move fatura ao vivo e persiste ao salvar', () async {
    final repo = await novoRepo();
    await repo.salvarCartao(
      Cartao(nome: 'Ouro', diaFechamento: 30, diaVencimento: 10),
    );
    final ouro = (await repo.listarCartoes()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Jantar',
        valor: 8000,
        data: DateTime(2026, 10, 15), // fatura nov/2026
        cartaoId: ouro.id,
      ),
    );
    final existente = (await repo.listarLancamentos(2026, 11, null))
        .itens
        .single
        .lancamento;

    final vm = LancamentoFormViewModel(
      existente: existente,
      repo: repo,
      aoAlterarDados: () {},
    );
    await vm.carregar();

    expect(vm.podeMoverFatura, isTrue);
    expect(
      vm.textoMesCartao,
      'Será lançado em Novembro de 2026 (vencimento 10/11)',
    );

    vm.moverFatura(1);
    expect(
      vm.textoMesCartao,
      'Será lançado em Dezembro de 2026 (vencimento 10/12)',
    );

    await vm.salvar(descricao: 'Jantar', valorCentavos: 8000);
    final atualizado = (await repo.obterLancamento(existente.id!))!;
    expect(atualizado.data, DateTime(2026, 10, 15));
    expect(atualizado.fatura, DateTime(2026, 12, 10));

    // Mudar a data reseta o deslocamento manual
    final vm2 = LancamentoFormViewModel(
      existente: atualizado,
      repo: repo,
      aoAlterarDados: () {},
    );
    await vm2.carregar();
    vm2.moverFatura(1);
    expect(
      vm2.textoMesCartao,
      'Será lançado em Janeiro de 2027 (vencimento 10/01)',
    );
    vm2.definirData(DateTime(2026, 10, 16));
    expect(vm2.podeMoverFatura, isFalse);
    expect(
      vm2.textoMesCartao,
      'Será lançado em Novembro de 2026 (vencimento 10/11)',
    );
    vm.dispose();
    vm2.dispose();
  });

  test('mover compra parcelada com "este e os proximos" desloca as parcelas seguintes', () async {
    final repo = await novoRepo();
    await repo.salvarCartao(
      Cartao(nome: 'Ouro', diaFechamento: 30, diaVencimento: 10),
    );
    final ouro = (await repo.listarCartoes()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'TV',
        valor: 30000,
        data: DateTime(2026, 10, 15), // parcelas: faturas nov/26, dez/26, jan/27
        cartaoId: ouro.id,
        parcelas: 3,
      ),
    );

    Future<List<DateTime>> faturas() async {
      final rows = await repo.db.query(
        'lancamentos',
        where: "descricao = 'TV'",
        orderBy: 'parcela ASC',
      );
      return rows.map((r) => Lancamento.deMapa(r).dataEfetiva).toList();
    }

    expect(await faturas(), [
      DateTime(2026, 11, 10),
      DateTime(2026, 12, 10),
      DateTime(2027, 1, 10),
    ]);

    // Move parcela 1/3 para a próxima fatura (+1) com "este e os próximos"
    final p1 = (await repo.listarLancamentos(2026, 11, null))
        .itens
        .single
        .lancamento;
    final vm = LancamentoFormViewModel(
      existente: p1,
      repo: repo,
      aoAlterarDados: () {},
    );
    await vm.carregar();
    vm.moverFatura(1);
    await vm.salvar(descricao: 'TV', valorCentavos: p1.valor, proximos: true);
    vm.dispose();

    expect(await faturas(), [
      DateTime(2026, 12, 10),
      DateTime(2027, 1, 10),
      DateTime(2027, 2, 10),
    ]);

    // Move parcela 2/3 para a fatura anterior (-1) com "este e os próximos":
    // 1/3 permanece em dez/26, 2/3 volta para dez/26 e 3/3 volta para jan/27
    final p2 = (await repo.listarLancamentos(2027, 1, null))
        .itens
        .single
        .lancamento;
    final vm2 = LancamentoFormViewModel(
      existente: p2,
      repo: repo,
      aoAlterarDados: () {},
    );
    await vm2.carregar();
    vm2.moverFatura(-1);
    await vm2.salvar(descricao: 'TV', valorCentavos: p2.valor, proximos: true);
    vm2.dispose();

    expect(await faturas(), [
      DateTime(2026, 12, 10),
      DateTime(2026, 12, 10),
      DateTime(2027, 1, 10),
    ]);
  });

  testWidgets('menu de segurar move compra para proxima fatura e desfaz', (tester) async {
    late Cartao bb;
    await tester.runAsync(() async {
      await prepararApp();
      await app.repo.salvarCartao(
        Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
      );
      bb = (await app.repo.listarCartoes()).first;
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Farmacia',
          valor: 4500,
          data: DateTime(2026, 10, 15), // fatura nov/2026
          cartaoId: bb.id,
        ),
      );
    });

    Future<void> esperar() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.pumpWidget(MaterialApp(
      home: CartaoMesPage(cartao: bb, ano: 2026, mes: 11),
    ));
    await esperar();

    expect(find.text('Farmacia'), findsOneWidget);
    await tester.longPress(find.text('Farmacia'));
    await tester.pumpAndSettle();

    expect(find.text('Enviar para fatura anterior'), findsOneWidget);
    expect(find.text('Enviar para próxima fatura'), findsOneWidget);

    await tester.tap(find.text('Enviar para próxima fatura'));
    await esperar();

    expect(find.text('Farmacia'), findsNothing);
    expect(find.text('Nenhuma compra neste mês.'), findsOneWidget);
    expect(find.text('Movido para a fatura de Dezembro de 2026.'), findsOneWidget);

    await tester.tap(find.text('Desfazer'));
    await esperar();

    expect(find.text('Farmacia'), findsOneWidget);
  });

  testWidgets('formulario de edicao exibe atalhos de fatura anterior e proxima', (tester) async {
    late Lancamento compra;
    await tester.runAsync(() async {
      await prepararApp();
      await app.repo.salvarCartao(
        Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
      );
      final bb = (await app.repo.listarCartoes()).first;
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Livros',
          valor: 7500,
          data: DateTime(2026, 10, 15), // fatura nov/2026
          cartaoId: bb.id,
        ),
      );
      compra = (await app.repo.listarLancamentos(2026, 11, null))
          .itens
          .single
          .lancamento;
    });

    await tester.pumpWidget(MaterialApp(
      home: LancamentoFormPage(existente: compra),
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();

    expect(
      find.text('Será lançado em Novembro de 2026 (vencimento 10/11)'),
      findsOneWidget,
    );
    expect(find.text('Fatura anterior'), findsOneWidget);
    expect(find.text('Próxima fatura'), findsOneWidget);

    await tester.tap(find.text('Próxima fatura'));
    await tester.pump();
    expect(
      find.text('Será lançado em Dezembro de 2026 (vencimento 10/12)'),
      findsOneWidget,
    );

    await tester.tap(find.text('Fatura anterior'));
    await tester.pump();
    expect(
      find.text('Será lançado em Novembro de 2026 (vencimento 10/11)'),
      findsOneWidget,
    );
  });
}
