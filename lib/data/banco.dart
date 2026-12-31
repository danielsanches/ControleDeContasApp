import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';

const nomesCategoriasPadrao = {
  'Alimentação',
  'Assinaturas e serviços',
  'Bares e restaurantes',
  'Carro',
  'Casa',
  'Educação',
  'Saúde',
  'Salário',
  'Outras receitas',
};

class Banco {
  static Database? _db;

  static Future<Database> abrir() async {
    final existente = _db;
    if (existente != null) return existente;

    final caminho = kIsWeb
        ? 'contas.db'
        : p.join(await getDatabasesPath(), 'contas.db');
    final db = await openDatabase(
      caminho,
      version: 6,
      onCreate: (db, _) async {
        await criarEsquema(db);
        await semearPadrao(db, 'Usuário');
      },
      onUpgrade: (db, anterior, _) => migrar(db, anterior),
    );
    _db = db;
    return db;
  }

  /// Passos de atualização de versões antigas do banco.
  static Future<void> migrar(Database db, int anterior) async {
    if (anterior < 2) await _criarPreferencias(db);
    // v3: a função "transferência" foi removida do app.
    if (anterior < 3) await db.delete('lancamentos', where: 'tipo = 3');
    // v4: gasto de cartão passa a contar pela fatura (fechamento/vencimento).
    if (anterior < 4) {
      await db.execute('ALTER TABLE cartoes ADD COLUMN dia_fechamento INTEGER');
      await db.execute('ALTER TABLE cartoes ADD COLUMN dia_vencimento INTEGER');
      await db.execute('ALTER TABLE lancamentos ADD COLUMN fatura TEXT');
    }
    // v5: série e número da parcela em campos próprios (antes, a parcela ia
    // na descrição: "Notebook (2/12)"); meses excluídos de fixos.
    if (anterior < 5) {
      await db.execute('ALTER TABLE lancamentos ADD COLUMN parcela INTEGER');
      await db.execute('ALTER TABLE lancamentos ADD COLUMN serie INTEGER');
      await _criarRecorrenciasExcluidas(db);
      await _criarIndiceSerie(db);
      await atribuirSeries(db);
    }
    // v6: índices para consultas por data efetiva e exclusões de recorrência.
    if (anterior < 6) {
      await _criarIndiceDataEfetiva(db);
      await _criarIndiceRecorrenciasExcluidas(db);
    }
  }

  static Future<void> _criarIndiceSerie(Database db) => db.execute(
    'CREATE INDEX IF NOT EXISTS ix_lanc_serie ON lancamentos(serie)',
  );

  static Future<void> _criarIndiceDataEfetiva(Database db) => db.execute(
    'CREATE INDEX IF NOT EXISTS ix_lanc_data_efetiva '
    'ON lancamentos(COALESCE(fatura, data))',
  );

  static Future<void> _criarIndiceRecorrenciasExcluidas(Database db) =>
      db.execute(
        'CREATE INDEX IF NOT EXISTS ix_rec_excl_serie_mes '
        'ON recorrencias_excluidas(serie, mes)',
      );

