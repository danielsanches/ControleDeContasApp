enum TipoLancamento {
  despesa(1, 'Despesa'),
  receita(2, 'Receita');

  const TipoLancamento(this.valor, this.nome);
  final int valor;
  final String nome;

  static TipoLancamento deValor(int v) =>
      TipoLancamento.values.firstWhere((t) => t.valor == v);

  /// Nome usado no JSON de backup (igual ao enum do sistema web).
  String get nomeBackup => switch (this) {
    TipoLancamento.despesa => 'Despesa',
    TipoLancamento.receita => 'Receita',
  };

  static TipoLancamento deNomeBackup(String n) =>
      TipoLancamento.values.firstWhere((t) => t.nomeBackup == n);
}

enum TipoCategoria {
  despesa(1, 'Despesa'),
  receita(2, 'Receita');

  const TipoCategoria(this.valor, this.nome);
  final int valor;
  final String nome;

  static TipoCategoria deValor(int v) =>
      TipoCategoria.values.firstWhere((t) => t.valor == v);

  static TipoCategoria deNomeBackup(String n) =>
      TipoCategoria.values.firstWhere((t) => t.nome == n);
}

class Usuario {
  Usuario({required this.nomeExibicao, required this.email});
  String nomeExibicao;
  String email;
}

class Conta {
  Conta({
    this.id,
    required this.nome,
    this.saldoInicial = 0,
    this.arquivada = false,
  });
  int? id;
  String nome;
  int saldoInicial; // centavos
  bool arquivada;

  factory Conta.deMapa(Map<String, Object?> m) => Conta(
    id: m['id'] as int,
    nome: m['nome'] as String,
    saldoInicial: m['saldo_inicial'] as int,
    arquivada: m['arquivada'] == 1,
  );

  Map<String, Object?> paraMapa() => {
    'nome': nome,
    'saldo_inicial': saldoInicial,
    'arquivada': arquivada ? 1 : 0,
  };
}

class Cartao {
  Cartao({
    this.id,
    required this.nome,
    this.cor = '#f97316',
    this.arquivado = false,
    this.diaFechamento,
    this.diaVencimento,
  });
  int? id;
  String nome;
  String cor;
  bool arquivado;

  /// Dia do mês em que a fatura fecha e em que vence (opcionais, 1 a 31).
  /// Sem eles, o gasto do cartão conta na data da compra.
  int? diaFechamento;
  int? diaVencimento;

  bool get temFatura => diaFechamento != null && diaVencimento != null;

  factory Cartao.deMapa(Map<String, Object?> m) => Cartao(
    id: m['id'] as int,
    nome: m['nome'] as String,
    cor: m['cor'] as String,
    arquivado: m['arquivado'] == 1,
    diaFechamento: m['dia_fechamento'] as int?,
    diaVencimento: m['dia_vencimento'] as int?,
  );

  Map<String, Object?> paraMapa() => {
    'nome': nome,
    'cor': cor,
    'arquivado': arquivado ? 1 : 0,
    'dia_fechamento': diaFechamento,
    'dia_vencimento': diaVencimento,
  };
}

class Categoria {
  Categoria({
    this.id,
    required this.nome,
    required this.tipo,
    this.icone = 'bi-tag',
    this.cor = '#6366f1',
    this.paiId,
    this.arquivada = false,
    this.ehPadrao = false,
  });
  int? id;
  String nome;
  TipoCategoria tipo;
  String icone;
  String cor;
  int? paiId;
  bool arquivada;
  bool ehPadrao;
  List<Categoria> subcategorias = [];

  factory Categoria.deMapa(Map<String, Object?> m) => Categoria(
    id: m['id'] as int,
    nome: m['nome'] as String,
    tipo: TipoCategoria.deValor(m['tipo'] as int),
    icone: m['icone'] as String,
    cor: m['cor'] as String,
    paiId: m['pai_id'] as int?,
    arquivada: m['arquivada'] == 1,
    ehPadrao: m['eh_padrao'] == 1,
  );

  Map<String, Object?> paraMapa() => {
    'nome': nome,
    'tipo': tipo.valor,
    'icone': icone,
    'cor': cor,
    'pai_id': paiId,
    'arquivada': arquivada ? 1 : 0,
    'eh_padrao': ehPadrao ? 1 : 0,
  };
}

