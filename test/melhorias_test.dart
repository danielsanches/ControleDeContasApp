import 'dart:convert';
import 'dart:io';

import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/backup.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/relatorio.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/data/temporarios.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(Database, Repositorio, RelatorioServico, BackupServico)> novo() async {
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
  return (db, Repositorio(db), RelatorioServico(db), BackupServico(db));
}

void main() {
  sqfliteFfiInit();

  group('1.3 Sem categoria nos relatorios', () {
    test('total e fatias batem com os totais do mes', () async {
      final (db, repo, rel, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Avulso sem categoria',
          valor: 12345,
          data: DateTime(2026, 5, 10),
          contaId: conta.id,
        ),
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Receita sem categoria',
          valor: 50000,
          tipo: TipoLancamento.receita,
          data: DateTime(2026, 5, 11),
          contaId: conta.id,
        ),
      );

      final r = await rel.obter(2026, 5);
      final totais = await repo.totaisMes(2026, 5);
      expect(r.totalDespesas, totais.$2);
      expect(r.totalReceitas, totais.$1);
      expect(r.despesas.single.nome, 'Sem categoria');
      expect(r.despesas.single.icone, 'bi-tag');
      expect(r.despesas.fold(0, (a, c) => a + c.valor), r.totalDespesas);
      expect(r.receitas.fold(0, (a, c) => a + c.valor), r.totalReceitas);
      expect(r.evolucaoDespesas.mensal.series.single.nome, 'Sem categoria');

      // Com filtro de categoria especifica, sem categoria nao entra.
      final pai = (await repo.listarCategorias(TipoCategoria.despesa)).first;
      final filtrado = await rel.obter(
        2026,
        5,
        RelFiltros(categoriaPaiId: pai.id),
      );
      expect(filtrado.totalDespesas, 0);
    });
  });

  group('1.4 MoedaFormatter e centavosDe', () {
    test('string longa nao lanca excecao e respeita o teto', () {
      final longa = '9' * 44;
      expect(centavosDe(longa), maxCentavosMoeda);
      expect(centavosDe('12345678901234567890'), 12345678901);
      final formatter = MoedaFormatter();
      final r = formatter.formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(text: longa),
      );
      expect(r.text, '999.999.999,99');
      expect(centavosDe(r.text), maxCentavosMoeda);
    });
  });

  group('1.5 Recorrencias fixas', () {
    test('dia e fatura seguem edicao "este e os proximos" no 25o mes', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      await repo.salvarCartao(
        Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await repo.listarCartoes()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Streaming',
          valor: 4000,
          data: DateTime(2026, 1, 5),
          cartaoId: cartao.id,
          despesaFixa: true,
        ),
      );
      final todos = (await db.query('lancamentos', orderBy: 'data'))
          .map(Lancamento.deMapa)
          .toList();
      // Edita o dia no 3o mes (marco) para dia 20.
      await repo.salvarLancamento(
        todos[2].copiar()..data = DateTime(2026, 3, 20),
        proximos: true,
      );
      // 25a ocorrencia: compra em jan/2028, fatura em fev/2028.
      // A 24a ocorrencia fica em jan/2028; a 25a compra (jan/2028) cai em
      // fev/2028.
      final jan = await repo.listarLancamentos(2028, 1, 'Streaming');
      final fev = await repo.listarLancamentos(2028, 2, 'Streaming');
      expect(jan.itens.single.lancamento.data, DateTime(2027, 12, 20));
      expect(fev.itens, hasLength(1));
      final l = fev.itens.single.lancamento;
      expect(l.data, DateTime(2028, 1, 20));
      expect(l.fatura, DateTime(2028, 2, 10));
    });

    test('modelo ignora edicao pontual na ultima ocorrencia', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Internet',
          valor: 10000,
          data: DateTime(2026, 1, 10),
          contaId: conta.id,
          despesaFixa: true,
        ),
      );
      final todos = (await db.query('lancamentos', orderBy: 'data'))
          .map(Lancamento.deMapa)
          .toList();
      final ultimo = todos.last;
      await repo.salvarLancamento(
        ultimo.copiar()
          ..valor = 77777
          ..descricao = 'Pontual'
          ..observacao = 'so este',
      );
      final jan2028 = await repo.listarLancamentos(2028, 1, null);
      expect(jan2028.itens, hasLength(1));
      final novoLanc = jan2028.itens.single.lancamento;
      expect(novoLanc.valor, 10000);
      expect(novoLanc.descricao, 'Internet');
      expect(novoLanc.observacao, isNull);
    });

    test('avulso convertido em fixo aparece no relatorio do mes seguinte', () async {
      final (db, repo, rel, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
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

      final fev = await rel.obter(2026, 2);
      expect(fev.totalDespesas, 8000);
      expect(fev.despesas.single.nome, 'Sem categoria');
    });
  });

  group('1.6 Encerrar serie na ultima ocorrencia gerada', () {
    test('desligar fixa na 24a com este e os proximos nao recria depois', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Academia',
          valor: 10000,
          data: DateTime(2026, 1, 5),
          contaId: conta.id,
          despesaFixa: true,
        ),
      );
      final todos = (await db.query('lancamentos', orderBy: 'data'))
          .map(Lancamento.deMapa)
          .toList();
      final ultimo = todos.last;
      final vm = LancamentoFormFake(
        existente: ultimo,
        repo: repo,
      );
      expect(await vm.precisaPerguntarEscopo(), isTrue);

      await repo.salvarLancamento(
        ultimo.copiar()..despesaFixa = false,
        proximos: true,
      );
      final jan2028 = await repo.listarLancamentos(2028, 1, 'Academia');
      expect(jan2028.itens, isEmpty);
    });
  });

  group('1.7 Deslocamento de fixo no cartao', () {
    test('meses intermediarios ficam vazios ao empurrar com proximos', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      await repo.salvarCartao(
        Cartao(nome: 'BB', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await repo.listarCartoes()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Plano',
          valor: 5000,
          data: DateTime(2026, 1, 10),
          cartaoId: cartao.id,
          despesaFixa: true,
        ),
      );
      final todos = (await db.query('lancamentos', orderBy: 'data'))
          .map(Lancamento.deMapa)
          .toList();
      await repo.salvarLancamento(
        todos.first.copiar()..data = DateTime(2026, 3, 31),
        proximos: true,
      );
      for (final m in [2, 3, 4]) {
        expect(
          (await repo.listarLancamentos(2026, m, null)).itens,
          isEmpty,
          reason: 'mes $m deveria ficar vazio',
        );
      }
      final ex = await db.query('recorrencias_excluidas');
      expect(ex.map((e) => e['mes']).toSet(), {
        '2026-02',
        '2026-03',
        '2026-04',
      });
    });
  });

  group('1.8 Duplicidade e busca', () {
    test('duplicidade em data distante e busca por parcela/observacao', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      final data = DateTime.now().subtract(const Duration(days: 60));
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Mercado',
          valor: 5500,
          data: data,
          contaId: conta.id,
          observacao: 'compra da semana',
        ),
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Notebook',
          valor: 30000,
          data: data,
          contaId: conta.id,
          parcelas: 3,
        ),
      );
      final assistente = AssistenteLocal(repo);
      final dup = await assistente.buscarPossivelDuplicidade(
        tipo: TipoLancamento.despesa,
        descricao: 'mercado',
        valorCentavos: 5500,
        data: data,
      );
      expect(dup, isNotNull);

      final mes = data.month;
      final ano = data.year;
      final prox = DateTime(ano, mes + 1, 10);
      final buscaParcela = await repo.listarLancamentos(
        prox.year,
        prox.month,
        '2/3',
      );
      expect(buscaParcela.itens, hasLength(1));
      expect(
        buscaParcela.itens.single.lancamento.numeroParcela,
        '2/3',
      );
      final buscaObs = await repo.listarLancamentos(ano, mes, 'semana');
      expect(buscaObs.itens, hasLength(1));
    });
  });

  group('2.4 Backup', () {
    test('homônimas em pais diferentes preservam vinculos', () async {
      final (db, repo, _, backup) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      final pais = await repo.listarCategorias(TipoCategoria.despesa);
      final carro = pais.firstWhere((c) => c.nome == 'Carro');
      final casa = pais.firstWhere((c) => c.nome == 'Casa');
      await repo.salvarCategoria(
        Categoria(
          nome: 'Manutenção',
          tipo: TipoCategoria.despesa,
          paiId: carro.id,
          cor: carro.cor,
        ),
      );
      await repo.salvarCategoria(
        Categoria(
          nome: 'Manutenção',
          tipo: TipoCategoria.despesa,
          paiId: casa.id,
          cor: casa.cor,
        ),
      );
      final todas = await repo.listarTodasCategorias();
      final manCarro = todas.firstWhere(
        (c) => c.nome == 'Manutenção' && c.paiId == carro.id,
      );
      final manCasa = todas.firstWhere(
        (c) => c.nome == 'Manutenção' && c.paiId == casa.id,
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Revisao',
          valor: 10000,
          data: DateTime(2026, 5, 10),
          contaId: conta.id,
          categoriaId: manCarro.id,
        ),
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Torneira',
          valor: 20000,
          data: DateTime(2026, 5, 11),
          contaId: conta.id,
          categoriaId: manCasa.id,
        ),
      );
      final json = await backup.exportar();
      expect(json, contains('"categoriaPaiNome": "Carro"'));
      expect(json, contains('"categoriaPaiNome": "Casa"'));
      await backup.restaurar(json);

      final cats = await repo.listarTodasCategorias();
      final porNome = {for (final c in cats) c.id!: c};
      final lista = await repo.listarLancamentos(2026, 5, null);
      final revisao = lista.itens
          .firstWhere((i) => i.lancamento.descricao == 'Revisao')
          .lancamento;
      final torneira = lista.itens
          .firstWhere((i) => i.lancamento.descricao == 'Torneira')
          .lancamento;
      expect(porNome[revisao.categoriaId]!.paiId, isNotNull);
      final paiRevisao = porNome[porNome[revisao.categoriaId]!.paiId!]!;
      expect(paiRevisao.nome, 'Carro');
      final paiTorneira = porNome[porNome[torneira.categoriaId]!.paiId!]!;
      expect(paiTorneira.nome, 'Casa');
      expect(revisao.categoriaId, isNot(torneira.categoriaId));
    });

    test('restaura parcelamento acima de 120 parcelas (ex.: financiamento)', () async {
      final (db, repo, _, backup) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Financiamento',
          valor: 50000,
          data: DateTime(2026, 1, 10),
          contaId: conta.id,
        ),
      );
      final mapa = jsonDecode(await backup.exportar()) as Map<String, dynamic>;
      final l = ((mapa['lancamentos'] as List).single as Map);
      l['parcelas'] = 139;
      l['descricao'] = 'Financiamento (1/139)';
      await backup.restaurar(jsonEncode(mapa));
      final lista = await repo.listarLancamentos(2026, 1, null);
      final restaurado = lista.itens.single.lancamento;
      expect(restaurado.parcelas, 139);
      expect(restaurado.parcela, 1);
    });

    test('rejeita dominio invalido e preserva dados existentes', () async {
      final (db, repo, _, backup) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Original',
          valor: 1234,
          data: DateTime(2026, 6, 1),
          contaId: conta.id,
        ),
      );
      final base = jsonDecode(await backup.exportar()) as Map<String, dynamic>;

      Map<String, dynamic> alterar(void Function(Map<String, dynamic>) f) {
        final copia =
            jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
        f(copia);
        return copia;
      }

      final dia = alterar((m) {
        (m['cartoes'] as List).add({
          'nome': 'X',
          'corIcone': '#fff',
          'arquivado': false,
          'diaFechamento': 45,
          'diaVencimento': 10,
        });
      });
      final valor = alterar((m) {
        ((m['lancamentos'] as List).first as Map)['valor'] = -10;
      });
      final tipo = alterar((m) {
        ((m['lancamentos'] as List).first as Map)['tipo'] = 'Invalido';
      });
      final semOrigem = alterar((m) {
        final l = (m['lancamentos'] as List).first as Map;
        l['contaNome'] = null;
        l['cartaoNome'] = null;
      });
      for (final invalido in [dia, valor, tipo, semOrigem]) {
        await expectLater(
          backup.restaurar(jsonEncode(invalido)),
          throwsA(isA<RegraNegocioException>()),
        );
        final linhas = await repo.listarLancamentos(2026, 6, null);
        expect(linhas.itens.single.lancamento.descricao, 'Original');
      }
    });
  });

  group('2.3 temporarios', () {
    test('limpar backups e arquivo avulso', () async {
      final dir = await Directory.systemTemp.createTemp('backup_temp_');
      addTearDown(() => dir.delete(recursive: true));
      final velho = File('${dir.path}/backup-contas-2026.json');
      final outro = File('${dir.path}/outro.json');
      await velho.writeAsString('{}');
      await outro.writeAsString('{}');
      await limparBackupsTemporarios(dir);
      expect(await velho.exists(), isFalse);
      expect(await outro.exists(), isTrue);
      await removerArquivoSeExistir(outro.path);
      expect(await outro.exists(), isFalse);
      await removerArquivoSeExistir('${dir.path}/nao-existe');
    });
  });

  group('3.1 indices v6', () {
    test('migracao v5 para v6 cria indices e usa indice de data efetiva', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false, version: 5),
      );
      addTearDown(db.close);
      await db.execute('''
        CREATE TABLE cartoes (
          id INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL,
          cor TEXT NOT NULL DEFAULT '#f97316', arquivado INTEGER NOT NULL DEFAULT 0,
          dia_fechamento INTEGER, dia_vencimento INTEGER
        )''');
      await db.execute('''
        CREATE TABLE lancamentos (
          id INTEGER PRIMARY KEY AUTOINCREMENT, descricao TEXT NOT NULL,
          valor INTEGER NOT NULL, data TEXT NOT NULL, tipo INTEGER NOT NULL,
          conta_id INTEGER, cartao_id INTEGER, categoria_id INTEGER,
          observacao TEXT, confirmado INTEGER NOT NULL DEFAULT 1,
          despesa_fixa INTEGER NOT NULL DEFAULT 0, parcelas INTEGER,
          fatura TEXT, parcela INTEGER, serie INTEGER
        )''');
      await db.execute('''
        CREATE TABLE recorrencias_excluidas (
          serie INTEGER NOT NULL, mes TEXT NOT NULL,
          proximos INTEGER NOT NULL DEFAULT 0
        )''');
      await Banco.migrar(db, 5);
      final indices = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );
      final nomes = indices.map((e) => e['name']).toSet();
      expect(nomes, contains('ix_lanc_data_efetiva'));
      expect(nomes, contains('ix_rec_excl_serie_mes'));
      final plano = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM lancamentos '
        'WHERE COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?',
        ['2026-01-01', '2026-02-01'],
      );
      expect(
        plano.map((e) => '${e['detail']}').join(' '),
        contains('ix_lanc_data_efetiva'),
      );
    });
  });

  group('4.4 Repositorio', () {
    test('reativar subcategoria bloqueia com pai arquivado', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final carro = (await repo.listarCategorias(TipoCategoria.despesa))
          .firstWhere((c) => c.nome == 'Carro');
      await repo.salvarCategoria(
        Categoria(nome: 'Pneus', tipo: TipoCategoria.despesa, paiId: carro.id),
      );
      final sub = (await repo.listarCategorias(TipoCategoria.despesa))
          .firstWhere((c) => c.nome == 'Carro')
          .subcategorias
          .single;
      await repo.arquivarCategoria(sub.id!);
      await repo.arquivarCategoria(carro.id!);
      await expectLater(
        repo.reativarCategoria(sub.id!),
        throwsA(isA<RegraNegocioException>()),
      );
      await repo.reativarCategoria(carro.id!);
      await repo.reativarCategoria(sub.id!);
      final pais = await repo.listarCategorias(TipoCategoria.despesa);
      expect(
        pais.firstWhere((c) => c.id == carro.id).subcategorias.single.id,
        sub.id,
      );
    });

    test('excluir categoria bloqueia com subcategorias vinculadas', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarCategoria(
        Categoria(nome: 'Viagens', tipo: TipoCategoria.despesa),
      );
      final pai = (await repo.listarTodasCategorias())
          .firstWhere((c) => c.nome == 'Viagens');
      await repo.salvarCategoria(
        Categoria(nome: 'Hospedagem', tipo: TipoCategoria.despesa, paiId: pai.id),
      );
      await expectLater(
        repo.excluirCategoria(pai.id!),
        throwsA(isA<RegraNegocioException>()),
      );
      final sub = (await repo.listarTodasCategorias())
          .firstWhere((c) => c.nome == 'Hospedagem');
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Hotel',
          valor: 10000,
          data: DateTime(2026, 7, 1),
          contaId: conta.id,
          categoriaId: sub.id,
        ),
      );
      await expectLater(
        repo.excluirCategoria(sub.id!),
        throwsA(isA<RegraNegocioException>()),
      );
    });

    test('formaPagamentoDespesaPreferida desempata para conta e descarta arquivada', () async {
      final (db, repo, _, _) = await novo();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).first;
      await repo.salvarCartao(Cartao(nome: 'BB'));
      final cartao = (await repo.listarCartoes()).first;
      final hoje = DateTime.now();
      final mesAnterior = DateTime(hoje.year, hoje.month - 1, 10);
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Conta',
          valor: 1000,
          data: mesAnterior,
          contaId: conta.id,
        ),
      );
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Cartao',
          valor: 1000,
          data: mesAnterior,
          cartaoId: cartao.id,
        ),
      );
      expect(await repo.formaPagamentoDespesaPreferida(), (conta.id, null));

      await repo.definirContaArquivada(conta.id!, true);
      final pref = await repo.formaPagamentoDespesaPreferida();
      expect(pref, (null, null));
    });
  });
}

class LancamentoFormFake {
  LancamentoFormFake({required this.existente, required this.repo});
  final Lancamento existente;
  final Repositorio repo;

  Future<bool> precisaPerguntarEscopo() async {
    final e = existente;
    if (e.despesaFixa && e.serie != null) {
      if (!await repo.serieEncerrada(e.serie!)) return true;
    }
    return repo.temOcorrenciasPosteriores(e.id!);
  }
}
