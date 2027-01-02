import 'package:sqflite/sqflite.dart';

import '../ui/util.dart';
import 'perguntas_gastos.dart';

/// Erro de validação da consulta gerada pela IA local.
class SqlGastosInvalido implements Exception {
  const SqlGastosInvalido(this.mensagem);
  final String mensagem;

  @override
  String toString() => mensagem;
}

class ResultadoConsultaGastos {
  const ResultadoConsultaGastos({
    required this.colunas,
    required this.linhas,
    required this.totalLinhas,
    required this.truncado,
  });

  final List<String> colunas;
  final List<List<Object?>> linhas;
  final int totalLinhas;
  final bool truncado;

  bool get vazio => linhas.isEmpty;
}

const _palavrasProibidas = {
  'insert',
  'update',
  'delete',
  'replace',
  'drop',
  'alter',
  'create',
  'attach',
  'detach',
  'pragma',
  'vacuum',
  'reindex',
  'analyze',
  'begin',
  'commit',
  'rollback',
  'savepoint',
  'release',
  'recursive',
  'explain',
  'load_extension',
  'writefile',
  'readfile',
  'edit',
  'fts3_tokenizer',
  'usuario',
  'preferencias',
};

/// Extrai a consulta SQL de uma resposta do modelo, descartando cercas de
/// markdown e texto ao redor. Null quando não há SQL nem quando o modelo
/// sinaliza que a pergunta não se aplica.
String? extrairSqlGastos(String resposta) {
  var texto = resposta.trim();
  if (texto.isEmpty) return null;
  if (texto.toUpperCase().contains('NAO_SE_APLICA')) return null;

  final bloco = RegExp(
    r'```(?:sql)?\s*([\s\S]*?)```',
    caseSensitive: false,
  ).firstMatch(texto);
  if (bloco != null) texto = bloco.group(1)!.trim();

  final inicio = RegExp(
    r'\b(select|with)\b',
    caseSensitive: false,
  ).firstMatch(texto);
  if (inicio == null) return null;
  texto = texto.substring(inicio.start);

  final fim = _indicePontoEVirgulaForaDeTexto(texto);
  if (fim >= 0) texto = texto.substring(0, fim);
  texto = texto.trim();
  return texto.isEmpty ? null : texto;
}