class Lancamento {
  Lancamento({
    this.id,
    this.descricao = '',
    this.valor = 0,
    DateTime? data,
    this.tipo = TipoLancamento.despesa,
    this.contaId,
    this.cartaoId,
    this.categoriaId,
    this.observacao,
    this.confirmado = true,
    this.despesaFixa = false,
    this.parcelas,
    this.parcela,
    this.serie,
    this.fatura,
  }) : data = data ?? DateTime.now();

  int? id;
  String descricao;
  int valor; // centavos
  DateTime data;
  TipoLancamento tipo;
  int? contaId;
  int? cartaoId;
  int? categoriaId;
  String? observacao;
  bool confirmado;
  bool despesaFixa;

  /// Total de parcelas (compra parcelada).
  int? parcelas;

  /// Número desta parcela (1..[parcelas]).
  int? parcela;

  /// Série a que pertence (todas as ocorrências de um fixo ou as parcelas de
  /// uma compra). Null em lançamento avulso.
  int? serie;

  /// Vencimento da fatura em que a compra de cartão entra. Quando preenchido,
  /// é a data usada nos totais mensais (como o pagamento da fatura); senão, [data].
  DateTime? fatura;

  /// Data que define em qual mês o lançamento conta nos totais.
  DateTime get dataEfetiva => fatura ?? data;

  /// "2/12" numa parcela; null nos demais.
  String? get numeroParcela =>
      parcela != null && parcelas != null ? '$parcela/$parcelas' : null;

  /// Descrição com o número da parcela, ex.: "Notebook (2/12)".
  String get descricaoExibicao {
    final n = numeroParcela;
    return n == null ? descricao : '$descricao ($n)';
  }

  Lancamento copiar() => Lancamento(
    id: id,
    descricao: descricao,
    valor: valor,
    data: data,
    tipo: tipo,
    contaId: contaId,
    cartaoId: cartaoId,
    categoriaId: categoriaId,
    observacao: observacao,
    confirmado: confirmado,
    despesaFixa: despesaFixa,
    parcelas: parcelas,
    parcela: parcela,
    serie: serie,
    fatura: fatura,
  );

  factory Lancamento.deMapa(Map<String, Object?> m) => Lancamento(
    id: m['id'] as int,
    descricao: m['descricao'] as String,
    valor: m['valor'] as int,
    data: DateTime.parse(m['data'] as String),
    tipo: TipoLancamento.deValor(m['tipo'] as int),
    contaId: m['conta_id'] as int?,
    cartaoId: m['cartao_id'] as int?,
    categoriaId: m['categoria_id'] as int?,
    observacao: m['observacao'] as String?,
    confirmado: m['confirmado'] == 1,
    despesaFixa: m['despesa_fixa'] == 1,
    parcelas: m['parcelas'] as int?,
    parcela: m['parcela'] as int?,
    serie: m['serie'] as int?,
    fatura: m['fatura'] == null ? null : DateTime.parse(m['fatura'] as String),
  );

  Map<String, Object?> paraMapa() => {
    'descricao': descricao,
    'valor': valor,
    'data': formatarDataIso(data),
    'tipo': tipo.valor,
    'conta_id': contaId,
    'cartao_id': cartaoId,
    'categoria_id': categoriaId,
    'observacao': observacao,
    'confirmado': confirmado ? 1 : 0,
    'despesa_fixa': despesaFixa ? 1 : 0,
    'parcelas': parcelas,
    'parcela': parcela,
    'serie': serie,
    'fatura': fatura == null ? null : formatarDataIso(fatura!),
  };
}

final _sufixoParcela = RegExp(r'^(.*) \((\d+)/(\d+)\)$');

/// Separa "Notebook (2/12)" em ("Notebook", 2), se o total bater com
/// [parcelas]. Sem sufixo válido, devolve a descrição e null.
(String, int?) separarParcela(String descricao, int? parcelas) {
  final m = _sufixoParcela.firstMatch(descricao.trim());
  if (m == null || parcelas == null || int.parse(m.group(3)!) != parcelas) {
    return (descricao, null);
  }
  final n = int.parse(m.group(2)!);
  if (n < 1 || n > parcelas) return (descricao, null);
  return (m.group(1)!.trim(), n);
}

String formatarDataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Item exibido na lista de lançamentos.
class LancamentoItem {
  LancamentoItem({
    required this.lancamento,
    required this.icone,
    required this.cor,
    this.categoriaNome,
    this.contaNome,
    this.subDescricao,
  });
  final Lancamento lancamento;
  final String icone;
  final String cor;
  final String? categoriaNome;
  final String? contaNome;
  final String? subDescricao;
}

class ResumoMensal {
  ResumoMensal({
    this.saldoAnterior = 0,
    int? saldoAnteriorPrevisto,
    this.receitaRealizada = 0,
    this.receitaPrevista = 0,
    this.despesaRealizada = 0,
    this.despesaPrevista = 0,
  }) : saldoAnteriorPrevisto = saldoAnteriorPrevisto ?? saldoAnterior;
  final int saldoAnterior;
  final int saldoAnteriorPrevisto;
  final int receitaRealizada;
  final int receitaPrevista;
  final int despesaRealizada;
  final int despesaPrevista;

  int get saldo => saldoAnterior + receitaRealizada - despesaRealizada;
  int get previsto => saldoAnteriorPrevisto + receitaPrevista - despesaPrevista;
}

class LancamentosMes {
  LancamentosMes({required this.itens, required this.resumo});
  final List<LancamentoItem> itens;
  final ResumoMensal resumo;
}

// ---- Relatórios ----

class RelLancamento {
  RelLancamento(this.descricao, this.valor);
  final String descricao;
  final int valor;
}

class RelSubItem {
  RelSubItem({
    this.id,
    required this.nome,
    required this.icone,
    required this.cor,
    required this.valor,
    this.ehCategoriaPai = false,
    required this.lancamentos,
  });
  final int? id;
  final String nome;
  final String icone;
  final String cor;
  final int valor;
  final bool ehCategoriaPai;
  final List<RelLancamento> lancamentos;
}

class RelCategoria {
  RelCategoria({
    required this.id,
    required this.nome,
    required this.icone,
    required this.cor,
    required this.valor,
    required this.percentual,
    required this.subItens,
  });
  final int id;
  final String nome;
  final String icone;
  final String cor;
  final int valor;
  final double percentual;
  final List<RelSubItem> subItens;
}

class RelSerie {
  RelSerie(this.nome, this.cor, this.valores);
  final String nome;
  final String cor;
  final List<int> valores;
}

class RelGrafico {
  RelGrafico(this.labels, this.series);
  final List<String> labels;
  final List<RelSerie> series;
}

class RelEvolucao {
  RelEvolucao(this.diario, this.semanal, this.mensal);
  final RelGrafico diario;
  final RelGrafico semanal;
  final RelGrafico mensal;
}

/// Data usada para contar os gastos de cartão nos relatórios.
enum BaseCartao {
  /// Mês do vencimento da fatura (padrão).
  fatura,

  /// Data da compra (cada parcela, pela sua própria data).
  compra,
}

class RelFiltros {
  RelFiltros({
    this.categoriaPaiId,
    this.subCategoriaId,
    this.cartaoId,
    this.confirmado,
    this.baseCartao = BaseCartao.fatura,
    this.dataInicio,
    this.dataFim,
  });
  BaseCartao baseCartao;
  int? categoriaPaiId;
  int? subCategoriaId;
  int? cartaoId;

  /// null = todos; true = pago; false = pendente.
  bool? confirmado;
  DateTime? dataInicio;
  DateTime? dataFim;

  bool get temPeriodo => dataInicio != null && dataFim != null;

  /// Cópia para edição (o painel de filtros só grava ao tocar em Aplicar).
  RelFiltros copia() => RelFiltros(
    categoriaPaiId: categoriaPaiId,
    subCategoriaId: subCategoriaId,
    cartaoId: cartaoId,
    confirmado: confirmado,
    baseCartao: baseCartao,
    dataInicio: dataInicio,
    dataFim: dataFim,
  );

