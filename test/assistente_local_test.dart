import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _DetectorFalso extends DetectorCapacidade {
  _DetectorFalso(this.resultado);
  final CapacidadeDispositivo resultado;

  @override
  Future<CapacidadeDispositivo> detectar() async => resultado;
}

Future<(Database, Repositorio)> _abrirBancoEmMemoria() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 5,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Teste');
      },
    ),
  );
  return (db, Repositorio(db));
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('CapacidadeDispositivo e trava de memoria (< 4 GB)', () {
    test('desabilita modelo local automaticamente em aparelho com menos de 4 GB', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 3000000000, // ~2,8 GB (aparelho de 3 GB)
            availRamBytes: 1200000000,
            freeStorageBytes: 8000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
      );
      await assistente.carregar();

      expect(assistente.capacidade.suportaModeloLocal, isFalse);
      expect(assistente.modeloLocalAtivo.value, isFalse);

      // Mesmo tentando ligar, permanece desabilitado
      await assistente.definirModeloLocalAtivo(true);
      expect(assistente.modeloLocalAtivo.value, isFalse);
    });

    test('permite habilitar modelo local em Android 64-bit com 6 GB e espaco livre', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 6000000000,
            availRamBytes: 2500000000,
            freeStorageBytes: 5000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
      );
      await assistente.carregar();

      expect(assistente.capacidade.suportaModeloLocal, isTrue);
      expect(assistente.capacidade.memoriaConfortavel, isTrue);
      expect(assistente.modeloLocalAtivo.value, isFalse);

      await assistente.definirModeloLocalAtivo(true);
      expect(assistente.modeloLocalAtivo.value, isTrue);
    });
  });

  group('Parser rapido pt-BR', () {
    late Database db;
    late Repositorio repo;
    late AssistenteLocal assistente;

    setUp(() async {
      final aberto = await _abrirBancoEmMemoria();
      db = aberto.$1;
      repo = aberto.$2;
      assistente = AssistenteLocal(repo);
    });

    tearDown(() => db.close());

    test('extrai valor, data relativa, cartao, parcelas e categoria', () {
      final rascunho = assistente.interpretarTextoRapido(
        'mercado 85,50 no Nubank ontem 2x',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 10,
            nome: 'Alimentação',
            tipo: TipoCategoria.despesa,
            icone: 'bi-cart3',
            cor: '#74bc8c',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Carteira')],
        cartoes: [Cartao(id: 2, nome: 'Nubank')],
      );

      expect(rascunho.tipo, TipoLancamento.despesa);
      expect(rascunho.valorCentavos, 8550);
      expect(rascunho.data, DateTime(2026, 12, 6));
      expect(rascunho.origemChave, 'cartao:2');
      expect(rascunho.categoriaId, 10);
      expect(rascunho.parcelas, 2);
      expect(rascunho.descricao, 'Mercado');
    });

    test('identifica receita e despesa fixa corretamente', () {
      final receita = assistente.interpretarTextoRapido(
        'recebi salário 5.200,00 hoje',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 20,
            nome: 'Salário',
            tipo: TipoCategoria.receita,
            icone: 'bi-cash',
            cor: '#58a876',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Conta Corrente')],
        cartoes: const [],
      );
      expect(receita.tipo, TipoLancamento.receita);
      expect(receita.valorCentavos, 520000);
      expect(receita.categoriaId, 20);

      final fixa = assistente.interpretarTextoRapido(
        'internet 119,90 fixa',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: const [],
        contas: const [],
        cartoes: const [],
      );
      expect(fixa.valorCentavos, 11990);
      expect(fixa.fixa, isTrue);
      expect(fixa.descricao, 'Internet');
    });
  });

  group('Historico, duplicidade e pulso mensal', () {
    test('sugere categoria/origem e detecta possivel duplicidade', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final contas = await repo.listarContas();
      final cats = await repo.listarTodasCategoriasAtivas();
      final catDespesa = cats.firstWhere((c) => c.tipo == TipoCategoria.despesa);

      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Uber aeroporto',
          valor: 4500,
          data: DateTime(2026, 12, 7),
          tipo: TipoLancamento.despesa,
          contaId: contas.first.id,
          categoriaId: catDespesa.id,
        ),
      );

      final assistente = AssistenteLocal(repo);
      final sug = await assistente.sugerirPorDescricao(
        'uber',
        tipo: TipoLancamento.despesa,
        categorias: cats,
        contas: contas,
        cartoes: const [],
      );

      expect(sug, isNotNull);
      expect(sug!.categoriaId, catDespesa.id);
      expect(sug.origemChave, 'conta:${contas.first.id}');

      final dup = await assistente.buscarPossivelDuplicidade(
        tipo: TipoLancamento.despesa,
        descricao: 'uber aeroporto',
        valorCentavos: 4500,
        data: DateTime(2026, 12, 7),
      );
      expect(dup, isNotNull);

      final naoDup = await assistente.buscarPossivelDuplicidade(
        tipo: TipoLancamento.despesa,
        descricao: 'uber aeroporto',
        valorCentavos: 5200,
        data: DateTime(2026, 12, 7),
      );
      expect(naoDup, isNull);
    });

    test('gera dica de atencao quando categoria passa da media dos meses anteriores', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final contas = await repo.listarContas();
      final cats = await repo.listarTodasCategoriasAtivas();
      final catDespesa = cats.firstWhere((c) => c.tipo == TipoCategoria.despesa);

      // Historico: R$ 200 em out e nov
      for (final mes in [10, 11]) {
        await repo.salvarLancamento(
          Lancamento(
            descricao: 'Gasto mensal',
            valor: 20000,
            data: DateTime(2026, mes, 5),
            tipo: TipoLancamento.despesa,
            contaId: contas.first.id,
            categoriaId: catDespesa.id,
          ),
        );
      }
      // Dezembro: R$ 350 (+75% acima da media)
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Gasto extra',
          valor: 35000,
          data: DateTime(2026, 12, 5),
          tipo: TipoLancamento.despesa,
          contaId: contas.first.id,
          categoriaId: catDespesa.id,
        ),
      );

      final assistente = AssistenteLocal(repo);
      final dica = await assistente.gerarPulsoMensal(DateTime(2026, 12, 7));

      expect(dica, isNotNull);
      expect(dica!.tom, TomDica.atencao);
      expect(dica.titulo, contains(catDespesa.nome));
    });
  });
}
