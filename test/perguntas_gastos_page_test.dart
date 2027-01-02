import 'dart:async';

import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/assistente_gastos.dart';
import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/home_page.dart';
import 'package:contas_simples/ui/perguntas_gastos_page.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(Database, Repositorio, AssistenteGastos)> _abrirServico() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 6,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Daniel');
      },
    ),
  );
  final repo = Repositorio(db);
  return (db, repo, AssistenteGastos(repo, AssistenteLocal(repo)));
}

Future<void> _add(
  Repositorio repo, {
  required String descricao,
  required int valor,
  required DateTime data,
  int? categoriaId,
}) async {
  final conta = (await repo.listarContas()).single;
  await repo.salvarLancamento(
    Lancamento(
      descricao: descricao,
      valor: valor,
      data: data,
      contaId: conta.id,
      categoriaId: categoriaId,
    ),
  );
}

Future<Categoria> _categoria(
  Repositorio repo,
  String nome, {
  int? paiId,
}) async {
  await repo.salvarCategoria(
    Categoria(nome: nome, tipo: TipoCategoria.despesa, paiId: paiId),
  );
  final todas = await repo.listarTodasCategorias();
  return todas.lastWhere(
    (c) => c.nome == nome && c.paiId == paiId,
  );
}

Future<void> _aguardar(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  await tester.pumpAndSettle();
}

