import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/recorrencias_fixas.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(Database, Repositorio)> _abrirBanco() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 6,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Teste');
      },
    ),
  );
  return (db, Repositorio(db));
}

Future<Map<String, int>> _fotografia(Database db) async {
  Future<int> contar(String tabela) async {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $tabela');
    return r.first['n'] as int;
  }

  final mudancas = await db.rawQuery('SELECT total_changes() AS n');
  return {
    'lancamentos': await contar('lancamentos'),
    'recorrencias_excluidas': await contar('recorrencias_excluidas'),
    'cartoes': await contar('cartoes'),
    'total_changes': mudancas.first['n'] as int,
  };
}

String _chave(Lancamento l) => [
  l.descricao,
  l.valor,
  formatarDataIso(l.data),
  l.fatura == null ? '' : formatarDataIso(l.fatura!),
  l.tipo.valor,
  l.contaId,
  l.cartaoId,
  l.categoriaId,
  l.observacao,
  l.confirmado,
  l.despesaFixa,
  l.serie,
].join('|');

Future<List<Lancamento>> _fixosPorId(
  Database db, {
  Set<int> ignorarIds = const {},
}) async {
  final r = await db.query(
    'lancamentos',
    where: 'despesa_fixa = 1',
    orderBy: 'id',
  );
  return r
      .map(Lancamento.deMapa)
      .where((l) => !ignorarIds.contains(l.id))
      .toList();
}

Future<List<Lancamento>> _fixosNaFaixa(
  Database db,
  DateTime de,
  DateTime ate,
) async {
  final todos = await _fixosPorId(db);
  return todos
      .where(
        (l) =>
            !l.dataEfetiva.isBefore(de) && l.dataEfetiva.isBefore(ate),
      )
      .toList();
}

