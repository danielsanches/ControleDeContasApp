import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/backup.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> preparar() async {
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

Future<List<Lancamento>> todos() async => (await app.repo.db.query(
  'lancamentos',
  orderBy: 'data',
)).map(Lancamento.deMapa).toList();

Future<void> criarFixo() async {
  final conta = (await app.repo.listarContas()).first;
  await app.repo.salvarLancamento(
    Lancamento(
      descricao: 'Academia',
      valor: 10000,
      data: DateTime(2026, 1, 5),
      contaId: conta.id,
      despesaFixa: true,
    ),
  );
}

/// Quantos lançamentos há no mês, depois de o app garantir os fixos dele.
Future<int> noMes(int ano, int mes) async {
  await app.repo.garantirRecorrenciasFixasNoMes(ano, mes);
  return (await todos())
      .where((l) => l.data.year == ano && l.data.month == mes)
      .length;
}

void main() {
  sqfliteFfiInit();

  test('fixo: "apenas este" exclui o mes e ele nao volta', () async {
    await preparar();
    await criarFixo();
    final l = await todos();
    await app.repo.excluirLancamento(l[2].id!); // marco
    expect((await todos()).length, 23);
    expect(await noMes(2026, 3), 0);
    expect(await noMes(2026, 4), 1);
  });

  test('fixo: "este e os proximos" encerra a serie', () async {
    await preparar();
    await criarFixo();
    final l = await todos();
    await app.repo.excluirLancamento(l[2].id!, proximos: true);
    expect((await todos()).map((x) => x.data.month), [1, 2]);
    expect(await noMes(2026, 3), 0);
    expect(await noMes(2026, 6), 0);
    expect(await noMes(2028, 2), 0); // alem dos 24 meses gerados
    expect(await noMes(2026, 2), 1);
  });

  test('parcelado: "este e os proximos" exclui as parcelas seguintes', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'TV',
        valor: 40000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 4,
      ),
    );
    final l = await todos();
    await app.repo.excluirLancamento(l[1].id!, proximos: true);
    expect((await todos()).map((x) => x.descricaoExibicao), ['TV (1/4)']);
  });

  test('exclusao segue a serie apos editar "este e os proximos"', () async {
    await preparar();
    await criarFixo();
    var l = await todos();
    await app.repo.excluirLancamento(l[5].id!); // junho
    l = await todos();
    // Muda a descricao a partir de marco.
    await app.repo.salvarLancamento(
      l[2].copiar()..descricao = 'Natacao',
      proximos: true,
    );
    expect(await noMes(2026, 6), 0); // junho continua excluido
    expect(await noMes(2026, 7), 1); // sem duplicar a serie antiga
  });

  test('backup leva os meses excluidos', () async {
    await preparar();
    await criarFixo();
    final l = await todos();
    await app.repo.excluirLancamento(l[2].id!);
    final json = await BackupServico(app.repo.db).exportar();
    await BackupServico(app.repo.db).restaurar(json);
    expect(await noMes(2026, 3), 0);
  });

  test('migracao v5: tira "(n/total)" da descricao e agrupa em series', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    // Tabela como na v4 (sem parcela/serie).
    await db.execute('''
      CREATE TABLE lancamentos (
        id INTEGER PRIMARY KEY AUTOINCREMENT, descricao TEXT NOT NULL,
        valor INTEGER NOT NULL, data TEXT NOT NULL, tipo INTEGER NOT NULL,
        conta_id INTEGER, cartao_id INTEGER, categoria_id INTEGER,
        observacao TEXT, confirmado INTEGER NOT NULL DEFAULT 1,
        despesa_fixa INTEGER NOT NULL DEFAULT 0, parcelas INTEGER, fatura TEXT
      )''');
    Future<void> lanc(String d, String data, {int? parcelas, bool fixa = false}) =>
        db.insert('lancamentos', {
          'descricao': d,
          'valor': 100,
          'data': data,
          'tipo': 1,
          'conta_id': 1,
          'despesa_fixa': fixa ? 1 : 0,
          'parcelas': parcelas,
        });
    // Duas compras "Uber" em 2x, iniciadas em meses diferentes.
    await lanc('Uber (1/2)', '2026-01-10', parcelas: 2);
    await lanc('Uber (2/2)', '2026-02-10', parcelas: 2);
    await lanc('Uber (1/2)', '2026-02-20', parcelas: 2);
    await lanc('Uber (2/2)', '2026-03-20', parcelas: 2);
    await lanc('Aluguel', '2026-01-05', fixa: true);
    await lanc('Aluguel', '2026-02-05', fixa: true);
    await lanc('Sem sufixo', '2026-01-01', parcelas: 3); // fica avulsa
    await lanc('Mercado', '2026-01-02');

    await Banco.migrar(db, 4); // só o passo v5
    final l = (await db.query('lancamentos', orderBy: 'id'))
        .map(Lancamento.deMapa)
        .toList();
    expect(l.map((x) => x.descricao).take(4).toSet(), {'Uber'});
    expect(l.map((x) => x.parcela).take(4), [1, 2, 1, 2]);
    expect(l[0].serie, l[1].serie);
    expect(l[2].serie, l[3].serie);
    expect(l[0].serie, isNot(l[2].serie));
    expect(l[4].serie, l[5].serie);
    expect(l[4].serie, isNot(l[0].serie));
    expect(l[6].serie, isNull);
    expect(l[6].descricao, 'Sem sufixo');
    expect(l[7].serie, isNull);
    await db.close();
  });

  test('parcelas mostram o numero fora da descricao', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Teste',
        valor: 22236,
        data: DateTime(2026, 11, 6),
        contaId: conta.id,
        parcelas: 12,
      ),
    );
    final l = await todos();
    expect(l[1].descricao, 'Teste');
    expect(l[1].numeroParcela, '2/12');
    expect(l[1].descricaoExibicao, 'Teste (2/12)');
  });

  test('fixo: mudar descricao "apenas este" continua na serie', () async {
    await preparar();
    await criarFixo();
    var l = await todos();
    await app.repo.salvarLancamento(l[2].copiar()..descricao = 'Academia nova');
    expect(await app.repo.temOcorrenciasPosteriores(l[2].id!), isTrue);
    expect(await noMes(2026, 3), 1); // nao recria a antiga
    expect(await noMes(2026, 4), 1); // nem duplica pela nova
    // "este e os proximos" a partir de janeiro alcanca o mes editado.
    l = await todos();
    await app.repo.salvarLancamento(
      l[0].copiar()..descricao = 'Pilates',
      proximos: true,
    );
    expect((await todos()).map((x) => x.descricao).toSet(), {'Pilates'});
  });

  test('backup antigo com "(n/total)" e sem serie restaura em series', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Sofa',
        valor: 30000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 3,
      ),
    );
    final json = (await BackupServico(app.repo.db).exportar())
        .replaceAll(RegExp(r'"serie": \d+'), '"serie": null');
    expect(json, contains('Sofa (2/3)'));
    await BackupServico(app.repo.db).restaurar(json);
    final l = await todos();
    expect(l.map((x) => x.descricaoExibicao), [
      'Sofa (1/3)',
      'Sofa (2/3)',
      'Sofa (3/3)',
    ]);
    expect(l.map((x) => x.serie).toSet().length, 1);
    expect(await app.repo.temOcorrenciasPosteriores(l[0].id!), isTrue);
  });
}