Future<void> _perguntar(WidgetTester tester, String pergunta) async {
  await tester.enterText(
    find.widgetWithText(TextField, 'Sua pergunta'),
    pergunta,
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Perguntar'));
  await tester.pump();
  await _aguardar(tester);
}

class _ServicoLento extends AssistenteGastos {
  _ServicoLento(Repositorio repo) : super(repo, AssistenteLocal(repo));
  final completer = Completer<RespostaGastos>();

  @override
  Future<RespostaGastos> responder(
    String pergunta, {
    DateTime? hoje,
    void Function()? aoUsarIa,
  }) => completer.future;
}

class _ServicoIa extends AssistenteGastos {
  _ServicoIa(Repositorio repo) : super(repo, AssistenteLocal(repo));
  final completer = Completer<RespostaGastos>();

  @override
  Future<RespostaGastos> responder(
    String pergunta, {
    DateTime? hoje,
    void Function()? aoUsarIa,
  }) {
    aoUsarIa?.call();
    return completer.future;
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  testWidgets('pergunta determinística responde e chips de exemplo funcionam', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final aberto = (await tester.runAsync(() async {
      final s = await _abrirServico();
      final carro = (await s.$2.listarTodasCategorias()).firstWhere(
        (c) => c.nome == 'Carro',
      );
      await _add(
        s.$2,
        descricao: 'Uber',
        valor: 12345,
        data: DateTime(2027, 1, 10),
        categoriaId: carro.id,
      );
      return s;
    }))!;
    final (db, _, servico) = aberto;
    addTearDown(db.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PerguntasGastosPage(
          servico: servico,
          hoje: DateTime(2027, 1, 15),
        ),
      ),
    );
    expect(find.text('Perguntar aos meus gastos'), findsOneWidget);
    expect(
      find.text('Quanto gastei com Carro nos últimos 6 meses?'),
      findsOneWidget,
    );
    expect(find.text('Como foi meu mês?'), findsOneWidget);

    await tester.tap(
      find.text('Quanto gastei com Carro nos últimos 6 meses?'),
    );
    await tester.pump();
    await _aguardar(tester);

    expect(find.text('Gastos com Carro'), findsOneWidget);
    expect(find.textContaining(formatarMoeda(12345)), findsWidgets);

    await tester.tap(find.text('Como foi meu mês?'));
    await tester.pump();
    await _aguardar(tester);
    expect(find.text('Resumo de janeiro de 2027'), findsOneWidget);
  });

  testWidgets('pergunta desconhecida mostra ajuda', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final aberto = (await tester.runAsync(_abrirServico))!;
    final (db, _, servico) = aberto;
    addTearDown(db.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PerguntasGastosPage(
          servico: servico,
          hoje: DateTime(2027, 1, 15),
        ),
      ),
    );
    await _perguntar(tester, 'qual a cor do céu?');

    expect(find.text('Pergunte sobre seus gastos'), findsOneWidget);
    expect(find.textContaining('Posso responder perguntas como:'), findsOneWidget);
  });

  testWidgets('desambiguação de categoria usa chips e reexecuta', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final aberto = (await tester.runAsync(() async {
      final s = await _abrirServico();
      final repo = s.$2;
      final todas = await repo.listarTodasCategorias();
      final carro = todas.firstWhere((c) => c.nome == 'Carro');
      final casa = todas.firstWhere((c) => c.nome == 'Casa');
      final manutencaoCarro = await _categoria(
        repo,
        'Manutenção',
        paiId: carro.id,
      );
      final manutencaoCasa = await _categoria(
        repo,
        'Manutenção',
        paiId: casa.id,
      );
      await _add(
        repo,
        descricao: 'Revisao',
        valor: 5000,
        data: DateTime(2027, 1, 5),
        categoriaId: manutencaoCarro.id,
      );
      await _add(
        repo,
        descricao: 'Pintura',
        valor: 7000,
        data: DateTime(2027, 1, 6),
        categoriaId: manutencaoCasa.id,
      );
      return s;
    }))!;
    final (db, _, servico) = aberto;
    addTearDown(db.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PerguntasGastosPage(
          servico: servico,
          hoje: DateTime(2027, 1, 15),
        ),
      ),
    );
    await _perguntar(tester, 'quanto gastei com manutenção em janeiro de 2027');

    expect(find.text('Escolha a categoria'), findsOneWidget);
    expect(find.text('Carro › Manutenção'), findsOneWidget);
    expect(find.text('Casa › Manutenção'), findsOneWidget);

    await tester.tap(find.text('Casa › Manutenção'));
    await tester.pump();
    await _aguardar(tester);

    expect(find.text('Gastos com Manutenção'), findsOneWidget);
    expect(find.textContaining(formatarMoeda(7000)), findsWidgets);
  });

  testWidgets('mostra carregando e desabilita o botao enquanto responde', (
    tester,
  ) async {
    final aberto = (await tester.runAsync(_abrirServico))!;
    final (db, repo, _) = aberto;
    addTearDown(db.close);
    final servico = _ServicoLento(repo);
    await tester.pumpWidget(
      MaterialApp(
        home: PerguntasGastosPage(
          servico: servico,
          hoje: DateTime(2027, 1, 15),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Sua pergunta'),
      'quanto gastei com carro',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Perguntar'));
    await tester.pump();

    expect(find.text('Buscando resposta…'), findsOneWidget);
    final botao = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Perguntar'),
    );
    expect(botao.onPressed, isNull);

    servico.completer.complete(
      const RespostaGastos(titulo: 'Pronto', texto: 'Resposta de teste'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pronto'), findsOneWidget);
    expect(find.text('Resposta de teste'), findsOneWidget);
  });

  testWidgets('caminho com IA mostra estado explicito e aviso de carga fria', (
    tester,
  ) async {
    final aberto = (await tester.runAsync(_abrirServico))!;
    final (db, repo, _) = aberto;
    addTearDown(db.close);
    final servico = _ServicoIa(repo);
    await tester.pumpWidget(
      MaterialApp(
        home: PerguntasGastosPage(
          servico: servico,
          hoje: DateTime(2027, 1, 15),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Sua pergunta'),
      'me explica isso pra mim',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Perguntar'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Interpretando com IA local…'), findsOneWidget);
    expect(
      find.textContaining('20 a 30 segundos'),
      findsOneWidget,
    );
    final botao = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Perguntar'),
    );
    expect(botao.onPressed, isNull);

    servico.completer.complete(
      const RespostaGastos(
        titulo: 'Gastos com Carro',
        texto: 'Você gastou R\$ 10,00 com Carro.',
        usouIaLocal: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Interpretação feita com IA local'), findsOneWidget);
  });

  testWidgets('Home tem atalho que abre a tela de perguntas', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = (await tester.runAsync(
      () async {
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            singleInstance: false,
            version: 6,
            onCreate: (db, _) async {
              await Banco.criarEsquema(db);
              await Banco.semearPadrao(db, 'Daniel');
            },
          ),
        );
        Banco.usar(db);
        await App.iniciar();
        return db;
      },
    ))!;
    addTearDown(database.close);

    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pump();
    await _aguardar(tester);

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.byTooltip('Perguntar aos meus gastos'), findsOneWidget);
    expect(find.text('Perguntar aos meus gastos'), findsNothing);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.byType(PerguntasGastosPage), findsOneWidget);
    expect(
      find.widgetWithText(AppBar, 'Perguntar aos meus gastos'),
      findsOneWidget,
    );
  });
}
