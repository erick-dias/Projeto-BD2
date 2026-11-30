# -*- coding: utf-8 -*-
"""
Entrega 3 - Mineração de dados: regras de associação (Apriori) com mlxtend.

Entrada : cestas_vendas.csv  (colunas venda,produto) exportado do DW:
          cada linha = um produto distinto dentro de uma venda
          (versões Genérico e Referência foram unificadas no produto-base).
Saída   : itens_frequentes.csv, regras_apriori.csv e o resumo impresso na tela.
Uso     : pip install pandas mlxtend ; python mineracao_apriori.py
"""
import pandas as pd
from mlxtend.frequent_patterns import apriori, association_rules

MIN_SUPORTE = 0.03     # o conjunto precisa aparecer em pelo menos 3% das vendas
MIN_LIFT = 1.0         # só regras com lift maior que 1 (itens que realmente se atraem)
MIN_CONFIANCA = 0.50   # e que se confirmem em pelo menos metade das vezes

df = pd.read_csv("cestas_vendas.csv")
n_vendas = df["venda"].nunique()
print(f"Vendas (cestas): {n_vendas} | produtos distintos: {df['produto'].nunique()} | linhas: {len(df)}")

# Preparação: matriz venda x produto com True/False (1 = o produto está na venda)
cestas = pd.crosstab(df["venda"], df["produto"]).astype(bool)
print("Tamanho médio da cesta:", round(cestas.sum(axis=1).mean(), 2), "| vendas com 2+ produtos:",
      int((cestas.sum(axis=1) >= 2).sum()))

# Apriori
freq = apriori(cestas, min_support=MIN_SUPORTE, use_colnames=True)
freq["tamanho"] = freq["itemsets"].apply(len)
print(f"\nConjuntos frequentes (suporte >= {MIN_SUPORTE:.0%}): {len(freq)}  "
      f"(1 item: {(freq.tamanho == 1).sum()}, 2 itens: {(freq.tamanho == 2).sum()}, 3+: {(freq.tamanho >= 3).sum()})")

try:
    regras = association_rules(freq, num_itemsets=len(cestas), metric="lift", min_threshold=MIN_LIFT)
except TypeError:   # versões antigas do mlxtend (< 0.23) não têm o parâmetro num_itemsets
    regras = association_rules(freq, metric="lift", min_threshold=MIN_LIFT)
regras = regras[regras["confidence"] >= MIN_CONFIANCA].copy()
regras["antecedente"] = regras["antecedents"].apply(lambda s: ", ".join(sorted(s)))
regras["consequente"] = regras["consequents"].apply(lambda s: ", ".join(sorted(s)))
regras = regras.sort_values(["lift", "confidence"], ascending=False)
saida = regras[["antecedente", "consequente", "support", "confidence", "lift"]].round(4)
saida.columns = ["antecedente", "consequente", "suporte", "confianca", "lift"]

freq.assign(itemsets=freq["itemsets"].apply(lambda s: ", ".join(sorted(s)))).to_csv("itens_frequentes.csv", index=False)
saida.to_csv("regras_apriori.csv", index=False)
print(f"\nRegras (suporte >= {MIN_SUPORTE:.0%}, confiança >= {MIN_CONFIANCA:.0%}, lift > {MIN_LIFT}): {len(saida)}\n")
print(saida.to_string(index=False))
