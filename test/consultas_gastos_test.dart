import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/consultas_gastos.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(Database, Repositorio, ConsultasGastos)> _abrirBanco() async {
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
  final repo = Repositorio(db);
  return (db, repo, ConsultasGastos(repo));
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
    'categorias': await contar('categorias'),
    'cartoes': await contar('cartoes'),
    'contas': await contar('contas'),
    'total_changes': mudancas.first['n'] as int,
  };
}

Future<T> _semEscrita<T>(
  Database db,
  Future<T> Function() acao,
) async {
  final antes = await _fotografia(db);
  final resultado = await acao();
  expect(await _fotografia(db), antes);
  return resultado;
}

Future<Categoria> _categoria(
  Repositorio repo,
  String nome, {
  TipoCategoria tipo = TipoCategoria.despesa,
  int? paiId,
}) async {
  await repo.salvarCategoria(
    Categoria(nome: nome, tipo: tipo, paiId: paiId),
  );
  final todas = await repo.listarTodasCategorias();
  return todas.lastWhere(
    (c) => c.nome == nome && c.tipo == tipo && c.paiId == paiId,
  );
}

Future<void> _add(
  Repositorio repo, {
  required String descricao,
  required int valor,
  required DateTime data,
  TipoLancamento tipo = TipoLancamento.despesa,
  int? contaId,
  int? cartaoId,
  int? categoriaId,
  bool despesaFixa = false,
  bool confirmado = true,
  int? parcelas,
}) => repo.salvarLancamento(
  Lancamento(
    descricao: descricao,
    valor: valor,
    data: data,
    tipo: tipo,
    contaId: cartaoId == null ? contaId : null,
    cartaoId: cartaoId,
    categoriaId: categoriaId,
    despesaFixa: despesaFixa,
    confirmado: confirmado,
    parcelas: parcelas,
  ),
);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('G1 gasto_categoria_periodo', () {
    test('soma principal + subcategorias, ignora receita e usa data efetiva', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final carro = (await repo.listarTodasCategorias()).firstWhere(
        (c) => c.nome == 'Carro',
      );
      final casa = (await repo.listarTodasCategorias()).firstWhere(
        (c) => c.nome == 'Casa',
      );
      final manutencao = await _categoria(
        repo,
        'Manutenção',
        paiId: carro.id,
      );
      await repo.salvarCartao(
        Cartao(nome: 'Cartao', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await repo.listarCartoes()).single;

      await _add(
        repo,
        descricao: 'Carro ago',
        valor: 10000,
        data: DateTime(2026, 8, 10),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Manutencao set',
        valor: 20000,
        data: DateTime(2026, 9, 5),
        contaId: conta.id,
        categoriaId: manutencao.id,
      );
      await _add(
        repo,
        descricao: 'Casa set',
        valor: 50000,
        data: DateTime(2026, 9, 6),
        contaId: conta.id,
        categoriaId: casa.id,
      );
      await _add(
        repo,
        descricao: 'Receita com categoria de despesa',
        valor: 30000,
        data: DateTime(2026, 10, 6),
        tipo: TipoLancamento.receita,
        contaId: conta.id,
        categoriaId: carro.id,
      );
      // Compra em julho no cartão fecha dia 30 e vence dia 10 -> fatura ago.
      await _add(
        repo,
        descricao: 'Carro cartao',
        valor: 5000,
        data: DateTime(2026, 7, 20),
        cartaoId: cartao.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Carro jan',
        valor: 7000,
        data: DateTime(2027, 1, 15),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Carro fev fora',
        valor: 9000,
        data: DateTime(2027, 2, 15),
        contaId: conta.id,
        categoriaId: carro.id,
      );

      final gasto = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: carro.id,
          mesInicial: DateTime(2026, 8, 1),
          mesFinal: DateTime(2027, 1, 1),
        ),
      );

      expect(gasto.nomeCategoria, 'Carro');
      expect(gasto.meses, hasLength(6));
      expect(gasto.meses.first.mes, DateTime(2026, 8, 1));
      expect(gasto.meses.last.mes, DateTime(2027, 1, 1));
      expect(gasto.meses.map((m) => m.valor), [
        15000,
        20000,
        0,
        0,
        0,
        7000,
      ]);
      expect(gasto.total, 42000);

      final soSub = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: manutencao.id,
          mesInicial: DateTime(2026, 8, 1),
          mesFinal: DateTime(2027, 1, 1),
        ),
      );
      expect(soSub.nomeCategoria, 'Manutenção');
      expect(soSub.meses.map((m) => m.valor), [0, 20000, 0, 0, 0, 0]);
      expect(soSub.total, 20000);

      final setembro = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: casa.id,
          mesInicial: DateTime(2026, 9, 1),
          mesFinal: DateTime(2026, 9, 1),
        ),
      );
      expect(setembro.meses, hasLength(1));
      expect(setembro.total, 50000);
    });

    test('categoria arquivada continua contando e sem categoria agrupa ausentes', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final lazer = await _categoria(repo, 'Lazer');
      await _add(
        repo,
        descricao: 'Cinema',
        valor: 12000,
        data: DateTime(2026, 11, 5),
        contaId: conta.id,
        categoriaId: lazer.id,
      );
      await repo.arquivarCategoria(lazer.id!);
      await _add(
        repo,
        descricao: 'Sem categoria',
        valor: 4000,
        data: DateTime(2026, 12, 5),
        contaId: conta.id,
      );
      await _add(
        repo,
        descricao: 'Categoria inexistente',
        valor: 1000,
        data: DateTime(2026, 12, 6),
        contaId: conta.id,
        categoriaId: 99999,
      );

      final arquivada = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: lazer.id,
          mesInicial: DateTime(2026, 11, 1),
          mesFinal: DateTime(2026, 12, 1),
        ),
      );
      expect(arquivada.total, 12000);

      final sem = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: null,
          mesInicial: DateTime(2026, 11, 1),
          mesFinal: DateTime(2026, 12, 1),
        ),
      );
      expect(sem.nomeCategoria, 'Sem categoria');
      expect(sem.meses.map((m) => m.valor), [0, 5000]);
      expect(sem.total, 5000);
    });

    test('inclui fixo projetado sem gravar no banco', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final carro = (await repo.listarTodasCategorias()).firstWhere(
        (c) => c.nome == 'Carro',
      );
      // 24 meses criados: jan/2024..dez/2025. Jan/2027 falta e é projetado.
      await _add(
        repo,
        descricao: 'Seguro',
        valor: 15000,
        data: DateTime(2024, 1, 10),
        contaId: conta.id,
        categoriaId: carro.id,
        despesaFixa: true,
      );

      final gasto = await _semEscrita(
        db,
        () => consultas.gastoPorCategoria(
          categoriaId: carro.id,
          mesInicial: DateTime(2027, 1, 1),
          mesFinal: DateTime(2027, 2, 1),
        ),
      );
      expect(gasto.meses.map((m) => m.valor), [15000, 15000]);
      expect(gasto.total, 30000);
    });
  });

  group('G1 maior_parcela', () {
    test('escolhe maior parcela ativa do mes por data efetiva', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      await repo.salvarCartao(
        Cartao(nome: 'Nubank', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await repo.listarCartoes()).single;

      // Compra dez/2026 fecha em jan/2027: 3x de 300,00.
      await _add(
        repo,
        descricao: 'Notebook',
        valor: 90000,
        data: DateTime(2026, 12, 20),
        cartaoId: cartao.id,
        parcelas: 3,
      );
      await _add(
        repo,
        descricao: 'Cadeira',
        valor: 50000,
        data: DateTime(2027, 1, 5),
        contaId: conta.id,
        parcelas: 2,
      );
      await _add(
        repo,
        descricao: 'Avulso caro',
        valor: 100000,
        data: DateTime(2027, 1, 8),
        contaId: conta.id,
      );
      await _add(
        repo,
        descricao: 'Fixo caro',
        valor: 200000,
        data: DateTime(2027, 1, 9),
        contaId: conta.id,
        despesaFixa: true,
      );
      await _add(
        repo,
        descricao: 'Parcela futura',
        valor: 60000,
        data: DateTime(2027, 2, 10),
        contaId: conta.id,
        parcelas: 2,
      );

      // Em dez/2026 a compra do cartão ainda não está na fatura.
      final dez = await _semEscrita(
        db,
        () => consultas.maiorParcelaNoMes(DateTime(2026, 12, 15)),
      );
      expect(dez, isNull);

      final jan = await _semEscrita(
        db,
        () => consultas.maiorParcelaNoMes(DateTime(2027, 1, 15)),
      );
      expect(jan, isNotNull);
      expect(jan!.lancamento.descricao, 'Notebook');
      expect(jan.lancamento.valor, 30000);
      expect(jan.lancamento.numeroParcela, '1/3');
      expect(jan.restantes, 2);
      expect(jan.origemNome, 'Nubank');
      expect(jan.noCartao, isTrue);

      // Março empata 300,00 entre a 3/3 do Notebook e a 2/2 de "Parcela
      // futura"; a data mais recente desempata pela futura.
      final mar = await _semEscrita(
        db,
        () => consultas.maiorParcelaNoMes(DateTime(2027, 3, 1)),
      );
      expect(mar!.lancamento.descricao, 'Parcela futura');
      expect(mar.lancamento.numeroParcela, '2/2');
      expect(mar.restantes, 0);

      final abril = await _semEscrita(
        db,
        () => consultas.maiorParcelaNoMes(DateTime(2027, 4, 1)),
      );
      expect(abril, isNull);
    });

    test('empate desempata por data mais recente e depois por id', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      await _add(
        repo,
        descricao: 'Antigo',
        valor: 80000,
        data: DateTime(2027, 1, 10),
        contaId: conta.id,
        parcelas: 2,
      );
      await _add(
        repo,
        descricao: 'Mais novo',
        valor: 80000,
        data: DateTime(2027, 1, 20),
        contaId: conta.id,
        parcelas: 2,
      );
      await _add(
        repo,
        descricao: 'Mesmo dia maior id',
        valor: 80000,
        data: DateTime(2027, 1, 20),
        contaId: conta.id,
        parcelas: 2,
      );

      final maior = await _semEscrita(
        db,
        () => consultas.maiorParcelaNoMes(DateTime(2027, 1, 1)),
      );
      expect(maior!.lancamento.descricao, 'Mesmo dia maior id');
      expect(maior.restantes, 1);
      expect(maior.noCartao, isFalse);
      expect(maior.origemNome, 'Teste');
    });
  });

  group('G1 simular_fatura', () {
    test('ja abaixo do alvo quando todas as projecoes ficam <= alvo', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Cartao'));
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Compra',
        valor: 50000,
        data: DateTime(2027, 1, 10),
        cartaoId: cartao.id,
      );

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.resultado, ResultadoSimulacaoFatura.jaAbaixo);
      expect(projecao.mesesNecessarios, 0);
      expect(projecao.meses, hasLength(24));
      expect(projecao.meses.first.mes, DateTime(2027, 1, 1));
      expect(projecao.meses.last.mes, DateTime(2028, 12, 1));
      expect(projecao.meses.first.total, 50000);
      expect(projecao.meses[1].total, 0);
      expect(projecao.fixosCartaoUltimoMes, 0);
    });

    test('primeiro mes sustentado apos terminar parcelamento', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Cartao'));
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Parcelado',
        valor: 360000,
        data: DateTime(2027, 1, 5),
        cartaoId: cartao.id,
        parcelas: 3,
      );

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.resultado, ResultadoSimulacaoFatura.atingeEmMeses);
      expect(projecao.mesesNecessarios, 3);
      expect(projecao.meses[0].total, 120000);
      expect(projecao.meses[1].total, 120000);
      expect(projecao.meses[2].total, 120000);
      expect(projecao.meses[3].total, 0);
      expect(projecao.meses[3].mes, DateTime(2027, 4, 1));
    });

    test('nao atinge com fixo recorrente e exclusao pontual nao engana', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Cartao'));
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Assinatura',
        valor: 150000,
        data: DateTime(2027, 1, 5),
        cartaoId: cartao.id,
        despesaFixa: true,
      );
      final todos = (await db.query('lancamentos', orderBy: 'data'))
          .map(Lancamento.deMapa)
          .toList();
      final fevereiro = todos.firstWhere(
        (l) => l.data.year == 2027 && l.data.month == 2,
      );
      await repo.excluirLancamento(fevereiro.id!);

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.resultado, ResultadoSimulacaoFatura.naoAtinge);
      expect(projecao.mesesNecessarios, isNull);
      expect(projecao.meses[0].total, 150000);
      expect(projecao.meses[1].total, 0);
      expect(projecao.meses[2].total, 150000);
      expect(projecao.meses.last.total, 150000);
      expect(projecao.fixosCartaoUltimoMes, 150000);
      expect(projecao.menorProjecao, 0);
    });

    test('nunca atinge sem fixo dentro dos 24 meses', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Cartao'));
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Financiamento',
        valor: 2400000,
        data: DateTime(2027, 1, 5),
        cartaoId: cartao.id,
        parcelas: 24,
      );

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 90000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.resultado, ResultadoSimulacaoFatura.naoAtinge);
      expect(projecao.fixosCartaoUltimoMes, 0);
      expect(projecao.menorProjecao, 100000);
      expect(projecao.meses.every((m) => m.total == 100000), isTrue);
    });

    test('projeta fixo de cartao alem dos 24 meses gerados sem gravar', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Cartao'));
      final cartao = (await repo.listarCartoes()).single;
      // 24 ocorrências geradas: jan/2025..dez/2026.
      await _add(
        repo,
        descricao: 'Academia',
        valor: 150000,
        data: DateTime(2025, 1, 5),
        cartaoId: cartao.id,
        despesaFixa: true,
      );

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.resultado, ResultadoSimulacaoFatura.naoAtinge);
      expect(projecao.meses.every((m) => m.total == 150000), isTrue);
      expect(projecao.fixosCartaoUltimoMes, 150000);
    });

    test('cartao especifico x todos e por cartao inclui arquivado e pendente', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'A'));
      await repo.salvarCartao(Cartao(nome: 'B'));
      final cartoes = await repo.listarCartoes();
      final a = cartoes.firstWhere((c) => c.nome == 'A');
      final b = cartoes.firstWhere((c) => c.nome == 'B');
      await _add(
        repo,
        descricao: 'Compra A',
        valor: 80000,
        data: DateTime(2027, 1, 10),
        cartaoId: a.id,
      );
      await _add(
        repo,
        descricao: 'Compra B pendente',
        valor: 50000,
        data: DateTime(2027, 1, 11),
        cartaoId: b.id,
        confirmado: false,
      );
      await repo.definirCartaoArquivado(b.id!, true);

      final todos = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(todos.resultado, ResultadoSimulacaoFatura.atingeEmMeses);
      expect(todos.mesesNecessarios, 1);
      expect(todos.meses[0].total, 130000);
      expect(todos.meses[0].porCartao, {a.id: 80000, b.id: 50000});
      expect(todos.meses[1].total, 0);

      final soA = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          cartaoId: a.id,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(soA.resultado, ResultadoSimulacaoFatura.jaAbaixo);
      expect(soA.mesesNecessarios, 0);
      expect(soA.meses[0].total, 80000);
      expect(soA.meses[0].porCartao, {a.id: 80000});
    });

    test('fatura usa vencimento do cartao e espera pico futuro', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      await repo.salvarCartao(
        Cartao(nome: 'Cartao', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Compra',
        valor: 120000,
        data: DateTime(2027, 1, 15), // vence em fev/2027
        cartaoId: cartao.id,
      );

      final projecao = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(projecao.meses[0].total, 0);
      expect(projecao.meses[1].total, 120000);
      expect(projecao.meses[2].total, 0);
      expect(projecao.mesesNecessarios, 2);
      expect(projecao.resultado, ResultadoSimulacaoFatura.atingeEmMeses);
    });

    test('sem cartoes, sem lancamentos ou alvo invalido', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);

      final semCartoes = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(semCartoes.resultado, ResultadoSimulacaoFatura.semDados);
      expect(semCartoes.mesesNecessarios, isNull);

      await repo.salvarCartao(Cartao(nome: 'A'));
      await repo.salvarCartao(Cartao(nome: 'B'));
      final cartoes = await repo.listarCartoes();
      final a = cartoes.firstWhere((c) => c.nome == 'A');
      final b = cartoes.firstWhere((c) => c.nome == 'B');
      await _add(
        repo,
        descricao: 'Compra',
        valor: 10000,
        data: DateTime(2027, 1, 10),
        cartaoId: a.id,
      );

      final soB = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          cartaoId: b.id,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(soB.resultado, ResultadoSimulacaoFatura.semDados);

      final inexistente = await _semEscrita(
        db,
        () => consultas.simularFatura(
          valorAlvoCentavos: 100000,
          cartaoId: 99999,
          hoje: DateTime(2027, 1, 15),
        ),
      );
      expect(inexistente.resultado, ResultadoSimulacaoFatura.semDados);

      expect(
        () => consultas.simularFatura(
          valorAlvoCentavos: 0,
          hoje: DateTime(2027, 1, 15),
        ),
        throwsA(isA<RegraNegocioException>()),
      );
      expect(
        () => consultas.simularFatura(
          valorAlvoCentavos: -100,
          hoje: DateTime(2027, 1, 15),
        ),
        throwsA(isA<RegraNegocioException>()),
      );
    });
  });

  group('G1 comparar_meses', () {
    test('ordena meses, agrupa por categoria pai e limita top 5', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final categorias = await repo.listarTodasCategorias();
      final carro = categorias.firstWhere((c) => c.nome == 'Carro');
      final casa = categorias.firstWhere((c) => c.nome == 'Casa');
      final alimentacao = categorias.firstWhere(
        (c) => c.nome == 'Alimentação',
      );
      final bares = categorias.firstWhere(
        (c) => c.nome == 'Bares e restaurantes',
      );
      final saude = categorias.firstWhere((c) => c.nome == 'Saúde');
      final salario = categorias.firstWhere((c) => c.nome == 'Salário');
      final manutencaoCarro = await _categoria(
        repo,
        'Manutenção carro',
        paiId: carro.id,
      );
      final manutencaoCasa = await _categoria(
        repo,
        'Manutenção casa',
        paiId: casa.id,
      );

      Future<void> addMes(
        DateTime data, {
        required String desc,
        required int valor,
        int? categoriaId,
        TipoLancamento tipo = TipoLancamento.despesa,
      }) => _add(
        repo,
        descricao: desc,
        valor: valor,
        data: data,
        contaId: conta.id,
        categoriaId: categoriaId,
        tipo: tipo,
      );

      // Novembro/2026
      await addMes(
        DateTime(2026, 11, 5),
        desc: 'Salario nov',
        valor: 500000,
        categoriaId: salario.id,
        tipo: TipoLancamento.receita,
      );
      await addMes(
        DateTime(2026, 11, 6),
        desc: 'Carro nov',
        valor: 100000,
        categoriaId: carro.id,
      );
      await addMes(
        DateTime(2026, 11, 7),
        desc: 'Manutencao carro nov',
        valor: 50000,
        categoriaId: manutencaoCarro.id,
      );
      await addMes(
        DateTime(2026, 11, 8),
        desc: 'Casa nov',
        valor: 200000,
        categoriaId: casa.id,
      );
      await addMes(
        DateTime(2026, 11, 9),
        desc: 'Manutencao casa nov',
        valor: 20000,
        categoriaId: manutencaoCasa.id,
      );
      await addMes(
        DateTime(2026, 11, 10),
        desc: 'Bares nov',
        valor: 1000,
        categoriaId: bares.id,
      );
      await addMes(
        DateTime(2026, 11, 11),
        desc: 'Sem categoria nov',
        valor: 10000,
      );

      // Dezembro/2026
      await addMes(
        DateTime(2026, 12, 5),
        desc: 'Salario dez',
        valor: 600000,
        categoriaId: salario.id,
        tipo: TipoLancamento.receita,
      );
      await addMes(
        DateTime(2026, 12, 6),
        desc: 'Carro dez',
        valor: 120000,
        categoriaId: carro.id,
      );
      await addMes(
        DateTime(2026, 12, 7),
        desc: 'Manutencao carro dez',
        valor: 30000,
        categoriaId: manutencaoCarro.id,
      );
      await addMes(
        DateTime(2026, 12, 8),
        desc: 'Casa dez',
        valor: 300000,
        categoriaId: casa.id,
      );
      await addMes(
        DateTime(2026, 12, 9),
        desc: 'Manutencao casa dez',
        valor: 50000,
        categoriaId: manutencaoCasa.id,
      );
      await addMes(
        DateTime(2026, 12, 10),
        desc: 'Alimentacao dez',
        valor: 50000,
        categoriaId: alimentacao.id,
      );
      await addMes(
        DateTime(2026, 12, 11),
        desc: 'Bares dez',
        valor: 40000,
        categoriaId: bares.id,
      );
      await addMes(
        DateTime(2026, 12, 12),
        desc: 'Saude dez',
        valor: 5000,
        categoriaId: saude.id,
      );

      // Passa dezembro antes de novembro: consulta ordena cronologicamente.
      final comp = await _semEscrita(
        db,
        () => consultas.compararMeses(
          mesA: DateTime(2026, 12, 1),
          mesB: DateTime(2026, 11, 1),
        ),
      );
      expect(comp.mesA, DateTime(2026, 11, 1));
      expect(comp.mesB, DateTime(2026, 12, 1));
      expect(comp.receitasA, 500000);
      expect(comp.despesasA, 381000);
      expect(comp.saldoA, 119000);
      expect(comp.receitasB, 600000);
      expect(comp.despesasB, 595000);
      expect(comp.saldoB, 5000);
      expect(comp.semDados, isFalse);

      // Carro+Manutenção = 150000 nos dois meses -> diferença zero, não entra.
      expect(
        comp.diferencas.map((d) => d.nome),
        ['Casa', 'Alimentação', 'Bares e restaurantes', 'Sem categoria', 'Saúde'],
      );
      final casaDif = comp.diferencas.first;
      expect(casaDif.categoriaId, casa.id);
      // Casa nov = 200000 + 20000; dez = 300000 + 50000 -> +130000 (+59,09%).
      expect(casaDif.valorA, 220000);
      expect(casaDif.valorB, 350000);
      expect(casaDif.diferenca, 130000);
      expect(casaDif.variacao, VariacaoDiferencaMeses.percentual);
      expect(casaDif.percentual, closeTo(59.0909, 0.001));

      final alimentacaoDif = comp.diferencas[1];
      expect(alimentacaoDif.valorA, 0);
      expect(alimentacaoDif.valorB, 50000);
      expect(alimentacaoDif.variacao, VariacaoDiferencaMeses.novo);

      final baresDif = comp.diferencas[2];
      expect(baresDif.diferenca, 39000);
      expect(baresDif.percentual, closeTo(3900, 0.001));

      final semDif = comp.diferencas[3];
      expect(semDif.categoriaId, 0);
      expect(semDif.valorA, 10000);
      expect(semDif.valorB, 0);
      expect(semDif.variacao, VariacaoDiferencaMeses.sumiu);
    });

    test('meses sem dados ficam zerados e projeta fixos sem gravar', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;

      final vazio = await _semEscrita(
        db,
        () => consultas.compararMeses(
          mesA: DateTime(2025, 11, 1),
          mesB: DateTime(2025, 12, 1),
        ),
      );
      expect(vazio.semDados, isTrue);
      expect(vazio.receitasA, 0);
      expect(vazio.despesasA, 0);
      expect(vazio.receitasB, 0);
      expect(vazio.despesasB, 0);
      expect(vazio.diferencas, isEmpty);

      // Fixo criado em jan/2024 (24 meses até dez/2025): jan e fev/2027 são
      // projetados em leitura.
      await _add(
        repo,
        descricao: 'Aluguel',
        valor: 10000,
        data: DateTime(2024, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
      );
      final comFixo = await _semEscrita(
        db,
        () => consultas.compararMeses(
          mesA: DateTime(2027, 1, 1),
          mesB: DateTime(2027, 2, 1),
        ),
      );
      expect(comFixo.despesasA, 10000);
      expect(comFixo.despesasB, 10000);
      expect(comFixo.saldoA, -10000);
      expect(comFixo.saldoB, -10000);
      expect(comFixo.diferencas, isEmpty);
    });
  });

  group('G1 resumo_mes', () {
    test('monta totais e categorias principais do mes sem gravar', () async {
      final (db, repo, consultas) = await _abrirBanco();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final categorias = await repo.listarTodasCategorias();
      final carro = categorias.firstWhere((c) => c.nome == 'Carro');
      final casa = categorias.firstWhere((c) => c.nome == 'Casa');
      final salario = categorias.firstWhere((c) => c.nome == 'Salário');
      final manutencao = await _categoria(
        repo,
        'Manutenção',
        paiId: carro.id,
      );

      await _add(
        repo,
        descricao: 'Salario',
        valor: 500000,
        data: DateTime(2027, 1, 5),
        tipo: TipoLancamento.receita,
        contaId: conta.id,
        categoriaId: salario.id,
      );
      await _add(
        repo,
        descricao: 'Carro',
        valor: 100000,
        data: DateTime(2027, 1, 6),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Manutencao',
        valor: 50000,
        data: DateTime(2027, 1, 7),
        contaId: conta.id,
        categoriaId: manutencao.id,
      );
      await _add(
        repo,
        descricao: 'Casa',
        valor: 50000,
        data: DateTime(2027, 1, 8),
        contaId: conta.id,
        categoriaId: casa.id,
      );
      await _add(
        repo,
        descricao: 'Fevereiro',
        valor: 99900,
        data: DateTime(2027, 2, 8),
        contaId: conta.id,
        categoriaId: casa.id,
      );

      final rel = await _semEscrita(db, () => consultas.resumoMes(2027, 1));
      expect(rel.totalReceitas, 500000);
      expect(rel.totalDespesas, 200000);
      expect(rel.saldoLiquido, 300000);
      expect(rel.despesas.map((c) => c.nome), ['Carro', 'Casa']);
      expect(rel.despesas.first.valor, 150000);
      expect(rel.despesas.first.percentual, 75);
      expect(rel.despesas.last.valor, 50000);
      expect(rel.despesas.last.percentual, 25);
      expect(rel.receitas.single.nome, 'Salário');
      expect(rel.receitas.single.valor, 500000);
      expect(rel.receitas.single.percentual, 100);

      final vazio = await _semEscrita(db, () => consultas.resumoMes(2026, 12));
      expect(vazio.totalReceitas, 0);
      expect(vazio.totalDespesas, 0);
      expect(vazio.despesas, isEmpty);
      expect(vazio.receitas, isEmpty);
    });
  });
}