int _indicePontoEVirgulaForaDeTexto(String texto) {
  var i = 0;
  while (i < texto.length) {
    final c = texto[i];
    if (c == "'" || c == '"' || c == '`') {
      i++;
      while (i < texto.length) {
        if (texto[i] == c) {
          if (i + 1 < texto.length && texto[i + 1] == c) {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (c == '[') {
      i++;
      while (i < texto.length && texto[i] != ']') {
        i++;
      }
      i++;
      continue;
    }
    if (c == '-' && i + 1 < texto.length && texto[i + 1] == '-') {
      i += 2;
      while (i < texto.length && texto[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < texto.length && texto[i + 1] == '*') {
      i += 2;
      while (i + 1 < texto.length &&
          !(texto[i] == '*' && texto[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    if (c == ';') return i;
    i++;
  }
  return -1;
}

String _limparSqlParaValidacao(String sql) {
  final sb = StringBuffer();
  var i = 0;
  while (i < sql.length) {
    final c = sql[i];
    final next = i + 1 < sql.length ? sql[i + 1] : '';
    if (c == "'") {
      i++;
      while (i < sql.length) {
        if (sql[i] == "'") {
          if (i + 1 < sql.length && sql[i + 1] == "'") {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      sb.write(' ');
      continue;
    }
    if (c == '"' || c == '`' || c == '[') {
      final fecha = c == '[' ? ']' : c;
      i++;
      sb.write(' ');
      while (i < sql.length) {
        final ch = sql[i];
        if (ch == fecha) {
          if (fecha != ']' &&
              i + 1 < sql.length &&
              sql[i + 1] == fecha) {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        sb.write(ch);
        i++;
      }
      sb.write(' ');
      continue;
    }
    if (c == '-' && next == '-') {
      i += 2;
      while (i < sql.length && sql[i] != '\n') {
        i++;
      }
      sb.write(' ');
      continue;
    }
    if (c == '/' && next == '*') {
      i += 2;
      while (i + 1 < sql.length &&
          !(sql[i] == '*' && sql[i + 1] == '/')) {
        i++;
      }
      i = i + 2 <= sql.length ? i + 2 : sql.length;
      sb.write(' ');
      continue;
    }
    sb.write(c);
    i++;
  }
  return sb.toString();
}

/// Valida que [sqlBruta] é UMA consulta SELECT/WITH em tabelas financeiras do
/// app, sem comandos de escrita nem acesso a usuário/preferências. Retorna o
/// SQL normalizado (sem `;` final).
String validarSqlLeituraGastos(String sqlBruta) {
  var sql = sqlBruta.trim();
  if (sql.isEmpty) {
    throw const SqlGastosInvalido('Consulta vazia.');
  }
  if (sql.length > 4000) {
    throw const SqlGastosInvalido('Consulta muito longa.');
  }
  if (sql.endsWith(';')) {
    sql = sql.substring(0, sql.length - 1).trimRight();
  }
  final limpo = _limparSqlParaValidacao(sql).toLowerCase();
  if (limpo.contains(';')) {
    throw const SqlGastosInvalido('Apenas uma consulta por vez.');
  }
  final palavras = RegExp(
    r'[a-z0-9_]+',
  ).allMatches(limpo).map((m) => m.group(0)!).toList();
  if (palavras.isEmpty ||
      (palavras.first != 'select' && palavras.first != 'with')) {
    throw const SqlGastosInvalido('Use apenas SELECT.');
  }
  if (!palavras.contains('select')) {
    throw const SqlGastosInvalido('Use apenas SELECT.');
  }
  for (final palavra in palavras) {
    if (_palavrasProibidas.contains(palavra) ||
        palavra.startsWith('sqlite_') ||
        palavra.startsWith('pragma_')) {
      throw const SqlGastosInvalido('Comando não permitido.');
    }
  }
  if (sql.isEmpty) {
    throw const SqlGastosInvalido('Consulta vazia.');
  }
  return sql;
}

class _RollbackLeitura implements Exception {
  const _RollbackLeitura();
}

/// Executa a consulta em uma transação sempre revertida: mesmo que algo escape
/// da validação, nenhuma alteração fica gravada. Somente leitura por construção.
Future<ResultadoConsultaGastos> executarSqlLeituraGastos(
  Database db,
  String sqlBruta, {
  int limiteLinhas = 50,
}) async {
  final sql = validarSqlLeituraGastos(sqlBruta);
  final todas = <Map<String, Object?>>[];
  try {
    await db.transaction((txn) async {
      final r = await txn.rawQuery(sql);
      todas.addAll(r);
      throw const _RollbackLeitura();
    });
  } on _RollbackLeitura {
    // esperado: a transação só existe para garantir o rollback
  }
  final colunas = todas.isEmpty
      ? const <String>[]
      : todas.first.keys.toList(growable: false);
  final recorte = todas.take(limiteLinhas).toList(growable: false);
  return ResultadoConsultaGastos(
    colunas: colunas,
    linhas: [
      for (final linha in recorte)
        [for (final coluna in colunas) linha[coluna]],
    ],
    totalLinhas: todas.length,
    truncado: todas.length > limiteLinhas,
  );
}

String _normalizarColuna(String coluna) => normalizarTextoGastos(coluna)
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

final _regexValorExplicito = RegExp(r'\b(valor|preco|custo)\b');
final _regexContagem = RegExp(
  r'\b(qtd|quantidade|count|numero|parcelas?|meses|dias|vezes|itens|anos|registros|lancamentos)\b',
);
final _regexDinheiro = RegExp(
  r'\b(total|gasto|gastos|receita|receitas|despesa|despesas|saldo|fatura|faturas|pago|pagou|pagamento|pagamentos|media|montante|soma)\b',
);

bool colunaPareceDinheiro(String coluna) {
  final n = _normalizarColuna(coluna);
  if (_regexValorExplicito.hasMatch(n)) return true;
  if (_regexContagem.hasMatch(n)) return false;
  return _regexDinheiro.hasMatch(n);
}

String formatarCelulaGastos(String coluna, Object? valor) {
  if (valor == null) return '—';
  if (valor is String) {
    final isoData = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(valor);
    if (isoData != null) {
      return '${isoData.group(3)}/${isoData.group(2)}/${isoData.group(1)}';
    }
    final isoMes = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(valor);
    if (isoMes != null) {
      return '${isoMes.group(2)}/${isoMes.group(1)}';
    }
    return valor;
  }
  if (valor is int) {
    return colunaPareceDinheiro(coluna) ? formatarMoeda(valor) : '$valor';
  }
  if (valor is double) {
    if (colunaPareceDinheiro(coluna)) {
      return formatarMoeda((valor * 100).round());
    }
    if (valor == valor.roundToDouble()) return '${valor.round()}';
    return '$valor';
  }
  return '$valor';
}

/// Descrição de uma linha para o prompt do modelo, com valor bruto e, quando
/// diferente, o valor formatado (reais/data brasileira) para evitar que o
/// modelo precise converter centavos ou inverter datas.
String descreverLinhaGastos(List<String> colunas, List<Object?> linha) {
  final partes = <String>[];
  for (var i = 0; i < colunas.length; i++) {
    final bruto = linha[i] == null ? 'null' : '${linha[i]}';
    final formatado = formatarCelulaGastos(colunas[i], linha[i]);
    if (formatado == bruto) {
      partes.add('${colunas[i]}: $bruto');
    } else {
      partes.add('${colunas[i]}: $bruto ($formatado)');
    }
  }
  return partes.join('; ');
}