  /// Dá série (e número da parcela) a fixos e parcelas que ainda não têm:
  /// dados de versões antigas e de backups sem esses campos.
  /// Fixos: mesma série se tipo, descrição, origem e categoria iguais.
  /// Parcelas: tira "(n/total)" da descrição; mesma série se, além disso,
  /// o total e o mês da 1ª parcela baterem. Parcela sem o sufixo fica avulsa.
  static Future<void> atribuirSeries(DatabaseExecutor db) async {
    final linhas = await db.query(
      'lancamentos',
      where: 'serie IS NULL AND (despesa_fixa = 1 OR parcelas > 1)',
      orderBy: 'data, id',
    );
    if (linhas.isEmpty) return;
    final max = await db.rawQuery(
      'SELECT COALESCE(MAX(serie), 0) AS m FROM lancamentos',
    );
    var proxima = (max.first['m'] as int) + 1;
    final series = <String, int>{};
    final batch = db.batch();

    for (final r in linhas) {
      final origem =
          '${r['tipo']}|${r['conta_id']}|${r['cartao_id']}|${r['categoria_id']}';
      var descricao = r['descricao'] as String;
      int? parcela;
      final String chave;
      if (r['despesa_fixa'] == 1) {
        chave = 'f|$origem|${descricao.trim().toLowerCase()}';
      } else {
        final total = r['parcelas'] as int;
        (descricao, parcela) = separarParcela(descricao, total);
        if (parcela == null) continue;
        final data = DateTime.parse(r['data'] as String);
        final inicio = data.year * 12 + data.month - parcela;
        chave = 'p|$origem|${descricao.toLowerCase()}|$total|$inicio';
      }
      batch.update(
        'lancamentos',
        {
          'serie': series.putIfAbsent(chave, () => proxima++),
          'parcela': parcela,
          'descricao': descricao,
        },
        where: 'id = ?',
        whereArgs: [r['id']],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Usa um banco já aberto (testes).
  static void usar(Database db) => _db = db;

  /// Preferências do aparelho (ex.: tema). Não entram no backup.
  static Future<void> _criarPreferencias(Database db) => db.execute('''
      CREATE TABLE IF NOT EXISTS preferencias (
        chave TEXT PRIMARY KEY,
        valor TEXT NOT NULL
      )''');

  /// Meses ('AAAA-MM') excluídos de uma série de fixos, para não serem
  /// recriados. Com [proximos], vale também para os meses seguintes (série
  /// encerrada).
  static Future<void> _criarRecorrenciasExcluidas(Database db) => db.execute('''
      CREATE TABLE IF NOT EXISTS recorrencias_excluidas (
        serie INTEGER NOT NULL,
        mes TEXT NOT NULL,
        proximos INTEGER NOT NULL DEFAULT 0
      )''');

  static Future<void> criarEsquema(Database db) async {
    await _criarPreferencias(db);
    await _criarRecorrenciasExcluidas(db);
    await db.execute('''
      CREATE TABLE usuario (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        nome_exibicao TEXT NOT NULL,
        email TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE contas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        saldo_inicial INTEGER NOT NULL DEFAULT 0,
        arquivada INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE cartoes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        cor TEXT NOT NULL DEFAULT '#f97316',
        arquivado INTEGER NOT NULL DEFAULT 0,
        dia_fechamento INTEGER,
        dia_vencimento INTEGER
      )''');
    await db.execute('''
      CREATE TABLE categorias (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        tipo INTEGER NOT NULL,
        icone TEXT NOT NULL DEFAULT 'bi-tag',
        cor TEXT NOT NULL DEFAULT '#6366f1',
        pai_id INTEGER,
        arquivada INTEGER NOT NULL DEFAULT 0,
        eh_padrao INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE lancamentos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        descricao TEXT NOT NULL,
        valor INTEGER NOT NULL,
        data TEXT NOT NULL,
        tipo INTEGER NOT NULL,
        conta_id INTEGER,
        cartao_id INTEGER,
        categoria_id INTEGER,
        observacao TEXT,
        confirmado INTEGER NOT NULL DEFAULT 1,
        despesa_fixa INTEGER NOT NULL DEFAULT 0,
        parcelas INTEGER,
        fatura TEXT,
        parcela INTEGER,
        serie INTEGER
      )''');
    await db.execute('CREATE INDEX ix_lanc_data ON lancamentos(data)');
    await _criarIndiceSerie(db);
    await _criarIndiceDataEfetiva(db);
    await _criarIndiceRecorrenciasExcluidas(db);
  }

  /// Cria usuário, conta e categorias iniciais (mesmos padrões do sistema web).
  static Future<void> semearPadrao(DatabaseExecutor db, String nome) async {
    await db.insert('usuario', {'id': 1, 'nome_exibicao': nome, 'email': ''});
    await db.insert('contas', Conta(nome: nome).paraMapa());

    const despesas = [
      ('Alimentação', 'bi-egg-fried', '#ec4899'),
      ('Assinaturas e serviços', 'bi-credit-card', '#8b5cf6'),
      ('Bares e restaurantes', 'bi-cup-straw', '#1e40af'),
      ('Carro', 'bi-car-front', '#f97316'),
      ('Casa', 'bi-house', '#6366f1'),
      ('Educação', 'bi-mortarboard', '#7c3aed'),
      ('Saúde', 'bi-heart-pulse', '#ef4444'),
    ];
    for (final (nomeCat, icone, cor) in despesas) {
      await db.insert(
        'categorias',
        Categoria(
          nome: nomeCat,
          tipo: TipoCategoria.despesa,
          icone: icone,
          cor: cor,
          ehPadrao: true,
        ).paraMapa(),
      );
    }
    await db.insert(
      'categorias',
      Categoria(
        nome: 'Salário',
        tipo: TipoCategoria.receita,
        icone: 'bi-star',
        cor: '#14b8a6',
        ehPadrao: true,
      ).paraMapa(),
    );
    await db.insert(
      'categorias',
      Categoria(
        nome: 'Outras receitas',
        tipo: TipoCategoria.receita,
        icone: 'bi-chat-dots',
        cor: '#14b8a6',
        ehPadrao: true,
      ).paraMapa(),
    );
  }
}
