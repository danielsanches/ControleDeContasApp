import 'package:contas_simples/data/backup.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repositorio> novoRepo() async {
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
  return Repositorio(db);
}

void main() {
  sqfliteFfiInit();

  group('faturaDe', () {
    final ouro = Cartao(nome: 'Ouro', diaFechamento: 30, diaVencimento: 10);
    final meio = Cartao(nome: 'Meio', diaFechamento: 5, diaVencimento: 15);

    test('vence no mes seguinte quando o vencimento e antes do fechamento', () {
      expect(faturaDe(ouro, DateTime(2026, 10, 5)), DateTime(2026, 11, 10));
      expect(faturaDe(ouro, DateTime(2026, 10, 30)), DateTime(2026, 11, 10));
      // Depois do fechamento entra na fatura seguinte.
      expect(faturaDe(ouro, DateTime(2026, 10, 31)), DateTime(2026, 12, 10));
    });

    test('vence no mesmo mes do fechamento quando o vencimento e depois', () {
      expect(faturaDe(meio, DateTime(2026, 3, 3)), DateTime(2026, 3, 15));
      expect(faturaDe(meio, DateTime(2026, 3, 10)), DateTime(2026, 4, 15));
    });

    test('virada de ano e dia inexistente no mes', () {
      final c = Cartao(nome: 'C', diaFechamento: 15, diaVencimento: 25);
      expect(faturaDe(c, DateTime(2026, 12, 20)), DateTime(2027, 1, 25));
      final d = Cartao(nome: 'D', diaFechamento: 20, diaVencimento: 31);
      expect(faturaDe(d, DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
    });

    test('sem fechamento e vencimento nao ha fatura', () {
      expect(faturaDe(Cartao(nome: 'X'), DateTime(2026, 1, 1)), isNull);
      expect(
        faturaDe(Cartao(nome: 'Y', diaFechamento: 10), DateTime(2026, 1, 1)),
        isNull,
      );
    });

    test('fechamentoDaFatura volta ao fechamento certo', () {
      expect(
        fechamentoDaFatura(ouro, DateTime(2026, 11, 10)),
        DateTime(2026, 10, 30),
      );
      expect(
        fechamentoDaFatura(meio, DateTime(2026, 4, 15)),
        DateTime(2026, 4, 5),
      );
    });

    test('faturaDeslocada preserva o dia de vencimento apos meses curtos', () {
      final fim = Cartao(nome: 'Fim', diaFechamento: 20, diaVencimento: 31);
      final base = faturaDe(fim, DateTime(2026, 1, 10))!;
      expect(base, DateTime(2026, 1, 31));
      expect(faturaDeslocada(fim, base, 1), DateTime(2026, 2, 28));
      expect(faturaDeslocada(fim, base, 2), DateTime(2026, 3, 31));
      expect(faturaDeslocada(fim, base, 3), DateTime(2026, 4, 30));
    });
  });

  group('totais pela fatura', () {
    late Repositorio repo;
    late Cartao bb;
    late Conta conta;

    setUp(() async {
      repo = await novoRepo();
      conta = (await repo.listarContas()).first;
      await repo.salvarCartao(
        Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
      );
      bb = (await repo.listarCartoes()).first;
    });

    Future<void> compra(String d, int v, DateTime data, {bool ok = false}) =>
        repo.salvarLancamento(
          Lancamento(
            descricao: d,
            valor: v,
            data: data,
            cartaoId: bb.id,
            confirmado: ok,
          ),
        );

    test('compra de cartao conta no mes da fatura, nao no da compra', () async {
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Luz',
          valor: 3000,
          data: DateTime(2026, 10, 20),
          contaId: conta.id,
        ),
      );
      await compra('A', 10000, DateTime(2026, 10, 15)); // fatura nov
      await compra('B', 5000, DateTime(2026, 10, 31)); // fatura dez

      expect((await repo.totaisMes(2026, 10)).$2, 3000); // so a conta
      expect((await repo.totaisMes(2026, 11)).$2, 10000);
      expect((await repo.totaisMes(2026, 12)).$2, 5000);

      final nov = await repo.listarLancamentos(2026, 11, null);
      expect(nov.itens.map((i) => i.lancamento.descricao), ['A']);
      // Saldo anterior realizado soma so pagos ate novembro; previsto inclui abertos.
      final dez = await repo.listarLancamentos(2026, 12, null);
      expect(dez.resumo.saldoAnterior, -3000);
      expect(dez.resumo.saldoAnteriorPrevisto, -(3000 + 10000));
    });

    test('pagar fatura usa o mes da fatura', () async {
      await compra('A', 10000, DateTime(2026, 10, 15)); // fatura nov
      await compra('B', 5000, DateTime(2026, 10, 31)); // fatura dez
      final ids = await repo.pagarFaturaDoMes(bb.id!, 2026, 11);
      expect(ids, hasLength(1));
      final l = await repo.db.query('lancamentos', where: "descricao = 'B'");
      expect(l.first['confirmado'], 0); // fatura de dezembro segue aberta
    });

    test('editar mantem a fatura; mudar a data recalcula', () async {
      await compra('A', 10000, DateTime(2026, 10, 15));
      var l = Lancamento.deMapa((await repo.db.query('lancamentos')).first);
      expect(l.fatura, DateTime(2026, 11, 10));

      // Cartao reconfigurado depois: editar so a descricao nao muda a fatura.
      await repo.salvarCartao(
        Cartao(id: bb.id, nome: 'BB', diaFechamento: 1, diaVencimento: 20),
      );
      l.descricao = 'A editada';
      await repo.salvarLancamento(l);
      l = Lancamento.deMapa((await repo.db.query('lancamentos')).first);
      expect(l.fatura, DateTime(2026, 11, 10));

      // Mudar a data recalcula com a configuracao atual (fecha 1, vence 20).
      l.data = DateTime(2026, 10, 10);
      await repo.salvarLancamento(l);
      l = Lancamento.deMapa((await repo.db.query('lancamentos')).first);
      expect(l.fatura, DateTime(2026, 11, 20));
    });

    test('despesa fixa no cartao nao gera duplicatas ao navegar', () async {
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Streaming',
          valor: 4000,
          data: DateTime(2026, 10, 15),
          cartaoId: bb.id,
          despesaFixa: true,
        ),
      );
      // Alem dos 24 meses criados: a recorrencia completa um unico item.
      for (var i = 0; i < 3; i++) {
        await repo.listarLancamentos(2029, 6, null);
      }
      final total = await repo.totaisMes(2029, 6);
      expect(total.$2, 4000); // exatamente um item no mes, sem repeticao
    });

    test('compra parcelada no dia 31 com fechamento 30 cai uma vez por fatura', () async {
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Notebook',
          valor: 60000,
          data: DateTime(2026, 1, 31),
          cartaoId: bb.id,
          parcelas: 6,
        ),
      );
      final linhas = (await repo.db.query(
        'lancamentos',
        orderBy: 'parcela',
      )).map(Lancamento.deMapa).toList();
      expect(linhas.map((l) => l.fatura), [
        DateTime(2026, 3, 10),
        DateTime(2026, 4, 10),
        DateTime(2026, 5, 10),
        DateTime(2026, 6, 10),
        DateTime(2026, 7, 10),
        DateTime(2026, 8, 10),
      ]);
    });

    test('fixo no dia 31 com fechamento 30 nao colide nem cria extras ao navegar', () async {
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Streaming',
          valor: 5000,
          data: DateTime(2026, 1, 31),
          cartaoId: bb.id,
          despesaFixa: true,
        ),
      );
      for (var mes = 1; mes <= 12; mes++) {
        await repo.listarLancamentos(2026, mes, null);
      }
      final linhas = (await repo.db.query(
        'lancamentos',
        orderBy: 'fatura',
      )).map(Lancamento.deMapa).toList();
      expect(linhas, hasLength(24));
      expect(linhas.map((l) => l.fatura).toSet(), hasLength(24));
    });

    test('editar data para dia 31 com proximos: true mantem uma ocorrencia por fatura', () async {
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Plano',
          valor: 8000,
          data: DateTime(2026, 1, 10),
          cartaoId: bb.id,
          despesaFixa: true,
        ),
      );
      final todos = (await repo.db.query(
        'lancamentos',
        orderBy: 'data',
      )).map(Lancamento.deMapa).toList();
      await repo.salvarLancamento(
        todos.first.copiar()..data = DateTime(2026, 1, 31),
        proximos: true,
      );
      final depois = (await repo.db.query(
        'lancamentos',
        orderBy: 'fatura',
      )).map(Lancamento.deMapa).toList();
      expect(depois, hasLength(24));
      expect(depois.map((l) => l.fatura).toSet(), hasLength(24));
      expect(depois.first.fatura, DateTime(2026, 3, 10));
      expect(depois[1].fatura, DateTime(2026, 4, 10));
    });

    test('cartao sem fechamento/vencimento segue pela data da compra', () async {
      await repo.salvarCartao(Cartao(nome: 'Simples'));
      final s = (await repo.listarCartoes()).firstWhere(
        (c) => c.nome == 'Simples',
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'S',
          valor: 7000,
          data: DateTime(2026, 10, 15),
          cartaoId: s.id,
        ),
      );
      expect((await repo.totaisMes(2026, 10)).$2, 7000);
      final l = await repo.db.query('lancamentos');
      expect(l.first['fatura'], isNull);
    });
  });

  test('backup preserva a fatura e os dias do cartao', () async {
    final repo = await novoRepo();
    await repo.salvarCartao(
      Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
    );
    final bb = (await repo.listarCartoes()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'A',
        valor: 10000,
        data: DateTime(2026, 10, 15),
        cartaoId: bb.id,
      ),
    );
    final backup = BackupServico(repo.db);
    final json = await backup.exportar();
    expect(json, contains('"fatura": "2026-11-10"'));
    expect(json, contains('"diaFechamento": 30'));

    await backup.restaurar(json);
    final c = (await repo.listarCartoes()).first;
    expect([c.diaFechamento, c.diaVencimento], [30, 10]);
    final l = Lancamento.deMapa((await repo.db.query('lancamentos')).first);
    expect(l.fatura, DateTime(2026, 11, 10));
  });

  test('migracao v4 acrescenta as colunas sem perder dados', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false, version: 1),
    );
    await db.execute('CREATE TABLE cartoes (id INTEGER PRIMARY KEY, nome TEXT)');
    await db.execute(
      'CREATE TABLE lancamentos (id INTEGER PRIMARY KEY, descricao TEXT, '
      'tipo INTEGER, data TEXT, conta_id INTEGER, cartao_id INTEGER, '
      'categoria_id INTEGER, despesa_fixa INTEGER DEFAULT 0, parcelas INTEGER)',
    );
    await db.insert('cartoes', {'nome': 'BB'});
    await db.insert('lancamentos', {'descricao': 'A', 'tipo': 1});

    await Banco.migrar(db, 3);

    expect((await db.query('cartoes')).single['nome'], 'BB');
    await db.update('cartoes', {'dia_fechamento': 5, 'dia_vencimento': 15});
    await db.update('lancamentos', {'fatura': '2026-11-10'});
    expect((await db.query('lancamentos')).single['fatura'], '2026-11-10');
    await db.close();
  });
}
