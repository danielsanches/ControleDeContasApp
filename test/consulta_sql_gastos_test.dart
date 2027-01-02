import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/consulta_sql_gastos.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('extrairSqlGastos', () {
    test('extrai SELECT com cercas e texto ao redor', () {
      final sql = extrairSqlGastos(
        'Aqui está:\n```sql\nSELECT descricao FROM lancamentos;\n```\n'
        'Essa consulta lista tudo.',
      );
      expect(sql, 'SELECT descricao FROM lancamentos');
    });

    test('aceita WITH e corta no ponto e vírgula', () {
      final sql = extrairSqlGastos(
        'WITH x AS (SELECT 1 AS a) SELECT a FROM x; -- fim',
      );
      expect(sql, 'WITH x AS (SELECT 1 AS a) SELECT a FROM x');
    });

    test('null para vazio, sem SQL ou NAO_SE_APLICA', () {
      expect(extrairSqlGastos('  '), isNull);
      expect(extrairSqlGastos('não sei'), isNull);
      expect(extrairSqlGastos('NAO_SE_APLICA'), isNull);
    });
  });

  group('validarSqlLeituraGastos', () {
    test('aceita SELECT/WITH e ignora proibidas em texto/comentário', () {
      expect(
        validarSqlLeituraGastos('SELECT 1 AS x;'),
        'SELECT 1 AS x',
      );
      expect(
        validarSqlLeituraGastos(
          "SELECT 'delete' AS texto FROM lancamentos -- update\n",
        ),
        "SELECT 'delete' AS texto FROM lancamentos -- update",
      );
      expect(
        validarSqlLeituraGastos(
          'WITH totais AS (SELECT SUM(valor) AS s FROM lancamentos) '
          'SELECT s FROM totais',
        ),
        startsWith('WITH totais'),
      );
      expect(
        validarSqlLeituraGastos(
          'SELECT "id" FROM "lancamentos"',
        ),
        'SELECT "id" FROM "lancamentos"',
      );
    });

    test('rejeita escrita, pragma, anexo, múltiplas consultas e tabelas proibidas', () {
      final invalidos = <String>[
        '',
        'INSERT INTO lancamentos(descricao, valor, data, tipo) VALUES (\'x\', 1, \'2027-01-01\', 1)',
        'UPDATE lancamentos SET valor = 0',
        'DELETE FROM lancamentos',
        'REPLACE INTO lancamentos(id) VALUES (1)',
        'DROP TABLE lancamentos',
        'ALTER TABLE lancamentos ADD COLUMN x TEXT',
        'CREATE TABLE x(a)',
        'ATTACH DATABASE \'x.db\' AS x',
        'PRAGMA table_info(lancamentos)',
        'VACUUM',
        'WITH x AS (SELECT 1) DELETE FROM lancamentos',
        'SELECT 1; DELETE FROM lancamentos',
        'SELECT 1; SELECT 2',
        'SELECT * FROM usuario',
        'SELECT * FROM preferencias',
        'SELECT * FROM sqlite_master',
        'SELECT * FROM sqlite_schema',
        'SELECT load_extension(\'x\')',
        'SELECT * FROM pragma_table_info(\'lancamentos\')',
        'WITH RECURSIVE x AS (SELECT 1 UNION ALL SELECT 2 FROM x) SELECT * FROM x',
      ];
      for (final sql in invalidos) {
        expect(
          () => validarSqlLeituraGastos(sql),
          throwsA(isA<SqlGastosInvalido>()),
          reason: sql,
        );
      }
    });
  });

  group('executarSqlLeituraGastos', () {
    late Database db;

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(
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
      final conta = (await db.query('contas', limit: 1)).first;
      for (var i = 1; i <= 3; i++) {
        await db.insert('lancamentos', {
          'descricao': 'Item $i',
          'valor': i * 1000,
          'data': '2027-01-0$i',
          'tipo': TipoLancamento.despesa.valor,
          'conta_id': conta['id'],
        });
      }
    });

    tearDown(() => db.close());

    test('retorna colunas, linhas e trunca no limite', () async {
      final r = await executarSqlLeituraGastos(
        db,
        'SELECT descricao, valor FROM lancamentos ORDER BY id',
        limiteLinhas: 2,
      );
      expect(r.colunas, ['descricao', 'valor']);
      expect(r.linhas, hasLength(2));
      expect(r.linhas.first, ['Item 1', 1000]);
      expect(r.totalLinhas, 3);
      expect(r.truncado, isTrue);
    });

    test('consulta sem linhas volta vazia', () async {
      final r = await executarSqlLeituraGastos(
        db,
        'SELECT descricao FROM lancamentos WHERE 1 = 0',
      );
      expect(r.vazio, isTrue);
      expect(r.colunas, isEmpty);
      expect(r.totalLinhas, 0);
    });

    test('nunca altera o banco', () async {
      final antes =
          (await db.rawQuery(
                'SELECT COUNT(*) AS n FROM lancamentos',
              )).first['n']
              as int;
      await executarSqlLeituraGastos(db, 'SELECT valor FROM lancamentos');
      expect(
        () => executarSqlLeituraGastos(db, 'DELETE FROM lancamentos'),
        throwsA(isA<SqlGastosInvalido>()),
      );
      final depois =
          (await db.rawQuery(
                'SELECT COUNT(*) AS n FROM lancamentos',
              )).first['n']
              as int;
      expect(depois, antes);
    });
  });

  group('formatação de resultado', () {
    test('reconhece colunas de dinheiro sem confundir contagens', () {
      expect(colunaPareceDinheiro('total_centavos'), isTrue);
      expect(colunaPareceDinheiro('valor'), isTrue);
      expect(colunaPareceDinheiro('valor_parcela'), isTrue);
      expect(colunaPareceDinheiro('total_parcelas'), isFalse);
      expect(colunaPareceDinheiro('ultima_parcela'), isFalse);
      expect(colunaPareceDinheiro('quantidade'), isFalse);
    });

    test('formata moeda, datas, números e nulo', () {
      expect(formatarCelulaGastos('total', 15000), formatarMoeda(15000));
      expect(formatarCelulaGastos('total', 150.0), formatarMoeda(15000));
      expect(formatarCelulaGastos('total_parcelas', 36), '36');
      expect(formatarCelulaGastos('data', '2029-03-30'), '30/03/2029');
      expect(formatarCelulaGastos('mes', '2026-12'), '12/2026');
      expect(formatarCelulaGastos('valor', null), '—');
    });

    test('descrição para o modelo inclui bruto e formatado', () {
      final linha = descreverLinhaGastos(
        ['total_centavos', 'ultima_parcela'],
        [170000, '2029-03-30'],
      );
      expect(linha, contains('170000'));
      expect(linha, contains(formatarMoeda(170000)));
      expect(linha, contains('2029-03-30'));
      expect(linha, contains('30/03/2029'));
    });
  });
}
