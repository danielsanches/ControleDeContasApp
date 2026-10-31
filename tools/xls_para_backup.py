#!/usr/bin/env python3
"""Converte a planilha de movimentacoes (.xls) em um backup JSON do Contas Simples.

Uso:
    pip install xlrd
    python tools/xls_para_backup.py movimentacoes.xls backup_importacao.json

Depois, no app: Mais > Backup e restauracao > Escolher arquivo.
ATENCAO: restaurar SUBSTITUI todos os dados atuais do app.

Layout esperado (uma linha de cabecalho por aba):
  * 1a aba  = conta. Colunas: Data | Descricao | Categoria | Valor | Situacao | Tags | Info
  * demais  = cartoes (nome da aba = nome do cartao).
              Colunas: Data | Descricao | Categoria | Valor | Fatura | Tags | Info

Fatura: cada compra de cartao recebe o mes da fatura (coluna "Fatura", ex. Fevereiro/2023).
O app conta o gasto do cartao nesse mes, como o app de origem (que conta ao pagar a fatura).

Regras para nao duplicar valores:
  * "Pagamento de fatura" na conta, quando o valor fecha com o total de alguma fatura de
    uma aba de cartao, e ignorado (as compras ja entram detalhadas pelo cartao).
    Pagamentos sem aba correspondente (ex.: um cartao sem detalhamento) sao mantidos.
  * Linhas de cartao sem categoria cuja descricao comeca com "Fatura" sao totais
    da propria planilha e tambem sao ignoradas.
"""
import argparse
import collections
import datetime
import json
import re
import sys

import xlrd

PALETA = ["#ec4899", "#f43f5e", "#ef4444", "#f97316", "#eab308", "#84cc16",
          "#22c55e", "#14b8a6", "#06b6d4", "#3b82f6", "#1e40af", "#6366f1",
          "#7c3aed", "#8b5cf6", "#a855f7", "#64748b"]

PADRAO = {  # nome -> (icone, cor)
    "Alimentação": ("bi-egg-fried", "#ec4899"),
    "Assinaturas e serviços": ("bi-credit-card", "#8b5cf6"),
    "Bares e restaurantes": ("bi-cup-straw", "#1e40af"),
    "Carro": ("bi-car-front", "#f97316"),
    "Casa": ("bi-house", "#6366f1"),
    "Educação": ("bi-mortarboard", "#7c3aed"),
    "Saúde": ("bi-heart-pulse", "#ef4444"),
    "Salário": ("bi-star", "#14b8a6"),
    "Outras receitas": ("bi-chat-dots", "#14b8a6"),
}

# Grupos (categoria pai -> palavras-chave no nome das subcategorias).
# A planilha nao tem hierarquia; aqui as categorias soltas viram subcategorias.
# Para agrupar mais (ex. "Casa": ["energia", "agua", "internet"]), acrescente aqui.
GRUPOS = {
    "Carro": ["manuten", "combust", "seguro", "ipva"],
}

# Subcategorias por nome exato (minusculas) -> grupo. Palpite pelos nomes.
SUBS = {
    "Alimentação": ["mercado", "almoço", "lanches", "churrasco", "bares e restaurantes"],
    "Casa": ["energia", "agua", "internet", "moveis", "reforma"],
    "Lazer e hobbies": ["bicileta", "jogos"],
    "Saúde": ["cuidados pessoais"],
    "Educação": ["material escolar"],
}

