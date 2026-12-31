import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/leitor_comprovante.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/componentes.dart';
import 'package:contas_simples/ui/lancamento_form_page.dart';
import 'package:contas_simples/ui/tema.dart';
import 'package:contas_simples/viewmodel/lancamento_form_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _LeitorFake implements LeitorComprovante {
  _LeitorFake(this.texto);
  final String? texto;

  @override
  bool get suportado => true;

  @override
  Future<String?> lerTexto(OrigemImagemComprovante origem) async => texto;

  @override
  Future<String?> recuperarTextoPendente() async => null;
}

class _DetectorFalso extends DetectorCapacidade {
  @override
  Future<CapacidadeDispositivo> detectar() async =>
      const CapacidadeDispositivo(
        totalRamBytes: 3000000000,
        availRamBytes: 1000000000,
        freeStorageBytes: 1000000000,
        isLowRamDevice: false,
        is64Bit: true,
        android: true,
      );
}

Future<void> rolarAte(
  WidgetTester tester,
  Finder alvo, {
  bool paraCima = false,
}) async {
  for (var i = 0; i < 12; i++) {
    if (alvo.hitTestable().evaluate().isNotEmpty) return;
    await tester.drag(
      find.byType(ListView),
      Offset(0, paraCima ? 300 : -300),
    );
    await tester.pumpAndSettle();
  }
}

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

  testWidgets('edita lancamento com cartao e categoria arquivados', (
    tester,
  ) async {
    late Cartao cartao;
    late Categoria categoria;
    late Lancamento lancamento;
    await tester.runAsync(() async {
      await prepararBanco();
      await app.repo.salvarCartao(Cartao(nome: 'Antigo'));
      cartao = (await app.repo.listarCartoes()).first;
      categoria = (await app.repo.listarCategorias(
        TipoCategoria.despesa,
      )).firstWhere((c) => c.nome == 'Casa');
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Compra',
          valor: 10000,
          data: DateTime(2026, 2, 10),
          cartaoId: cartao.id,
          categoriaId: categoria.id,
        ),
      );
      lancamento = (await app.repo.listarLancamentos(2026, 2, 'Compra'))
          .itens
          .single
          .lancamento;
      await app.repo.definirCartaoArquivado(cartao.id!, true);
      await app.repo.arquivarCategoria(categoria.id!);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: LancamentoFormPage(
          key: const ValueKey('edit-arquivados'),
          existente: lancamento,
        ),
      ),
    );
    await esperar(tester);

    expect(find.text('Antigo (arquivado)'), findsWidgets);
    expect(find.text('Casa (arquivado)'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descrição'),
      'Compra editada',
    );
    await rolarAte(tester, find.widgetWithText(FilledButton, 'Salvar'));
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await esperar(tester);

    final salvo = await tester.runAsync(
      () => app.repo.obterLancamento(lancamento.id!),
    );
    expect(salvo!.descricao, 'Compra editada');
    expect(salvo.cartaoId, cartao.id);
    expect(salvo.categoriaId, categoria.id);
  });

  testWidgets('salvar e criar outra limpa parcelamento e cria avulsa unica', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    await tester.pumpWidget(
      const MaterialApp(
        home: LancamentoFormPage(tipo: TipoLancamento.despesa),
      ),
    );
    await esperar(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descrição'),
      'TV',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '30000',
    );
    await rolarAte(tester, find.text('Parcelado'));
    await tester.tap(find.text('Parcelado'));
    await tester.pumpAndSettle();
    await rolarAte(
      tester,
      find.widgetWithText(TextFormField, 'Número de parcelas (2 a 120)'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Número de parcelas (2 a 120)'),
      '3',
    );
    await rolarAte(tester, find.text('Salvar e criar outra'));
    await tester.tap(find.text('Salvar e criar outra'));
    await esperar(tester);

    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Parcelado'))
          .value,
      isFalse,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Despesa/receita fixa'),
          )
          .value,
      isFalse,
    );
    expect(
      find.widgetWithText(TextFormField, 'Número de parcelas (2 a 120)'),
      findsNothing,
    );

    await rolarAte(
      tester,
      find.widgetWithText(TextFormField, 'Descrição'),
      paraCima: true,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descrição'),
      'Mercado',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '5000',
    );
    await rolarAte(tester, find.widgetWithText(FilledButton, 'Salvar'));
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await esperar(tester);

    final linhas = await tester.runAsync(
      () => app.repo.db.query('lancamentos', orderBy: 'id'),
    );
    expect(linhas, hasLength(4));
    final gravadas = linhas!;
    expect(gravadas.take(3).every((l) => l['parcelas'] == 3), isTrue);
    expect(gravadas.last['descricao'], 'Mercado');
    expect(gravadas.last['parcelas'], isNull);
    expect(gravadas.last['despesa_fixa'], 0);
  });

  testWidgets('troca despesa e receita no formulario', (tester) async {
    await tester.runAsync(prepararBanco);
    await tester.pumpWidget(
      const MaterialApp(
        home: LancamentoFormPage(tipo: TipoLancamento.despesa),
      ),
    );
    await esperar(tester);

    expect(find.text('Nova despesa'), findsOneWidget);
    await tester.tap(find.text('Receita'));
    await tester.pumpAndSettle();
    expect(find.text('Nova receita'), findsOneWidget);
    expect(find.text('Recebido'), findsOneWidget);
    expect(find.text('Pago com'), findsNothing);

    await tester.tap(find.text('Despesa'));
    await tester.pumpAndSettle();
    expect(find.text('Nova despesa'), findsOneWidget);
    expect(find.text('Pago com'), findsOneWidget);
  });

  testWidgets('preenchimento rapido preenche descricao e valor', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    await tester.pumpWidget(
      const MaterialApp(
        home: LancamentoFormPage(tipo: TipoLancamento.despesa),
      ),
    );
    await esperar(tester);

    await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Preenchimento rápido'),
      'mercado 85,50',
    );
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await esperar(tester);

    expect(find.text('Mercado'), findsOneWidget);
    expect(find.text('85,50'), findsOneWidget);
  });

  testWidgets('leitura de cupom pre-preenche descricao e valor', (
    tester,
  ) async {
    late AssistenteLocal assistente;
    await tester.runAsync(() async {
      await prepararBanco();
      assistente = AssistenteLocal(
        app.repo,
        detector: _DetectorFalso(),
        leitorComprovante: _LeitorFake(
          'SUPERMERCADO BOM PRECO LTDA\n'
          'CNPJ 12.345.678/0001-90\n'
          'PIX\n'
          'VALOR TOTAL R\$ 85,50\n'
          '10/12/2026',
        ),
      );
      assistente.leituraCupomAtiva.value = true;
    });
    final vm = LancamentoFormViewModel(
      repo: app.repo,
      assistente: assistente,
      aoAlterarDados: () {},
      agora: () => DateTime(2026, 12, 10),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LancamentoFormPage(
          key: const ValueKey('cupom'),
          viewModel: vm,
        ),
      ),
    );
    await esperar(tester);

    await tester.tap(find.byIcon(Icons.document_scanner_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher da galeria'));
    await tester.pump();
    await esperar(tester);

    expect(find.text('Supermercado bom preco ltda'), findsOneWidget);
    expect(find.text('85,50'), findsOneWidget);
    expect(find.textContaining('Cupom lido'), findsOneWidget);
    vm.dispose();
  });

  testWidgets('alerta de duplicidade fora da janela e permite salvar mesmo assim', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await prepararBanco();
      final conta = (await app.repo.listarContas()).first;
      await app.repo.salvarLancamento(
        Lancamento(
          descricao: 'Mercado',
          valor: 5500,
          data: DateTime(2026, 1, 15),
          contaId: conta.id,
        ),
      );
    });
    final vm = LancamentoFormViewModel(
      repo: app.repo,
      aoAlterarDados: () {},
      agora: () => DateTime(2026, 4, 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LancamentoFormPage(
          key: const ValueKey('dup'),
          viewModel: vm,
        ),
      ),
    );
    await esperar(tester);
    vm.definirData(DateTime(2026, 1, 15));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descrição'),
      'Mercado',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '5500',
    );
    await rolarAte(tester, find.widgetWithText(FilledButton, 'Salvar'));
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await esperar(tester);

    expect(find.text('Possível lançamento repetido'), findsOneWidget);
    await tester.tap(find.text('Salvar mesmo assim'));
    await esperar(tester);

    final linhas = await tester.runAsync(
      () => app.repo.db.query(
        'lancamentos',
        where: 'descricao = ? AND valor = ?',
        whereArgs: ['Mercado', 5500],
      ),
    );
    expect(linhas, hasLength(2));
    vm.dispose();
  });
}
