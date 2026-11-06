import 'package:contas_simples/app.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> preparar() async {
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
}

Future<List<Lancamento>> todos() async => (await app.repo.db.query(
  'lancamentos',
  orderBy: 'data',
)).map(Lancamento.deMapa).toList();

void main() {
  sqfliteFfiInit();

  test('fixo: "este e os proximos" altera valor so dos seguintes', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Poupanca',
        valor: 10000,
        data: DateTime(2026, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );
    var l = await todos();
    final terceiro = l[2];
    expect(await app.repo.temOcorrenciasPosteriores(terceiro.id!), isTrue);
    expect(await app.repo.temOcorrenciasPosteriores(l.last.id!), isFalse);

    await app.repo.salvarLancamento(
      terceiro.copiar()..valor = 12000,
      proximos: true,
    );
    l = await todos();
    expect(l[0].valor, 10000);
    expect(l[1].valor, 10000);
    expect(l[2].valor, 12000);
    expect(l.last.valor, 12000);
    expect(l.length, 24);
  });

  test('fixo: "apenas este" nao mexe nos outros', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Poupanca',
        valor: 10000,
        data: DateTime(2026, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );
    final l = await todos();
    await app.repo.salvarLancamento(l[1].copiar()..valor = 5);
    final depois = await todos();
    expect(depois.where((x) => x.valor == 5).length, 1);
  });

  test('fixo com valor alterado "apenas este" continua na serie', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Luz',
        valor: 10000,
        data: DateTime(2026, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );
    var l = await todos();
    await app.repo.salvarLancamento(l[1].copiar()..valor = 13000);
    // Editar de novo o mesmo mes ainda oferece "este e os proximos".
    expect(await app.repo.temOcorrenciasPosteriores(l[1].id!), isTrue);

    // E visitar um mes ja gerado nao duplica o item de valor diferente.
    await app.repo.garantirRecorrenciasFixasNoMes(2026, 3);
    l = await todos();
    expect(l.length, 24);
  });

  test('parcelado: muda categoria e descricao base, mantem numeracao e valor', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    final cats = await app.repo.listarCategorias(TipoCategoria.despesa);
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Notebook',
        valor: 30000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        categoriaId: cats.first.id,
        parcelas: 3,
      ),
    );
    var l = await todos();
    expect(l.map((x) => x.descricao).toSet(), {'Notebook'});
    expect(l.map((x) => x.descricaoExibicao), [
      'Notebook (1/3)',
      'Notebook (2/3)',
      'Notebook (3/3)',
    ]);
    final nova = cats.last;
    await app.repo.salvarLancamento(
      l[1].copiar()
        ..descricao = 'Laptop'
        ..categoriaId = nova.id,
      proximos: true,
    );
    l = await todos();
    expect(l.map((x) => x.descricaoExibicao), [
      'Notebook (1/3)',
      'Laptop (2/3)',
      'Laptop (3/3)',
    ]);
    expect(l[0].categoriaId, cats.first.id);
    expect(l[2].categoriaId, nova.id);
    expect(l.map((x) => x.valor), [10000, 10000, 10000]);
  });

  Future<void> criarFixo({bool pago = true}) async {
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Internet',
        valor: 10000,
        data: DateTime(2026, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
        confirmado: pago,
      ),
    );
  }

  Future<int> noMes(int ano, int mes) async {
    await app.repo.garantirRecorrenciasFixasNoMes(ano, mes);
    return (await todos())
        .where((l) => l.data.year == ano && l.data.month == mes)
        .length;
  }

  test('"este e os proximos" leva so os campos alterados', () async {
    await preparar();
    await criarFixo(pago: false);
    var l = await todos();
    // Abril tem valor proprio.
    await app.repo.salvarLancamento(l[3].copiar()..valor = 15000);
    final cats = await app.repo.listarCategorias(TipoCategoria.despesa);
    // Em fevereiro: muda categoria, pago e o dia; valor fica igual.
    l = await todos();
    await app.repo.salvarLancamento(
      l[1].copiar()
        ..categoriaId = cats.first.id
        ..confirmado = true
        ..data = DateTime(2026, 2, 20),
      proximos: true,
    );
    l = await todos();
    expect(l[0].categoriaId, isNull);
    expect(l.skip(1).every((x) => x.categoriaId == cats.first.id), isTrue);
    // "Pago" so vale para o lancamento editado.
    expect(l[1].confirmado, isTrue);
    expect(l.where((x) => x.confirmado).length, 1);
    expect(l[0].data, DateTime(2026, 1, 5));
    expect(l[2].data, DateTime(2026, 3, 20));
    expect(l[3].data, DateTime(2026, 4, 20));
    expect(l[3].valor, 15000); // nao foi alterado, mantem o proprio
    expect(l[4].valor, 10000);
  });

  test('parcelado: valor alterado vai para as seguintes', () async {
    await preparar();
    final conta = (await app.repo.listarContas()).first;
    await app.repo.salvarLancamento(
      Lancamento(
        descricao: 'Curso',
        valor: 30000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 3,
      ),
    );
    final l = await todos();
    await app.repo.salvarLancamento(l[1].copiar()..valor = 12000, proximos: true);
    expect((await todos()).map((x) => x.valor), [10000, 12000, 12000]);
  });

  test('desligar "fixa" com "este e os proximos" encerra a serie', () async {
    await preparar();
    await criarFixo();
    final l = await todos();
    await app.repo.salvarLancamento(
      l[2].copiar()..despesaFixa = false,
      proximos: true,
    );
    final depois = await todos();
    expect(depois.length, 3);
    expect(depois[2].despesaFixa, isFalse);
    expect(depois[2].serie, isNull);
    expect(await noMes(2026, 3), 1); // o proprio item, agora avulso
    expect(await noMes(2026, 5), 0);
    expect(await noMes(2028, 6), 0);
  });

  test('"apenas este" mudando o mes nao recria o mes de origem', () async {
    await preparar();
    await criarFixo();
    final l = await todos();
    await app.repo.salvarLancamento(
      l[2].copiar()..data = DateTime(2026, 4, 1), // marco -> abril
    );
    expect(await noMes(2026, 3), 0);
    expect(await noMes(2026, 4), 2);
  });
}
