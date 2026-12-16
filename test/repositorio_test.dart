import 'dart:convert';

import 'package:contas_simples/data/backup.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/relatorio.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(Repositorio, RelatorioServico, BackupServico)> novo() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 1,
      onCreate: (db, _) async {
        // Reaproveita o esquema real do app.
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Teste');
      },
    ),
  );
  return (Repositorio(db), RelatorioServico(db), BackupServico(db));
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('semeia usuário, conta e categorias padrão', () async {
    final (repo, _, _) = await novo();
    expect((await repo.obterUsuario()).nomeExibicao, 'Teste');
    expect((await repo.listarContas()).single.nome, 'Teste');
    expect((await repo.listarCategorias(TipoCategoria.despesa)).length, 7);
    expect((await repo.listarCategorias(TipoCategoria.receita)).length, 2);
  });

  test('parcelamento: última parcela absorve o arredondamento', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Geladeira',
        valor: 10000, // R$ 100,00 em 3x
        data: DateTime(2026, 1, 31),
        contaId: conta.id,
        parcelas: 3,
      ),
    );

    final jan = await repo.listarLancamentos(2026, 1, null);
    final fev = await repo.listarLancamentos(2026, 2, null);
    final mar = await repo.listarLancamentos(2026, 3, null);
    expect(jan.itens.single.lancamento.valor, 3333);
    expect(jan.itens.single.lancamento.descricaoExibicao, 'Geladeira (1/3)');
    // 31/01 + 1 mês = 28/02 (limita ao fim do mês)
    expect(fev.itens.single.lancamento.data, DateTime(2026, 2, 28));
    expect(mar.itens.single.lancamento.valor, 3334);
  });

  test('despesa fixa cria 24 meses e confirma só o primeiro', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Aluguel',
        valor: 150000,
        data: DateTime(2026, 5, 10),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );

    final maio = await repo.listarLancamentos(2026, 5, null);
    final junho = await repo.listarLancamentos(2026, 6, null);
    final fim = await repo.listarLancamentos(2028, 4, null);
    expect(maio.itens.single.lancamento.confirmado, true);
    expect(junho.itens.single.lancamento.confirmado, false);
    expect(fim.itens, hasLength(1));
  });

  test('recorrência fixa é completada em meses além dos 24 criados', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Internet',
        valor: 9990,
        data: DateTime(2024, 1, 15),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );

    final depois = await repo.listarLancamentos(2027, 1, null);
    expect(depois.itens, hasLength(1));
    expect(depois.itens.single.lancamento.data, DateTime(2027, 1, 15));
    expect(depois.itens.single.lancamento.confirmado, false);
  });

  test('recorrência fixa não é criada em meses antes do início', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Academia',
        valor: 15999,
        data: DateTime(2026, 11, 6),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );

    expect((await repo.listarLancamentos(2026, 10, null)).itens, isEmpty);
    expect((await repo.listarLancamentos(2026, 9, null)).itens, isEmpty);
    final (_, despesasOut) = await repo.totaisMes(2026, 10);
    expect(despesasOut, 0);
    expect((await repo.listarLancamentos(2026, 11, null)).itens, hasLength(1));
  });

  test('receita fixa não é criada em meses antes do início', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Salário',
        valor: 500000,
        tipo: TipoLancamento.receita,
        data: DateTime(2026, 11, 5),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );

    expect((await repo.listarLancamentos(2026, 10, null)).itens, isEmpty);
    expect((await repo.listarLancamentos(2026, 9, null)).itens, isEmpty);
    final (receitasOut, _) = await repo.totaisMes(2026, 10);
    expect(receitasOut, 0);
    final nov = await repo.listarLancamentos(2026, 11, null);
    expect(nov.itens.single.lancamento.tipo, TipoLancamento.receita);
    expect((await repo.listarLancamentos(2027, 2, null)).itens, hasLength(1));
  });

  test('resumo mensal: saldo anterior, realizado e previsto', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    Future<void> add(
      String d,
      int v,
      TipoLancamento t, {
      bool ok = true,
      DateTime? data,
    }) => repo.salvarLancamento(
      Lancamento(
        descricao: d,
        valor: v,
        tipo: t,
        data: data,
        contaId: conta.id,
        confirmado: ok,
      ),
    );

    await add(
      'Salário antigo',
      100000,
      TipoLancamento.receita,
      data: DateTime(2026, 1, 5),
    );
    await add(
      'Mercado antigo',
      20000,
      TipoLancamento.despesa,
      data: DateTime(2026, 1, 10),
    );
    await add(
      'Salário',
      500000,
      TipoLancamento.receita,
      data: DateTime(2026, 2, 5),
    );
    await add('Luz', 30000, TipoLancamento.despesa, data: DateTime(2026, 2, 8));
    await add(
      'Água pendente',
      10000,
      TipoLancamento.despesa,
      ok: false,
      data: DateTime(2026, 2, 9),
    );

    final r = (await repo.listarLancamentos(2026, 2, null)).resumo;
    expect(r.saldoAnterior, 80000);
    expect(r.receitaRealizada, 500000);
    expect(r.despesaRealizada, 30000);
    expect(r.despesaPrevista, 40000);
    expect(r.saldo, 80000 + 500000 - 30000);
    expect(r.previsto, 80000 + 500000 - 40000);
  });

  test('filtro busca por categoria', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    final cat = (await repo.listarCategorias(TipoCategoria.despesa))
        .firstWhere((c) => c.nome == 'Carro');
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Gasolina',
        valor: 20000,
        data: DateTime(2026, 3, 3),
        contaId: conta.id,
        categoriaId: cat.id,
      ),
    );
    expect(
      (await repo.listarLancamentos(2026, 3, 'carro')).itens,
      hasLength(1),
    );
    expect((await repo.listarLancamentos(2026, 3, 'xyz')).itens, isEmpty);
  });

  test('exclusão respeita uso e categorias padrão', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    final padrao = (await repo.listarCategorias(TipoCategoria.despesa)).first;
    expect(
      () => repo.excluirCategoria(padrao.id!),
      throwsA(isA<RegraNegocioException>()),
    );

    await repo.salvarLancamento(
      Lancamento(
        descricao: 'a',
        valor: 100,
        contaId: conta.id,
        data: DateTime(2026, 1, 1),
      ),
    );
    expect(
      () => repo.excluirConta(conta.id!),
      throwsA(isA<RegraNegocioException>()),
    );
    expect(await repo.contasExcluiveis(), isEmpty);
  });

  test('relatório agrupa por categoria pai e calcula percentuais', () async {
    final (repo, rel, _) = await novo();
    final conta = (await repo.listarContas()).first;
    final casa = (await repo.listarCategorias(TipoCategoria.despesa))
        .firstWhere((c) => c.nome == 'Casa');
    await repo.salvarCategoria(
      Categoria(
        nome: 'Reformas',
        tipo: TipoCategoria.despesa,
        paiId: casa.id,
        cor: casa.cor,
      ),
    );
    final reformas = (await repo.listarCategorias(TipoCategoria.despesa))
        .firstWhere((c) => c.id == casa.id)
        .subcategorias
        .single;
    final carro = (await repo.listarCategorias(TipoCategoria.despesa))
        .firstWhere((c) => c.nome == 'Carro');

    Future<void> d(String nome, int v, int cat) => repo.salvarLancamento(
      Lancamento(
        descricao: nome,
        valor: v,
        data: DateTime(2026, 4, 10),
        contaId: conta.id,
        categoriaId: cat,
      ),
    );
    await d('Tinta', 30000, reformas.id!);
    await d('Aluguel', 10000, casa.id!);
    await d('Combustível', 60000, carro.id!);

    final r = await rel.obter(2026, 4);
    expect(r.totalDespesas, 100000);
    expect(r.despesas.first.nome, 'Carro'); // 600 > 400
    expect(r.despesas.first.percentual, 60);
    final casaItem = r.despesas.firstWhere((c) => c.nome == 'Casa');
    expect(casaItem.valor, 40000);
    expect(casaItem.subItens, hasLength(2));
    expect(r.evolucaoDespesas.mensal.labels, hasLength(6));
    expect(r.evolucaoDespesas.diario.labels, hasLength(30));

    final filtrado = await rel.obter(
      2026,
      4,
      RelFiltros(categoriaPaiId: casa.id),
    );
    expect(filtrado.totalDespesas, 40000);
  });

  test('backup: ida e volta preserva dados', () async {
    final (repo, _, backup) = await novo();
    final conta = (await repo.listarContas()).first;
    final cat = (await repo.listarCategorias(TipoCategoria.despesa)).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Teste',
        valor: 1234,
        data: DateTime(2026, 6, 6),
        contaId: conta.id,
        categoriaId: cat.id,
        observacao: 'obs',
      ),
    );

    final json = await backup.exportar();
    await repo.excluirLancamento(
      (await repo.listarLancamentos(2026, 6, null)).itens.single.lancamento.id!,
    );
    expect((await repo.listarLancamentos(2026, 6, null)).itens, isEmpty);

    await backup.restaurar(json);
    final l = (await repo.listarLancamentos(
      2026,
      6,
      null,
    )).itens.single.lancamento;
    expect(l.valor, 1234);
    expect(l.observacao, 'obs');
    expect(l.categoriaId, isNotNull);
  });

  test(
    'restaura backup no formato exportado pelo sistema web (.NET)',
    () async {
      final (repo, _, backup) = await novo();
      final webJson = jsonEncode({
        'versao': 1,
        'exportadoEm': '2026-10-31T12:00:00Z',
        'usuario': {
          'nomeUsuario': 'daniel',
          'nomeExibicao': 'Daniel',
          'email': 'd@x.com',
        },
        'contas': [
          {'nome': 'Nubank', 'saldoInicial': 1500.5, 'arquivada': false},
        ],
        'cartoes': [
          {'nome': 'Visa', 'corIcone': '#3b82f6', 'arquivado': false},
        ],
        'categorias': [
          {
            'nome': 'Mercado',
            'tipo': 'Despesa',
            'icone': 'bi-cart3',
            'corIcone': '#22c55e',
            'categoriaPaiNome': null,
            'arquivada': false,
            'ehPadrao': false,
          },
          {
            'nome': 'Feira',
            'tipo': 'Despesa',
            'icone': 'bi-apple',
            'corIcone': '#22c55e',
            'categoriaPaiNome': 'Mercado',
            'arquivada': false,
            'ehPadrao': false,
          },
        ],
        'lancamentos': [
          {
            'descricao': 'Compra',
            'valor': 99.9,
            'data': '2026-10-05T00:00:00',
            'tipo': 'Despesa',
            'contaNome': null,
            'cartaoNome': 'Visa',
            'categoriaNome': 'Feira',
            'contaDestinoNome': null,
            'cartaoDestinoNome': null,
            'observacao': null,
            'confirmado': true,
            'despesaFixa': false,
            'parcelas': null,
          },
          {
            'descricao': 'Pix',
            'valor': 50,
            'data': '2026-10-06T00:00:00',
            'tipo': 'Transferencia',
            'contaNome': 'Nubank',
            'cartaoNome': null,
            'categoriaNome': null,
            'contaDestinoNome': null,
            'cartaoDestinoNome': 'Visa',
            'observacao': null,
            'confirmado': true,
            'despesaFixa': false,
            'parcelas': null,
          },
        ],
      });

      await backup.restaurar(webJson);

      expect((await repo.obterUsuario()).nomeExibicao, 'Daniel');
      final conta = (await repo.listarContas()).single;
      expect(conta.saldoInicial, 150050);
      final mes = await repo.listarLancamentos(2026, 10, null);
      // A transferência ("Pix") do backup antigo é ignorada.
      expect(mes.itens, hasLength(1));
      final compra = mes.itens.firstWhere(
        (i) => i.lancamento.descricao == 'Compra',
      );
      expect(compra.lancamento.valor, 9990);
      expect(compra.lancamento.cartaoId, isNotNull);
      expect(compra.lancamento.categoriaId, isNotNull);
      expect(mes.itens.any((i) => i.lancamento.descricao == 'Pix'), isFalse);
      final mercado = (await repo.listarCategorias(TipoCategoria.despesa))
          .single;
      expect(mercado.subcategorias.single.nome, 'Feira');
    },
  );

  test('backup inválido ou de versão desconhecida é recusado', () async {
    final (_, _, backup) = await novo();
    expect(
      () => backup.restaurar('não é json'),
      throwsA(isA<RegraNegocioException>()),
    );
    expect(
      () => backup.restaurar('{"versao": 2}'),
      throwsA(isA<RegraNegocioException>()),
    );
  });

  test('garantirRecorrenciasFixasNoMes concorrente nao duplica lancamentos', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Internet',
        valor: 10000,
        data: DateTime(2024, 1, 10),
        contaId: conta.id,
        despesaFixa: true,
      ),
    );

    // Alem dos 24 meses iniciais: 3 chamadas simultaneas criam apenas 1 item.
    await Future.wait([
      repo.garantirRecorrenciasFixasNoMes(2026, 3),
      repo.garantirRecorrenciasFixasNoMes(2026, 3),
      repo.garantirRecorrenciasFixasNoMes(2026, 3),
    ]);
    expect((await repo.listarLancamentos(2026, 3, null)).itens, hasLength(1));

    // Avulso transformado em fixo pela edicao: 3 chamadas simultaneas no mes seguinte.
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Clube',
        valor: 8000,
        data: DateTime(2026, 1, 15),
        contaId: conta.id,
      ),
    );
    final avulso = (await repo.listarLancamentos(2026, 1, 'Clube'))
        .itens
        .single
        .lancamento;
    await repo.salvarLancamento(avulso.copiar()..despesaFixa = true);

    await Future.wait([
      repo.garantirRecorrenciasFixasNoMes(2026, 2),
      repo.garantirRecorrenciasFixasNoMes(2026, 2),
      repo.garantirRecorrenciasFixasNoMes(2026, 2),
    ]);
    expect((await repo.listarLancamentos(2026, 2, 'Clube')).itens, hasLength(1));
  });

  test('parcelado confirma apenas a primeira parcela quando marcado como pago', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;

    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Curso',
        valor: 120000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 12,
        confirmado: true,
      ),
    );
    final pagas = (await repo.db.query(
      'lancamentos',
      where: "descricao = 'Curso'",
      orderBy: 'parcela',
    )).map(Lancamento.deMapa).toList();
    expect(pagas.first.confirmado, isTrue);
    expect(pagas.skip(1).every((l) => !l.confirmado), isTrue);

    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Livro',
        valor: 6000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 3,
        confirmado: false,
      ),
    );
    final pendentes = (await repo.db.query(
      'lancamentos',
      where: "descricao = 'Livro'",
      orderBy: 'parcela',
    )).map(Lancamento.deMapa).toList();
    expect(pendentes.every((l) => !l.confirmado), isTrue);
  });

  test('saldo anterior separa pendentes e e consistente alem dos 24 meses', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;

    // Despesa pendente em janeiro nao entra no saldo realizado de fevereiro, so no previsto.
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Conta pendente',
        valor: 10000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        confirmado: false,
      ),
    );
    final fev = (await repo.listarLancamentos(2026, 2, null)).resumo;
    expect(fev.saldoAnterior, 0);
    expect(fev.saldo, 0);
    expect(fev.saldoAnteriorPrevisto, -10000);
    expect(fev.previsto, -10000);

    // Fixo iniciado em 2026-01: 24 meses vao ate 2027-12.
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Plano',
        valor: 1000,
        data: DateTime(2026, 1, 5),
        contaId: conta.id,
        despesaFixa: true,
        confirmado: false,
      ),
    );
    // Exclui 2028-01 explicitamente para garantir que o preenchimento respeita exclusoes.
    final jan2028 = await repo.listarLancamentos(2028, 1, 'Plano');
    await repo.excluirLancamento(jan2028.itens.single.lancamento.id!);

    // Visitar 2028-03 diretamente deve preencher 2028-02 sem recriar 2028-01.
    final marAntes = (await repo.listarLancamentos(2028, 3, null)).resumo;
    await repo.listarLancamentos(2028, 2, null);
    final marDepois = (await repo.listarLancamentos(2028, 3, null)).resumo;
    expect(marAntes.saldoAnteriorPrevisto, marDepois.saldoAnteriorPrevisto);
    expect((await repo.listarLancamentos(2028, 1, 'Plano')).itens, isEmpty);
  });

  test('lancamento parcelado nao pode ser marcado como fixo', () async {
    final (repo, _, _) = await novo();
    final conta = (await repo.listarContas()).first;

    await expectLater(
      repo.salvarLancamento(
        Lancamento(
          descricao: 'Invalido',
          valor: 20000,
          data: DateTime(2026, 1, 10),
          contaId: conta.id,
          parcelas: 2,
          despesaFixa: true,
        ),
      ),
      throwsA(isA<RegraNegocioException>()),
    );

    await repo.salvarLancamento(
      Lancamento(
        descricao: 'TV',
        valor: 30000,
        data: DateTime(2026, 1, 10),
        contaId: conta.id,
        parcelas: 3,
      ),
    );
    final p2 = (await repo.listarLancamentos(2026, 2, null))
        .itens
        .single
        .lancamento;
    await expectLater(
      repo.salvarLancamento(p2.copiar()..despesaFixa = true),
      throwsA(isA<RegraNegocioException>()),
    );
  });
}
