import 'dart:convert';
import 'dart:typed_data';

import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/backup.dart';
import 'package:contas_simples/data/backup_automatico.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/ui/backup_page.dart';
import 'package:contas_simples/ui/cartoes_page.dart';
import 'package:contas_simples/ui/categorias_page.dart';
import 'package:contas_simples/viewmodel/backup_viewmodel.dart';
import 'package:contas_simples/viewmodel/cartoes_viewmodel.dart';
import 'package:contas_simples/viewmodel/categorias_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _DestinoFalso implements DestinoBackup {
  final arquivos = <String, Uint8List>{};

  @override
  Future<void> gravar(String pasta, String nome, Uint8List bytes) async {
    arquivos[nome] = bytes;
  }

  @override
  Future<List<ArquivoBackup>> listar(String pasta) async => [
    for (final n in arquivos.keys) ArquivoBackup(n, n),
  ];

  @override
  Future<void> apagar(String uri) async => arquivos.remove(uri);
}

Future<void> prepararBanco() async {
  await initializeDateFormatting('pt_BR');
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
}

Future<void> esperar(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 250)),
  );
  await tester.pumpAndSettle();
}

Future<void> rolarAte(
  WidgetTester tester,
  Finder alvo, {
  bool paraCima = false,
}) async {
  for (var i = 0; i < 12; i++) {
    if (alvo.hitTestable().evaluate().isNotEmpty) return;
    await tester.drag(
      find.byType(ListView).first,
      Offset(0, paraCima ? 300 : -300),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  sqfliteFfiInit();

  testWidgets('CartoesPage valida fechamento e vencimento de 1 a 31', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    final vm = CartoesViewModel(repo: app.repo);
    await tester.pumpWidget(
      MaterialApp(home: CartoesPage(viewModel: vm)),
    );
    await esperar(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Cartão teste',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Fecha dia'),
      '45',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Vence dia'),
      '10',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.text('Dia de 1 a 31'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Fecha dia'),
      '10',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Vence dia'),
      '',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.text('Informe os dois dias'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Vence dia'),
      '20',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await esperar(tester);
    expect(find.text('Cartão teste'), findsOneWidget);
    final cartao = (await tester.runAsync(() => app.repo.listarCartoes()))!
        .firstWhere((c) => c.nome == 'Cartão teste');
    expect(cartao.diaFechamento, 10);
    expect(cartao.diaVencimento, 20);
    vm.dispose();
  });

  testWidgets('CategoriasPage cria subcategoria, arquiva, reativa e bloqueia padrao', (
    tester,
  ) async {
    await tester.runAsync(prepararBanco);
    final vm = CategoriasViewModel(repo: app.repo);
    await tester.pumpWidget(
      MaterialApp(home: CategoriasPage(viewModel: vm)),
    );
    await esperar(tester);

    Future<PopupMenuButton<String>> menuDa(String nome) async {
      final tile = find.ancestor(
        of: find.text(nome),
        matching: find.byType(ListTile),
      );
      return tester.widget<PopupMenuButton<String>>(
        find.descendant(
          of: tile,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
    }

    final menuCarro = await menuDa('Carro');
    expect(menuCarro, isNotNull);
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Carro'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Excluir'), findsNothing);
    await tester.tap(find.text('Nova subcategoria'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Pneus',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await esperar(tester);
    expect(find.text('Pneus'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Pneus'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arquivar'));
    await esperar(tester);
    expect(vm.arquivadas.any((c) => c.nome == 'Pneus'), isTrue);

    await rolarAte(tester, find.text('Pneus'));
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Pneus'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reativar'));
    await esperar(tester);
    expect(vm.arquivadas.any((c) => c.nome == 'Pneus'), isFalse);
    expect(vm.pais.any((c) => c.nome == 'Carro'), isTrue);
    vm.dispose();
  });

  testWidgets('BackupPage mostra atraso/erro e confirma restauracao', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await prepararBanco();
      await app.repo.salvarPreferencia('backup_auto_pasta', 'uri://pasta');
      await app.repo.salvarPreferencia('backup_auto_nome', 'Drive');
      await app.repo.salvarPreferencia(
        'backup_auto_ultimo',
        DateTime.now().subtract(const Duration(days: 20)).toIso8601String(),
      );
      await app.repo.salvarPreferencia('backup_auto_erro', 'Sem permissão');
    });
    final backup = BackupServico(app.repo.db);
    final automatico = BackupAutomatico(
      app.repo,
      backup,
      _DestinoFalso(),
    );
    var alteracoes = 0;
    final vm = BackupViewModel(
      backup: backup,
      automatico: automatico,
      aoAlterarDados: () => alteracoes++,
      disponivel: true,
      agendar: (_) async {},
      agora: () => DateTime(2026, 12, 31),
    );
    final json = await tester.runAsync(() => backup.exportar());
    await tester.pumpWidget(
      MaterialApp(
        home: BackupPage(
          viewModel: vm,
          lerBackup: () async => utf8.encode(json!),
        ),
      ),
    );
    await esperar(tester);

    expect(find.textContaining('Backup atrasado'), findsOneWidget);
    expect(find.textContaining('Último erro: Sem permissão'), findsOneWidget);

    await rolarAte(tester, find.text('Escolher arquivo'));
    await tester.tap(find.text('Escolher arquivo'));
    await esperar(tester);
    expect(find.text('Restaurar backup'), findsWidgets);
    await tester.tap(find.text('Restaurar'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(alteracoes, 1);
    expect(find.text('Backup restaurado com sucesso.'), findsOneWidget);
    vm.dispose();
  });
}