  void copiarDe(RelFiltros outro) {
    categoriaPaiId = outro.categoriaPaiId;
    subCategoriaId = outro.subCategoriaId;
    cartaoId = outro.cartaoId;
    confirmado = outro.confirmado;
    baseCartao = outro.baseCartao;
    dataInicio = outro.dataInicio;
    dataFim = outro.dataFim;
  }
}

class Relatorio {
  Relatorio({
    required this.despesas,
    required this.receitas,
    required this.totalDespesas,
    required this.totalReceitas,
    required this.evolucaoDespesas,
    required this.evolucaoReceitas,
  });
  final List<RelCategoria> despesas;
  final List<RelCategoria> receitas;
  final int totalDespesas;
  final int totalReceitas;
  final RelEvolucao evolucaoDespesas;
  final RelEvolucao evolucaoReceitas;

  int get saldoLiquido => totalReceitas - totalDespesas;
}

int _diasNoMes(int ano, int mes) => DateTime(ano, mes + 1, 0).day;

/// Vencimento da fatura em que uma compra feita em [data] entra, ou null se o
/// cartão não tem fechamento/vencimento configurados.
///
/// Compras até o dia de fechamento entram na fatura que fecha naquele mês;
/// depois, na seguinte. Se o vencimento é depois do fechamento, vence no mesmo
/// mês; senão, no mês seguinte (ex.: fecha dia 30, vence dia 10).
DateTime? faturaDe(Cartao cartao, DateTime data) {
  final fecha = cartao.diaFechamento;
  final vence = cartao.diaVencimento;
  if (fecha == null || vence == null) return null;

  var mesFechamento = DateTime(data.year, data.month, 1);
  if (data.day > fecha.clamp(1, _diasNoMes(data.year, data.month))) {
    mesFechamento = DateTime(data.year, data.month + 1, 1);
  }
  final mesVencimento = vence > fecha
      ? mesFechamento
      : DateTime(mesFechamento.year, mesFechamento.month + 1, 1);
  return DateTime(
    mesVencimento.year,
    mesVencimento.month,
    vence.clamp(1, _diasNoMes(mesVencimento.year, mesVencimento.month)),
  );
}

/// Vencimento da fatura [meses] após [faturaBase], preservando o dia de
/// vencimento do cartão (limitado ao último dia de cada mês).
DateTime faturaDeslocada(Cartao cartao, DateTime faturaBase, int meses) {
  final alvo = DateTime(faturaBase.year, faturaBase.month + meses, 1);
  final diaBase = cartao.diaVencimento ?? faturaBase.day;
  return DateTime(
    alvo.year,
    alvo.month,
    diaBase.clamp(1, _diasNoMes(alvo.year, alvo.month)),
  );
}

/// Data de fechamento da fatura que vence em [vencimento].
DateTime fechamentoDaFatura(Cartao cartao, DateTime vencimento) {
  final fecha = cartao.diaFechamento!;
  final vence = cartao.diaVencimento!;
  final mes = vence > fecha
      ? DateTime(vencimento.year, vencimento.month, 1)
      : DateTime(vencimento.year, vencimento.month - 1, 1);
  return DateTime(
    mes.year,
    mes.month,
    fecha.clamp(1, _diasNoMes(mes.year, mes.month)),
  );
}

/// Calcula a nova data de fatura ao mover [lancamento] em [meses]
/// (+1 = próxima fatura, -1 = fatura anterior), preservando a data da compra.
/// Para cartões sem fechamento/vencimento, devolve null quando o mês alvo
/// coincide com o mês da compra.
DateTime? deslocarFatura(Lancamento lancamento, Cartao? cartao, int meses) {
  final base = lancamento.dataEfetiva;
  final alvoMes = DateTime(base.year, base.month + meses, 1);
  final ultimoDia = _diasNoMes(alvoMes.year, alvoMes.month);
  if (cartao?.diaVencimento != null) {
    return DateTime(
      alvoMes.year,
      alvoMes.month,
      cartao!.diaVencimento!.clamp(1, ultimoDia),
    );
  }
  if (cartao?.temFatura != true &&
      alvoMes.year == lancamento.data.year &&
      alvoMes.month == lancamento.data.month) {
    return null;
  }
  return DateTime(alvoMes.year, alvoMes.month, base.day.clamp(1, ultimoDia));
}