Future<void> _criarFixo(
  Repositorio repo, {
  required DateTime data,
  String descricao = 'Internet',
  int valor = 10000,
  int? contaId,
  int? cartaoId,
  bool confirmado = true,
}) => repo.salvarLancamento(
  Lancamento(
    descricao: descricao,
    valor: valor,
    data: data,
    contaId: cartaoId == null ? contaId : null,
    cartaoId: cartaoId,
    despesaFixa: true,
    confirmado: confirmado,
  ),
);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('projecao futura e somente leitura e igual a materializacao', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    final conta = (await repo.listarContas()).first;
    await _criarFixo(repo, data: DateTime(2024, 1, 31), contaId: conta.id);

    final de = DateTime(2026, 1, 1);
    final ate = DateTime(2027, 2, 1);
    final antes = await _fotografia(db);
    final projetadas = await ocorrenciasFixasProjetadas(db, de, ate);
    expect(await _fotografia(db), antes);

    expect(projetadas, hasLength(13));
    expect(projetadas.first.data, DateTime(2026, 1, 31));
    expect(projetadas[1].data, DateTime(2026, 2, 28));
    expect(projetadas.last.data, DateTime(2027, 1, 31));
    expect(projetadas.every((l) => l.confirmado == false), isTrue);
    expect(projetadas.every((l) => l.despesaFixa), isTrue);

    final idsAntes = (await _fixosPorId(db)).map((l) => l.id!).toSet();
    await repo.garantirRecorrenciasFixasNoMes(2027, 1);
    final inseridas = await _fixosPorId(db, ignorarIds: idsAntes);

    expect(inseridas.map(_chave).toList(), projetadas.map(_chave).toList());
    expect(await _fixosNaFaixa(db, de, ate), hasLength(13));
  });

  test('exclusao pontual nao e projetada nem recriada', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    final conta = (await repo.listarContas()).first;
    await _criarFixo(repo, data: DateTime(2026, 1, 5), contaId: conta.id);
    final todos = await _fixosPorId(db);
    final fevereiro = todos.firstWhere(
      (l) => l.data.year == 2026 && l.data.month == 2,
    );
    await repo.excluirLancamento(fevereiro.id!);

    final de = DateTime(2026, 1, 1);
    final ate = DateTime(2028, 2, 1);
    final projetadas = await ocorrenciasFixasProjetadas(db, de, ate);
    expect(
      projetadas.where((l) => l.data.year == 2026 && l.data.month == 2),
      isEmpty,
    );
    expect(projetadas, hasLength(1));
    expect(projetadas.single.data, DateTime(2028, 1, 5));

    final idsAntes = (await _fixosPorId(db)).map((l) => l.id!).toSet();
    await repo.garantirRecorrenciasFixasNoMes(2028, 1);
    final inseridas = await _fixosPorId(db, ignorarIds: idsAntes);
    expect(inseridas.map(_chave).toList(), projetadas.map(_chave).toList());
  });

  test('serie encerrada nao projeta nem materializa meses seguintes', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    final conta = (await repo.listarContas()).first;
    await _criarFixo(repo, data: DateTime(2024, 1, 5), contaId: conta.id);
    final todos = await _fixosPorId(db);
    final junho2025 = todos.firstWhere(
      (l) => l.data.year == 2025 && l.data.month == 6,
    );
    await repo.excluirLancamento(junho2025.id!, proximos: true);

    final projetadas = await ocorrenciasFixasProjetadas(
      db,
      DateTime(2025, 6, 1),
      DateTime(2027, 3, 1),
    );
    expect(projetadas, isEmpty);

    final antes = await _fotografia(db);
    await repo.garantirRecorrenciasFixasNoMes(2027, 1);
    expect((await _fotografia(db))['lancamentos'], antes['lancamentos']);
  });

  test('valor editado apenas este nao muda a projecao dos proximos', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    final conta = (await repo.listarContas()).first;
    await _criarFixo(repo, data: DateTime(2026, 1, 5), contaId: conta.id);
    final todos = await _fixosPorId(db);
    await repo.salvarLancamento(todos.last.copiar()..valor = 13000);

    final de = DateTime(2028, 1, 1);
    final ate = DateTime(2028, 3, 1);
    final projetadas = await ocorrenciasFixasProjetadas(db, de, ate);
    expect(projetadas.map((l) => l.valor), [10000, 10000]);
    expect(projetadas.map((l) => l.data), [
      DateTime(2028, 1, 5),
      DateTime(2028, 2, 5),
    ]);

    final idsAntes = (await _fixosPorId(db)).map((l) => l.id!).toSet();
    await repo.garantirRecorrenciasFixasNoMes(2028, 2);
    final inseridas = await _fixosPorId(db, ignorarIds: idsAntes);
    expect(inseridas.map(_chave).toList(), projetadas.map(_chave).toList());
  });

  test('fixo em cartao com fechamento projeta pela fatura', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    await repo.salvarCartao(
      Cartao(nome: 'Cartao', diaFechamento: 30, diaVencimento: 10),
    );
    final cartao = (await repo.listarCartoes()).single;
    await _criarFixo(
      repo,
      data: DateTime(2024, 1, 15),
      cartaoId: cartao.id,
    );

    final de = DateTime(2026, 2, 1);
    final ate = DateTime(2027, 3, 1);
    final projetadas = await ocorrenciasFixasProjetadas(db, de, ate);
    expect(projetadas, hasLength(13));
    expect(projetadas.first.data, DateTime(2026, 1, 15));
    expect(projetadas.first.fatura, DateTime(2026, 2, 10));
    expect(projetadas.last.data, DateTime(2027, 1, 15));
    expect(projetadas.last.fatura, DateTime(2027, 2, 10));

    final idsAntes = (await _fixosPorId(db)).map((l) => l.id!).toSet();
    await repo.garantirRecorrenciasFixasNoMes(2027, 1);
    final inseridas = await _fixosPorId(db, ignorarIds: idsAntes);
    expect(inseridas.map(_chave).toList(), projetadas.map(_chave).toList());
  });

  test('fixo em cartao sem fechamento projeta pela data da compra', () async {
    final (db, repo) = await _abrirBanco();
    addTearDown(db.close);
    await repo.salvarCartao(Cartao(nome: 'Sem ciclo'));
    final cartao = (await repo.listarCartoes()).single;
    await _criarFixo(
      repo,
      data: DateTime(2024, 1, 15),
      cartaoId: cartao.id,
    );

    final de = DateTime(2026, 1, 1);
    final ate = DateTime(2027, 2, 1);
    final projetadas = await ocorrenciasFixasProjetadas(db, de, ate);
    expect(projetadas, hasLength(13));
    expect(projetadas.first.data, DateTime(2026, 1, 15));
    expect(projetadas.first.fatura, isNull);
    expect(projetadas.last.data, DateTime(2027, 1, 15));

    final idsAntes = (await _fixosPorId(db)).map((l) => l.id!).toSet();
    await repo.garantirRecorrenciasFixasNoMes(2027, 1);
    final inseridas = await _fixosPorId(db, ignorarIds: idsAntes);
    expect(inseridas.map(_chave).toList(), projetadas.map(_chave).toList());
  });
}
