-- =====================================================================
-- ENTREGA 3 - Mesma consulta no OLTP, no estrela e no floco de neve
-- Pergunta: valor liquido por departamento, estado e ano.
-- Use EXPLAIN (ANALYZE) varias vezes e compare o "Execution Time".
-- =====================================================================

-- OLTP (esquema public): 5 juncoes
EXPLAIN (ANALYZE, BUFFERS)
SELECT d.nome AS departamento, l.estado, EXTRACT(YEAR FROM v.data_venda) AS ano,
       SUM(i.quantidade * i.preco_unitario - COALESCE(i.desconto, 0)) AS total
FROM public.item_venda i
JOIN public.venda v         ON v.id = i.venda_id
JOIN public.medicamento m   ON m.id = i.medicamento_id
JOIN public.categoria c     ON c.id = m.categoria_id
JOIN public.departamento d  ON d.id = c.departamento_id
JOIN public.loja l          ON l.id = v.loja_id
GROUP BY d.nome, l.estado, EXTRACT(YEAR FROM v.data_venda);

-- ESTRELA (esquema dw): 3 juncoes
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.departamento, l.estado, t.ano, SUM(f.valor_liquido) AS total
FROM dw.fato_venda f
JOIN dw.dim_tempo t   ON t.sk_tempo   = f.sk_tempo
JOIN dw.dim_produto p ON p.sk_produto = f.sk_produto
JOIN dw.dim_loja l    ON l.sk_loja    = f.sk_loja
GROUP BY p.departamento, l.estado, t.ano;

-- FLOCO DE NEVE (esquema dw_fn): 7 juncoes
EXPLAIN (ANALYZE, BUFFERS)
SELECT d.nome AS departamento, e.uf AS estado, t.ano, SUM(f.valor_liquido) AS total
FROM dw_fn.fato_venda f
JOIN dw_fn.dim_tempo t         ON t.sk_tempo        = f.sk_tempo
JOIN dw_fn.dim_produto p       ON p.sk_produto      = f.sk_produto
JOIN dw_fn.dim_categoria c     ON c.sk_categoria    = p.sk_categoria
JOIN dw_fn.dim_departamento d  ON d.sk_departamento = c.sk_departamento
JOIN dw_fn.dim_loja l          ON l.sk_loja         = f.sk_loja
JOIN dw_fn.dim_cidade ci       ON ci.sk_cidade      = l.sk_cidade
JOIN dw_fn.dim_estado e        ON e.sk_estado       = ci.sk_estado
GROUP BY d.nome, e.uf, t.ano;
