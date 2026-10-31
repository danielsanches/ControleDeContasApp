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
      version: 4,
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
  }

  /// Usa um banco já aberto (testes).
  static void usar(Database db) => _db = db;

  /// Preferências do aparelho (ex.: tema). Não entram no backup.
  static Future<void> _criarPreferencias(Database db) => db.execute('''
      CREATE TABLE IF NOT EXISTS preferencias (
        chave TEXT PRIMARY KEY,
        valor TEXT NOT NULL
      )''');

  static Future<void> criarEsquema(Database db) async {
    await _criarPreferencias(db);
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
        fatura TEXT
      )''');
    await db.execute('CREATE INDEX ix_lanc_data ON lancamentos(data)');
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
