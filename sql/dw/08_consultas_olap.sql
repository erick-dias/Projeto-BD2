-- =====================================================================
-- ENTREGA 3 - Consultas OLAP no DW (modelo estrela, esquema dw)
-- 2 consultas para cada operacao: roll-up, drill-down, slice, dice e pivot.
-- Rodar depois do ETL (CALL etl.sp_executar();).
-- =====================================================================

-- ======================= ROLL-UP =======================
-- R1: valor liquido por ano > trimestre > mes, com subtotais (GROUP BY ROLLUP)
SELECT t.ano, t.trimestre, t.mes, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f JOIN dw.dim_tempo t ON t.sk_tempo = f.sk_tempo
GROUP BY ROLLUP (t.ano, t.trimestre, t.mes)
ORDER BY t.ano, t.trimestre, t.mes;

-- R2: departamento x estado, com subtotais de todas as combinacoes (GROUP BY CUBE)
SELECT p.departamento, l.estado, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
JOIN dw.dim_loja l    ON l.sk_loja    = f.sk_loja
WHERE p.sk_produto > 0
GROUP BY CUBE (p.departamento, l.estado)
ORDER BY p.departamento, l.estado;

-- ======================= DRILL-DOWN =======================
-- D1: do ano para o trimestre e para o mes (detalhando 2025, 4o trimestre)
SELECT t.ano, t.trimestre, t.mes, t.nome_mes, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f JOIN dw.dim_tempo t ON t.sk_tempo = f.sk_tempo
WHERE t.ano = 2025 AND t.trimestre = 4
GROUP BY t.ano, t.trimestre, t.mes, t.nome_mes
ORDER BY t.mes;

-- D2: do departamento para a categoria e para o produto (detalhando Vitaminas e Suplementos)
SELECT p.departamento, p.categoria, p.nome AS produto, SUM(f.quantidade) AS qtd, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
WHERE p.departamento = 'Vitaminas e Suplementos'
GROUP BY p.departamento, p.categoria, p.nome
ORDER BY p.categoria, total DESC;

-- ======================= SLICE (fixa uma dimensao) =======================
-- S1: departamento = 'Medicamentos'; total por ano e loja
SELECT t.ano, l.nome AS loja, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f
JOIN dw.dim_tempo t   ON t.sk_tempo   = f.sk_tempo
JOIN dw.dim_loja l    ON l.sk_loja    = f.sk_loja
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
WHERE p.departamento = 'Medicamentos'
GROUP BY t.ano, l.nome
ORDER BY t.ano, total DESC;

-- S2: estado = 'BA'; total por trimestre e departamento
SELECT t.ano, t.trimestre, p.departamento, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f
JOIN dw.dim_tempo t   ON t.sk_tempo   = f.sk_tempo
JOIN dw.dim_loja l    ON l.sk_loja    = f.sk_loja
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
WHERE l.estado = 'BA'
GROUP BY t.ano, t.trimestre, p.departamento
ORDER BY t.ano, t.trimestre, p.departamento;

-- ======================= DICE (filtra varias dimensoes ao mesmo tempo) =======================
-- DC1: anos 2025 e 2026, estados BA e PE, dois departamentos
SELECT p.departamento, l.estado, SUM(f.valor_liquido) AS total, SUM(f.quantidade) AS qtd
FROM dw.fato_venda f
JOIN dw.dim_tempo t   ON t.sk_tempo   = f.sk_tempo
JOIN dw.dim_loja l    ON l.sk_loja    = f.sk_loja
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
WHERE t.ano IN (2025, 2026) AND l.estado IN ('BA', 'PE')
  AND p.departamento IN ('Medicamentos', 'Higiene e Beleza')
GROUP BY p.departamento, l.estado
ORDER BY p.departamento, l.estado;

-- DC2: 2o semestre de 2025, tarjas vermelha e preta, pagamento em PIX ou cartao de credito
SELECT p.tarja, g.forma_pagamento, SUM(f.valor_liquido) AS total, COUNT(*) AS itens
FROM dw.fato_venda f
JOIN dw.dim_tempo t     ON t.sk_tempo     = f.sk_tempo
JOIN dw.dim_produto p   ON p.sk_produto   = f.sk_produto
JOIN dw.dim_pagamento g ON g.sk_pagamento = f.sk_pagamento
WHERE t.ano = 2025 AND t.semestre = 2
  AND p.tarja IN ('VERMELHA', 'PRETA') AND g.forma_pagamento IN ('PIX', 'CARTAO_CREDITO')
GROUP BY p.tarja, g.forma_pagamento
ORDER BY p.tarja, g.forma_pagamento;

-- ======================= PIVOT (gira os eixos: linhas viram colunas) =======================
-- P1: lojas nas linhas e formas de pagamento nas colunas
SELECT l.nome AS loja,
  SUM(f.valor_liquido) FILTER (WHERE g.forma_pagamento = 'PIX')            AS pix,
  SUM(f.valor_liquido) FILTER (WHERE g.forma_pagamento = 'CARTAO_CREDITO') AS credito,
  SUM(f.valor_liquido) FILTER (WHERE g.forma_pagamento = 'CARTAO_DEBITO')  AS debito,
  SUM(f.valor_liquido) FILTER (WHERE g.forma_pagamento = 'DINHEIRO')       AS dinheiro
FROM dw.fato_venda f
JOIN dw.dim_loja l      ON l.sk_loja      = f.sk_loja
JOIN dw.dim_pagamento g ON g.sk_pagamento = f.sk_pagamento
WHERE l.sk_loja > 0
GROUP BY l.nome
ORDER BY l.nome;

-- P2: departamentos nas linhas e trimestres de 2025 nas colunas
SELECT p.departamento,
  SUM(f.valor_liquido) FILTER (WHERE t.trimestre = 1) AS tri_1,
  SUM(f.valor_liquido) FILTER (WHERE t.trimestre = 2) AS tri_2,
  SUM(f.valor_liquido) FILTER (WHERE t.trimestre = 3) AS tri_3,
  SUM(f.valor_liquido) FILTER (WHERE t.trimestre = 4) AS tri_4
FROM dw.fato_venda f
JOIN dw.dim_tempo t   ON t.sk_tempo   = f.sk_tempo
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
WHERE t.ano = 2025 AND p.sk_produto > 0
GROUP BY p.departamento
ORDER BY p.departamento;
