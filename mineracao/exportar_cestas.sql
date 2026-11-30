-- Exporta do DW (estrela) as cestas: um produto-base distinto por venda.
-- Genérico e Referência são unificados (ex.: "Dipirona Generico" e "Dipirona Referencia" = "Dipirona").
-- No psql:  \i exportar_cestas.sql
\copy (SELECT DISTINCT f.id_venda AS venda, regexp_replace(p.nome, ' (Generico|Referencia)$', '') AS produto FROM dw.fato_venda f JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto ORDER BY 1, 2) TO 'cestas_vendas.csv' CSV HEADER