# Palavras-chave -> (icone, cor), para categorias que nao sao padrao.
PALAVRAS = [
    ("combust", ("bi-fuel-pump", "#f97316")),
    ("manuten", ("bi-wrench", "#f97316")),
    ("seguro", ("bi-shield-check", "#3b82f6")),
    ("ipva", ("bi-shield-check", "#3b82f6")),
    ("tecnolog", ("bi-phone", "#3b82f6")),
    ("bici", ("bi-bicycle", "#22c55e")),
    ("fam", ("bi-people", "#ec4899")),
    ("trabalho", ("bi-briefcase", "#64748b")),
    ("movei", ("bi-building", "#a855f7")),
    ("outros", ("bi-three-dots", "#64748b")),
    ("energia", ("bi-lightbulb", "#eab308")),
    ("lazer", ("bi-controller", "#06b6d4")),
    ("fatura", ("bi-credit-card", "#64748b")),
    ("presente", ("bi-gift", "#f43f5e")),
    ("investiment", ("bi-graph-up-arrow", "#22c55e")),
    ("agua", ("bi-droplet", "#06b6d4")),
    ("internet", ("bi-wifi", "#3b82f6")),
    ("lanche", ("bi-cup-hot", "#f97316")),
    ("reforma", ("bi-tools", "#f97316")),
    ("compras", ("bi-bag", "#ec4899")),
    ("roupa", ("bi-bag-heart", "#a855f7")),
    ("pet", ("bi-paw", "#84cc16")),
    ("almo", ("bi-egg-fried", "#ec4899")),
    ("mercado", ("bi-cart3", "#22c55e")),
    ("financ", ("bi-bank", "#1e40af")),
    ("vale", ("bi-cash", "#14b8a6")),
    ("cuidados", ("bi-scissors", "#a855f7")),
    ("churrasco", ("bi-cake2", "#ef4444")),
    ("jogo", ("bi-dice-5", "#8b5cf6")),
    ("material", ("bi-book", "#7c3aed")),
]

MESES = {"janeiro": 1, "fevereiro": 2, "março": 3, "marco": 3, "abril": 4, "maio": 5,
         "junho": 6, "julho": 7, "agosto": 8, "setembro": 9, "outubro": 10,
         "novembro": 11, "dezembro": 12}


def fatura_iso(texto):
    """'Fevereiro/2023' -> '2023-02-01' (None se nao reconhecer)."""
    partes = str(texto).split("/")
    if len(partes) != 2 or partes[0].strip().lower() not in MESES or not partes[1].strip().isdigit():
        return None
    return "%s-%02d-01" % (partes[1].strip(), MESES[partes[0].strip().lower()])


CORES_CARTAO = ["#f97316", "#7c3aed", "#3b82f6", "#22c55e", "#ef4444", "#06b6d4"]


def limpar(texto):
    return re.sub(r"\s+", " ", str(texto)).strip()


def data_iso(texto):
    d = datetime.datetime.strptime(str(texto).strip(), "%d.%m.%Y")
    return d.strftime("%Y-%m-%dT00:00:00")


def estilo(nome, indice):
    if nome in PADRAO:
        return PADRAO[nome]
    baixo = nome.lower()
    for chave, par in PALAVRAS:
        if chave in baixo:
            return par
    return ("bi-tag", PALETA[indice % len(PALETA)])


