import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/seguranca.dart';
import 'package:contas_simples/ui/bloqueio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repositorio> novoRepo() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 3,
      onCreate: (db, _) => Banco.criarEsquema(db),
    ),
  );
  return Repositorio(db);
}

void main() {
  sqfliteFfiInit();

  late Repositorio repo;
  var biometriaOk = true;
  var aparelhoSuportado = true;
  var pedidos = 0;

  Seguranca criar({Duration carencia = const Duration(seconds: 15)}) => Seguranca(
        repo,
        autenticador: (_) async {
          pedidos++;
          return biometriaOk;
        },
        suportado: () async => aparelhoSuportado,
        tempoDeCarencia: carencia,
        plataformaSuportada: true,
      );

  setUp(() async {
    repo = await novoRepo();
    biometriaOk = true;
    aparelhoSuportado = true;
    pedidos = 0;
  });

  test('sem preferencia salva o app nao bloqueia', () async {
    final s = criar();
    await s.carregar();
    expect(s.ativo, isFalse);
    expect(s.bloqueado, isFalse);
  });

  test('ativar grava a preferencia e o app abre bloqueado na proxima vez', () async {
    final s = criar();
    await s.carregar();
    expect(await s.ativar(), isNull);
    expect(s.ativo, isTrue);
    expect(s.bloqueado, isFalse);

    final reaberto = criar();
    await reaberto.carregar();
    expect(reaberto.ativo, isTrue);
    expect(reaberto.bloqueado, isTrue);
  });

  test('ativar falha sem suporte do aparelho ou sem confirmar a biometria', () async {
    aparelhoSuportado = false;
    final s = criar();
    expect(await s.ativar(), contains('não tem biometria'));
    expect(s.ativo, isFalse);

    aparelhoSuportado = true;
    biometriaOk = false;
    expect(await s.ativar(), isNotNull);
    expect(s.ativo, isFalse);
    expect(await repo.obterPreferencia('biometria'), isNull);
  });

  test('desbloquear so libera quando a biometria confirma', () async {
    final s = criar();
    await s.ativar();
    final reaberto = criar();
    await reaberto.carregar();

    biometriaOk = false;
    expect(await reaberto.desbloquear(), isFalse);
    expect(reaberto.bloqueado, isTrue);

    biometriaOk = true;
    expect(await reaberto.desbloquear(), isTrue);
    expect(reaberto.bloqueado, isFalse);
  });

  test('desativar exige a biometria', () async {
    final s = criar();
    await s.ativar();

    biometriaOk = false;
    expect(await s.desativar(), isNotNull);
    expect(s.ativo, isTrue);

    biometriaOk = true;
    expect(await s.desativar(), isNull);
    expect(s.ativo, isFalse);
    expect(await repo.obterPreferencia('biometria'), '0');
  });

  test('volta rapida do segundo plano nao bloqueia; demorada bloqueia', () async {
    final s = criar(carencia: const Duration(milliseconds: 60));
    await s.ativar();

    s.aoIrParaSegundoPlano();
    s.aoVoltar();
    expect(s.bloqueado, isFalse);

    s.aoIrParaSegundoPlano();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    s.aoVoltar();
    expect(s.bloqueado, isTrue);
  });

  test('desligado, nunca bloqueia ao voltar', () async {
    final s = criar(carencia: Duration.zero);
    s.aoIrParaSegundoPlano();
    s.aoVoltar();
    expect(s.bloqueado, isFalse);
  });

  test('na web (plataforma sem suporte) a opcao e recusada e nao bloqueia', () async {
    await repo.salvarPreferencia('biometria', '1');
    final s = Seguranca(repo, plataformaSuportada: false);
    await s.carregar();
    expect(s.ativo, isFalse);
    expect(s.bloqueado, isFalse);
    expect(await s.ativar(), isNotNull);
  });

  testWidgets('tela de bloqueio cobre o app ate a biometria confirmar', (tester) async {
    final s = criar();
    await tester.runAsync(() async {
      await s.ativar();
    });
    final reaberto = criar();
    await tester.runAsync(() async => reaberto.carregar());

    biometriaOk = false; // o pedido automatico ao abrir e recusado
    await tester.pumpWidget(MaterialApp(
      home: BloqueioBiometrico(
        seguranca: reaberto,
        child: const Scaffold(body: Text('DADOS SECRETOS')),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    expect(find.text('Bloqueado'), findsOneWidget);
    expect(find.text('DADOS SECRETOS'), findsNothing); // Offstage esconde

    biometriaOk = true;
    await tester.runAsync(() async {
      await tester.tap(find.text('Desbloquear'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text('Bloqueado'), findsNothing);
    expect(find.text('DADOS SECRETOS'), findsOneWidget);
    expect(pedidos, greaterThanOrEqualTo(3));
  });

  testWidgets('oculta dados no app switcher antes do resumed sem pedir biometria', (
    tester,
  ) async {
    final s = criar(carencia: const Duration(seconds: 15));
    await tester.runAsync(() async {
      await s.ativar();
    });
    final pedidosAntes = pedidos;
    await tester.pumpWidget(
      MaterialApp(
        home: BloqueioBiometrico(
          seguranca: s,
          child: const Scaffold(body: Text('DADOS SECRETOS')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('DADOS SECRETOS'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('DADOS SECRETOS'), findsNothing);
    expect(find.text('Bloqueado'), findsNothing);
    expect(pedidos, pedidosAntes);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('DADOS SECRETOS'), findsNothing);
    expect(pedidos, pedidosAntes);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('DADOS SECRETOS'), findsOneWidget);
    expect(find.text('Bloqueado'), findsNothing);
    expect(pedidos, pedidosAntes);
  });
}