def ler_abas(caminho):
    wb = xlrd.open_workbook(caminho)
    abas = []
    for sh in wb.sheets():
        linhas = [[c.value for c in sh.row(r)] for r in range(1, sh.nrows)]
        abas.append((sh.name.strip(), linhas))
    if len(abas) < 1:
        sys.exit("Planilha sem abas.")
    return abas


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("xls")
    ap.add_argument("saida")
    ap.add_argument("--hoje", help="AAAA-MM-DD: compras de cartao apos esta data ficam pendentes")
    args = ap.parse_args()

    hoje = datetime.datetime.strptime(args.hoje, "%Y-%m-%d") if args.hoje else datetime.datetime.now()
    abas = ler_abas(args.xls)
    nome_conta, linhas_conta = abas[0]
    abas_cartao = abas[1:]

    # Total de cada fatura por cartao, para detectar pagamentos duplicados.
    totais_fatura = set()
    por_cartao_mes = {}  # (cartao em minusculas, "AAAA-MM") -> total da fatura
    for nome_cartao, linhas in abas_cartao:
        soma = collections.defaultdict(float)
        for r in linhas:
            if limpar(r[2]) or not limpar(r[1]).lower().startswith("fatura"):
                soma[str(r[4])] += r[3]
        totais_fatura.update(round(v, 2) for v in soma.values())
        for rotulo, total in soma.items():
            iso = fatura_iso(rotulo)
            if iso:
                por_cartao_mes[(nome_cartao.lower(), iso[:7])] = total

    def duplicado(valor):
        return any(abs(t - valor) < 0.05 for t in totais_fatura)

    def fatura_da_descricao(desc):
        """'Pagamento de fatura - BB - Fevereiro de 2023' -> (cartao, 'AAAA-MM') se existir na planilha."""
        partes = [p.strip() for p in desc.split(" - ")]
        if len(partes) < 3:
            return None
        palavras = partes[-1].lower().replace(" de ", " ").split()
        if len(palavras) != 2 or palavras[0] not in MESES or not palavras[1].isdigit():
            return None
        chave = (partes[1].lower(), "%s-%02d" % (palavras[1], MESES[palavras[0]]))
        return chave if chave in por_cartao_mes else None

    brutos = []  # (data, descricao, categoria, valor, confirmado, conta, cartao, observacao, fatura)
    ignorados = collections.Counter()

    for r in linhas_conta:
        cat = limpar(r[2])
        desc = limpar(r[1])
        if desc.lower().startswith("pagamento de fatura"):
            valor = float(r[3])
            if duplicado(valor):
                ignorados["pagamento de fatura duplicado (compras ja detalhadas nos cartoes)"] += 1
                continue
            chave = fatura_da_descricao(desc)
            if chave:  # mesma fatura, valor um pouco diferente: lanca so a diferenca
                ignorados["pagamento de fatura de valor diferente do detalhado (mantida a diferenca)"] += 1
                diferenca = round(abs(valor) - abs(por_cartao_mes[chave]), 2)
                if abs(diferenca) >= 0.01:
                    brutos.append((r[0], "Ajuste da fatura %s %s" % (chave[0].upper(), chave[1]),
                                   "Outros" if diferenca > 0 else "Outras receitas",
                                   -diferenca,  # pagou a mais = despesa; a menos = receita
                                   True, nome_conta, None, "Diferenca entre o pagamento e o detalhado", None))
                continue
        obs = limpar(r[5]) if limpar(r[5]) else None
        brutos.append((r[0], limpar(r[1]), cat, float(r[3]), limpar(r[4]).lower() == "pago",
                       nome_conta, None, obs, None))

    for cartao, linhas in abas_cartao:
        for r in linhas:
            cat = limpar(r[2])
            if not cat and limpar(r[1]).lower().startswith("fatura"):
                ignorados["total de fatura da propria planilha"] += 1
                continue
            partes = []
            if limpar(r[4]):
                partes.append("Fatura " + limpar(r[4]))
            if limpar(r[5]):
                partes.append("tag: " + limpar(r[5]))
            if limpar(r[6]):
                partes.append(limpar(r[6]))
            confirmado = datetime.datetime.strptime(str(r[0]).strip(), "%d.%m.%Y") <= hoje
            brutos.append((r[0], limpar(r[1]), cat, float(r[3]), confirmado,
                           None, cartao, " • ".join(partes) or None, fatura_iso(r[4])))

    # Tipo de cada categoria pelo sinal dos valores.
    uso = collections.defaultdict(lambda: [0, 0])
    for _, _, cat, valor, *_ in brutos:
        if cat:
            uso[cat][0 if valor > 0 else 1] += 1
    tipo_cat = {c: ("Receita" if pos > 0 and neg == 0 else "Despesa") for c, (pos, neg) in uso.items()}
    tipo_cat.setdefault("Outras receitas", "Receita")
    tipo_cat.setdefault("Outros", "Despesa")

    lancamentos = []
    ajustes = 0
    for data, desc, cat, valor, confirmado, conta, cartao, obs, fatura in brutos:
        tipo = "Receita" if valor > 0 else "Despesa"
        if cat and tipo_cat[cat] != tipo:  # sinal contrario ao da categoria
            cat = "Outras receitas" if tipo == "Receita" else "Outros"
            ajustes += 1
        parcelas = None
        m = re.search(r"(\d+)/(\d+)\s*$", desc)
        if m and int(m.group(2)) > 1:
            parcelas = int(m.group(2))
        lancamentos.append({
            "descricao": desc,
            "valor": round(abs(valor), 2),
            "data": data_iso(data),
            "tipo": tipo,
            "contaNome": conta,
            "cartaoNome": cartao,
            "categoriaNome": cat or None,
            "contaDestinoNome": None,
            "cartaoDestinoNome": None,
            "observacao": obs,
            "confirmado": confirmado,
            "despesaFixa": False,
            "parcelas": parcelas,
            "fatura": fatura,
        })

    usadas = sorted({l["categoriaNome"] for l in lancamentos if l["categoriaNome"]})

    def grupo_de(nome):
        """Pai da categoria (se ela casar com as palavras de algum grupo de despesa)."""
        if tipo_cat[nome] != "Despesa" or nome in GRUPOS or nome in SUBS:
            return None
        baixo = nome.lower()
        for pai, subs in SUBS.items():
            if baixo in subs:
                return pai
        for pai, palavras in GRUPOS.items():
            if any(p in baixo for p in palavras):
                return pai
        return None

    pais = {nome: grupo_de(nome) for nome in usadas}
    # O grupo existe mesmo que nenhum lancamento use o nome dele diretamente.
    nomes = sorted(set(usadas) | {p for p in pais.values() if p})
    for p in nomes:
        tipo_cat.setdefault(p, "Despesa")
    categorias = []
    for i, nome in enumerate(nomes):
        pai = pais.get(nome)
        icone, cor = estilo(pai or nome, i)  # subcategoria herda icone/cor do grupo
        categorias.append({
            "nome": nome, "tipo": tipo_cat[nome], "icone": icone, "corIcone": cor,
            "categoriaPaiNome": pai, "arquivada": False, "ehPadrao": nome in PADRAO,
        })
    subs = collections.Counter(c["categoriaPaiNome"] for c in categorias if c["categoriaPaiNome"])

    backup = {
        "versao": 1,
        "exportadoEm": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "usuario": {"nomeUsuario": "usuario", "nomeExibicao": nome_conta, "email": ""},
        "contas": [{"nome": nome_conta, "saldoInicial": 0, "arquivada": False}],
        "cartoes": [{"nome": c, "corIcone": CORES_CARTAO[i % len(CORES_CARTAO)], "arquivado": False,
                     "diaFechamento": None, "diaVencimento": None}
                    for i, (c, _) in enumerate(abas_cartao)],
        "categorias": categorias,
        "lancamentos": lancamentos,
    }
    with open(args.saida, "w", encoding="utf-8") as f:
        json.dump(backup, f, ensure_ascii=False, indent=2)

    rec = sum(l["valor"] for l in lancamentos if l["tipo"] == "Receita")
    des = sum(l["valor"] for l in lancamentos if l["tipo"] == "Despesa")
    print(f"Conta: {nome_conta} | Cartoes: {', '.join(c for c, _ in abas_cartao) or '-'}")
    print(f"Lancamentos: {len(lancamentos)} | Categorias: {len(categorias)}")
    for pai, n in subs.items():
        filhos = ", ".join(c["nome"] for c in categorias if c["categoriaPaiNome"] == pai)
        print(f"Grupo {pai}: {n} subcategorias ({filhos})")
    print(f"Receitas: R$ {rec:,.2f} | Despesas: R$ {des:,.2f}")
    for motivo, n in ignorados.items():
        print(f"Ignorados ({n}): {motivo}")
    if ajustes:
        print(f"Lancamentos com categoria de tipo oposto ao sinal (ajustados): {ajustes}")
    print(f"Arquivo gerado: {args.saida}")


if __name__ == "__main__":
    main()
