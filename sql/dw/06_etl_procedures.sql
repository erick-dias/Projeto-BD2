-- =====================================================================
-- ENTREGA 2 - ETL (procedures PL/pgSQL)
-- Uso:  CALL etl.sp_executar();      -- carga inicial e tambem as incrementais
--       CALL etl.sp_reiniciar();     -- zera o DW e a carga volta do zero
-- Fluxo: extrair (OLTP -> stg) -> transformar (limpeza no stg)
--        -> dimensoes (estrela e floco) -> fato -> atualiza marca d'agua
-- =====================================================================

-- Funcoes auxiliares ---------------------------------------------------
CREATE OR REPLACE FUNCTION etl.contar(p_tabela TEXT) RETURNS BIGINT
LANGUAGE plpgsql AS $$
DECLARE n BIGINT;
BEGIN
    EXECUTE 'SELECT count(*) FROM ' || p_tabela INTO n;
    RETURN n;
END $$;

CREATE OR REPLACE FUNCTION etl.registrar(p_exec INT, p_etapa TEXT, p_tabela TEXT, p_antes BIGINT, p_depois BIGINT)
RETURNS VOID LANGUAGE sql AS $$
    INSERT INTO etl.log (execucao, etapa, tabela, linhas_antes, linhas_depois)
    VALUES (p_exec, p_etapa, p_tabela, p_antes, p_depois);
$$;

-- 1) EXTRACAO: OLTP -> staging ----------------------------------------
-- Clientes, lojas e produtos: copia completa (sao poucos).
-- Vendas e itens: so o que tem id maior que a ultima venda carregada (incremental).
CREATE OR REPLACE PROCEDURE etl.sp_extrair(p_exec INT)
LANGUAGE plpgsql AS $$
DECLARE marca BIGINT;
BEGIN
    SELECT ultima_venda_id INTO marca FROM etl.controle WHERE id = 1;
    TRUNCATE stg.cliente, stg.loja, stg.produto, stg.venda, stg.item_venda;

    INSERT INTO stg.cliente
    SELECT p.id, p.nome, p.cidade, p.estado, c.data_cadastro
    FROM public.cliente c JOIN public.pessoa p ON p.id = c.id;
    PERFORM etl.registrar(p_exec, 'extracao', 'stg.cliente', etl.contar('public.cliente'), etl.contar('stg.cliente'));

    INSERT INTO stg.loja
    SELECT id, nome, bairro, cidade, estado FROM public.loja;
    PERFORM etl.registrar(p_exec, 'extracao', 'stg.loja', etl.contar('public.loja'), etl.contar('stg.loja'));

    INSERT INTO stg.produto
    SELECT m.id, m.nome, m.tarja, l.nome, c.nome, d.nome
    FROM public.medicamento m
    LEFT JOIN public.laboratorio l  ON l.id = m.laboratorio_id
    LEFT JOIN public.categoria   c  ON c.id = m.categoria_id
    LEFT JOIN public.departamento d ON d.id = c.departamento_id;
    PERFORM etl.registrar(p_exec, 'extracao', 'stg.produto', etl.contar('public.medicamento'), etl.contar('stg.produto'));

    INSERT INTO stg.venda
    SELECT id, data_venda, forma_pagamento, cliente_id, loja_id
    FROM public.venda WHERE id > marca;
    PERFORM etl.registrar(p_exec, 'extracao', 'stg.venda',
        (SELECT count(*) FROM public.venda WHERE id > marca), etl.contar('stg.venda'));

    INSERT INTO stg.item_venda (id, venda_id, medicamento_id, quantidade, preco_unitario, desconto)
    SELECT i.id, i.venda_id, i.medicamento_id, i.quantidade, i.preco_unitario, i.desconto
    FROM public.item_venda i JOIN stg.venda v ON v.id = i.venda_id;
    PERFORM etl.registrar(p_exec, 'extracao', 'stg.item_venda',
        (SELECT count(*) FROM public.item_venda WHERE venda_id > marca), etl.contar('stg.item_venda'));
END $$;

-- 2) TRANSFORMACAO (dentro do staging) --------------------------------
-- Nulos -> 'Nao informado'; textos sem espacos extras e padronizados;
-- medidas derivadas (valor bruto e liquido).
CREATE OR REPLACE PROCEDURE etl.sp_transformar(p_exec INT)
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE stg.cliente SET
        nome   = initcap(regexp_replace(trim(coalesce(nullif(trim(nome), ''), 'Não informado')), '\s+', ' ', 'g')),
        cidade = initcap(regexp_replace(trim(coalesce(nullif(trim(cidade), ''), 'Não informado')), '\s+', ' ', 'g')),
        estado = upper(left(coalesce(nullif(trim(estado), ''), 'NI'), 2));

    UPDATE stg.loja SET
        nome   = regexp_replace(trim(coalesce(nullif(trim(nome), ''), 'Não informado')), '\s+', ' ', 'g'),
        bairro = initcap(regexp_replace(trim(coalesce(nullif(trim(bairro), ''), 'Não informado')), '\s+', ' ', 'g')),
        cidade = initcap(regexp_replace(trim(coalesce(nullif(trim(cidade), ''), 'Não informado')), '\s+', ' ', 'g')),
        estado = upper(left(coalesce(nullif(trim(estado), ''), 'NI'), 2));

    UPDATE stg.produto SET
        nome         = regexp_replace(trim(coalesce(nullif(trim(nome), ''), 'Não informado')), '\s+', ' ', 'g'),
        tarja        = upper(trim(coalesce(nullif(trim(tarja), ''), 'NAO INFORMADA'))),
        laboratorio  = trim(coalesce(nullif(trim(laboratorio), ''), 'Não informado')),
        categoria    = trim(coalesce(nullif(trim(categoria), ''), 'Não informado')),
        departamento = trim(coalesce(nullif(trim(departamento), ''), 'Não informado'));

    UPDATE stg.venda SET
        forma_pagamento = upper(trim(coalesce(nullif(trim(forma_pagamento), ''), 'NAO INFORMADO')));

    UPDATE stg.item_venda SET
        quantidade     = coalesce(quantidade, 0),
        preco_unitario = coalesce(preco_unitario, 0),
        desconto       = coalesce(desconto, 0);
    UPDATE stg.item_venda SET
        valor_bruto   = quantidade * preco_unitario,
        valor_liquido = quantidade * preco_unitario - desconto;

    PERFORM etl.registrar(p_exec, 'transformacao', 'stg (todas)', NULL,
        etl.contar('stg.cliente') + etl.contar('stg.loja') + etl.contar('stg.produto')
        + etl.contar('stg.venda') + etl.contar('stg.item_venda'));
END $$;

-- 3) DIMENSOES (carrega os dois esquemas: dw e dw_fn) -------------------
CREATE OR REPLACE PROCEDURE etl.sp_carregar_dimensoes(p_exec INT)
LANGUAGE plpgsql AS $$
DECLARE
    s TEXT;
    a BIGINT;
BEGIN
    FOREACH s IN ARRAY ARRAY['dw', 'dw_fn'] LOOP

        -- Dimensao TEMPO: uma linha por dia (2024 a 2030), gerada com generate_series
        a := etl.contar(s || '.dim_tempo');
        EXECUTE format($f$
            INSERT INTO %I.dim_tempo
            SELECT to_char(d, 'YYYYMMDD')::int, d::date,
                   extract(day FROM d)::int, extract(month FROM d)::int,
                   (ARRAY['Janeiro','Fevereiro','Março','Abril','Maio','Junho','Julho','Agosto',
                          'Setembro','Outubro','Novembro','Dezembro'])[extract(month FROM d)::int],
                   extract(quarter FROM d)::int,
                   CASE WHEN extract(month FROM d) <= 6 THEN 1 ELSE 2 END,
                   extract(year FROM d)::int,
                   (ARRAY['Domingo','Segunda','Terça','Quarta','Quinta','Sexta','Sábado'])[extract(dow FROM d)::int + 1]
            FROM generate_series(DATE '2024-01-01', DATE '2030-12-31', INTERVAL '1 day') d
            ON CONFLICT (sk_tempo) DO NOTHING$f$, s);
        PERFORM etl.registrar(p_exec, 'dimensao', s || '.dim_tempo', a, etl.contar(s || '.dim_tempo'));

        -- Dimensao PAGAMENTO: so entram formas novas
        a := etl.contar(s || '.dim_pagamento');
        EXECUTE format($f$
            INSERT INTO %I.dim_pagamento (forma_pagamento)
            SELECT DISTINCT forma_pagamento FROM stg.venda
            ON CONFLICT (forma_pagamento) DO NOTHING$f$, s);
        PERFORM etl.registrar(p_exec, 'dimensao', s || '.dim_pagamento', a, etl.contar(s || '.dim_pagamento'));

        -- Dimensao CLIENTE com SCD tipo 2 (cidade/estado)
        a := etl.contar(s || '.dim_cliente');
        -- (a) fecha a versao em vigor dos clientes que mudaram de cidade/estado
        EXECUTE format($f$
            UPDATE %I.dim_cliente d
               SET data_fim = greatest(current_date - 1, d.data_inicio), atual = FALSE
              FROM stg.cliente c
             WHERE d.id_origem = c.id AND d.atual
               AND (d.cidade <> c.cidade OR d.estado <> c.estado)$f$, s);
        -- (b) cria a versao nova (cliente novo ou que acabou de mudar)
        EXECUTE format($f$
            INSERT INTO %1$I.dim_cliente (id_origem, nome, cidade, estado, data_inicio, data_fim, atual)
            SELECT c.id, c.nome, c.cidade, c.estado,
                   CASE WHEN EXISTS (SELECT 1 FROM %1$I.dim_cliente x WHERE x.id_origem = c.id)
                        THEN current_date
                        ELSE coalesce(c.data_cadastro, DATE '1900-01-01') END,
                   NULL, TRUE
              FROM stg.cliente c
             WHERE NOT EXISTS (SELECT 1 FROM %1$I.dim_cliente d WHERE d.id_origem = c.id AND d.atual)$f$, s);
        -- (c) nome e atributo sem historico (tipo 1): so sobrescreve na versao atual
        EXECUTE format($f$
            UPDATE %I.dim_cliente d SET nome = c.nome
              FROM stg.cliente c
             WHERE d.id_origem = c.id AND d.atual AND d.nome <> c.nome$f$, s);
        PERFORM etl.registrar(p_exec, 'dimensao', s || '.dim_cliente (SCD2)', a, etl.contar(s || '.dim_cliente'));
    END LOOP;

    -- ---------- ESTRELA: produto e loja desnormalizados (tipo 1: upsert) ----------
    a := etl.contar('dw.dim_produto');
    INSERT INTO dw.dim_produto (id_origem, nome, tarja, laboratorio, categoria, departamento)
    SELECT id, nome, tarja, laboratorio, categoria, departamento FROM stg.produto
    ON CONFLICT (id_origem) DO UPDATE SET nome = EXCLUDED.nome, tarja = EXCLUDED.tarja,
        laboratorio = EXCLUDED.laboratorio, categoria = EXCLUDED.categoria, departamento = EXCLUDED.departamento;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw.dim_produto', a, etl.contar('dw.dim_produto'));

    a := etl.contar('dw.dim_loja');
    INSERT INTO dw.dim_loja (id_origem, nome, bairro, cidade, estado)
    SELECT id, nome, bairro, cidade, estado FROM stg.loja
    ON CONFLICT (id_origem) DO UPDATE SET nome = EXCLUDED.nome, bairro = EXCLUDED.bairro,
        cidade = EXCLUDED.cidade, estado = EXCLUDED.estado;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw.dim_loja', a, etl.contar('dw.dim_loja'));

    -- ---------- FLOCO DE NEVE: hierarquias normalizadas ----------
    a := etl.contar('dw_fn.dim_departamento');
    INSERT INTO dw_fn.dim_departamento (nome) SELECT DISTINCT departamento FROM stg.produto
    ON CONFLICT (nome) DO NOTHING;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_departamento', a, etl.contar('dw_fn.dim_departamento'));

    a := etl.contar('dw_fn.dim_categoria');
    INSERT INTO dw_fn.dim_categoria (nome, sk_departamento)
    SELECT DISTINCT p.categoria, d.sk_departamento
      FROM stg.produto p JOIN dw_fn.dim_departamento d ON d.nome = p.departamento
    ON CONFLICT (nome, sk_departamento) DO NOTHING;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_categoria', a, etl.contar('dw_fn.dim_categoria'));

    a := etl.contar('dw_fn.dim_produto');
    INSERT INTO dw_fn.dim_produto (id_origem, nome, tarja, laboratorio, sk_categoria)
    SELECT p.id, p.nome, p.tarja, p.laboratorio, c.sk_categoria
      FROM stg.produto p
      JOIN dw_fn.dim_departamento d ON d.nome = p.departamento
      JOIN dw_fn.dim_categoria c ON c.nome = p.categoria AND c.sk_departamento = d.sk_departamento
    ON CONFLICT (id_origem) DO UPDATE SET nome = EXCLUDED.nome, tarja = EXCLUDED.tarja,
        laboratorio = EXCLUDED.laboratorio, sk_categoria = EXCLUDED.sk_categoria;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_produto', a, etl.contar('dw_fn.dim_produto'));

    a := etl.contar('dw_fn.dim_estado');
    INSERT INTO dw_fn.dim_estado (uf) SELECT DISTINCT estado FROM stg.loja
    ON CONFLICT (uf) DO NOTHING;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_estado', a, etl.contar('dw_fn.dim_estado'));

    a := etl.contar('dw_fn.dim_cidade');
    INSERT INTO dw_fn.dim_cidade (nome, sk_estado)
    SELECT DISTINCT l.cidade, e.sk_estado FROM stg.loja l JOIN dw_fn.dim_estado e ON e.uf = l.estado
    ON CONFLICT (nome, sk_estado) DO NOTHING;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_cidade', a, etl.contar('dw_fn.dim_cidade'));

    a := etl.contar('dw_fn.dim_loja');
    INSERT INTO dw_fn.dim_loja (id_origem, nome, bairro, sk_cidade)
    SELECT l.id, l.nome, l.bairro, c.sk_cidade
      FROM stg.loja l
      JOIN dw_fn.dim_estado e ON e.uf = l.estado
      JOIN dw_fn.dim_cidade c ON c.nome = l.cidade AND c.sk_estado = e.sk_estado
    ON CONFLICT (id_origem) DO UPDATE SET nome = EXCLUDED.nome, bairro = EXCLUDED.bairro,
        sk_cidade = EXCLUDED.sk_cidade;
    PERFORM etl.registrar(p_exec, 'dimensao', 'dw_fn.dim_loja', a, etl.contar('dw_fn.dim_loja'));
END $$;

-- 4) FATO: troca as chaves naturais pelas substitutas ------------------
-- A versao do cliente (SCD2) e escolhida pela data da venda.
-- Chave que nao for encontrada vira -1 ("Nao informado"): nenhuma linha se perde.
CREATE OR REPLACE PROCEDURE etl.sp_carregar_fato(p_exec INT)
LANGUAGE plpgsql AS $$
DECLARE
    s TEXT;
    a BIGINT;
BEGIN
    FOREACH s IN ARRAY ARRAY['dw', 'dw_fn'] LOOP
        a := etl.contar(s || '.fato_venda');
        EXECUTE format($f$
            INSERT INTO %1$I.fato_venda
                (sk_tempo, sk_produto, sk_cliente, sk_loja, sk_pagamento,
                 id_venda, quantidade, valor_bruto, desconto, valor_liquido)
            SELECT coalesce(t.sk_tempo, -1), coalesce(p.sk_produto, -1), coalesce(c.sk_cliente, -1),
                   coalesce(l.sk_loja, -1), coalesce(g.sk_pagamento, -1),
                   v.id, i.quantidade, i.valor_bruto, i.desconto, i.valor_liquido
              FROM stg.item_venda i
              JOIN stg.venda v ON v.id = i.venda_id
              LEFT JOIN %1$I.dim_tempo t     ON t.data = v.data_venda
              LEFT JOIN %1$I.dim_produto p   ON p.id_origem = i.medicamento_id
              LEFT JOIN %1$I.dim_cliente c   ON c.id_origem = v.cliente_id
                                            AND v.data_venda BETWEEN c.data_inicio AND coalesce(c.data_fim, DATE '9999-12-31')
              LEFT JOIN %1$I.dim_loja l      ON l.id_origem = v.loja_id
              LEFT JOIN %1$I.dim_pagamento g ON g.forma_pagamento = v.forma_pagamento$f$, s);
        PERFORM etl.registrar(p_exec, 'fato', s || '.fato_venda', a, etl.contar(s || '.fato_venda'));
    END LOOP;

    -- marca d'agua: proxima execucao so traz vendas com id maior que este
    UPDATE etl.controle
       SET ultima_venda_id = greatest(ultima_venda_id, coalesce((SELECT max(id) FROM stg.venda), 0)),
           atualizado_em = now()
     WHERE id = 1;
END $$;

-- Execucao completa (tudo ou nada: se algo falhar, a transacao inteira e desfeita)
CREATE OR REPLACE PROCEDURE etl.sp_executar()
LANGUAGE plpgsql AS $$
DECLARE ex INT;
BEGIN
    SELECT coalesce(max(execucao), 0) + 1 INTO ex FROM etl.log;
    CALL etl.sp_extrair(ex);
    CALL etl.sp_transformar(ex);
    CALL etl.sp_carregar_dimensoes(ex);
    CALL etl.sp_carregar_fato(ex);
    RAISE NOTICE 'ETL execucao % concluida', ex;
END $$;

-- Zera o DW (nao mexe no OLTP) para refazer a carga inicial
CREATE OR REPLACE PROCEDURE etl.sp_reiniciar()
LANGUAGE plpgsql AS $$
BEGIN
    TRUNCATE dw.fato_venda, dw_fn.fato_venda;
    DELETE FROM dw.dim_cliente    WHERE sk_cliente > 0;
    DELETE FROM dw_fn.dim_cliente WHERE sk_cliente > 0;
    DELETE FROM dw.dim_produto    WHERE sk_produto > 0;
    DELETE FROM dw.dim_loja       WHERE sk_loja > 0;
    DELETE FROM dw_fn.dim_produto WHERE sk_produto > 0;
    DELETE FROM dw_fn.dim_loja    WHERE sk_loja > 0;
    DELETE FROM dw_fn.dim_categoria WHERE sk_categoria > 0;
    DELETE FROM dw_fn.dim_departamento WHERE sk_departamento > 0;
    DELETE FROM dw_fn.dim_cidade  WHERE sk_cidade > 0;
    DELETE FROM dw_fn.dim_estado  WHERE sk_estado > 0;
    DELETE FROM dw.dim_pagamento    WHERE sk_pagamento > 0;
    DELETE FROM dw_fn.dim_pagamento WHERE sk_pagamento > 0;
    UPDATE etl.controle SET ultima_venda_id = 0, atualizado_em = now() WHERE id = 1;
END $$;

-- Conferencia: o que existe no OLTP deve bater com o que esta no DW
CREATE OR REPLACE VIEW etl.vw_conferencia AS
SELECT 'itens vendidos (linhas)'::text AS verificacao,
       (SELECT count(*) FROM public.item_venda)::numeric       AS oltp,
       (SELECT count(*) FROM dw.fato_venda)::numeric           AS estrela,
       (SELECT count(*) FROM dw_fn.fato_venda)::numeric        AS floco_de_neve
UNION ALL
SELECT 'valor liquido total',
       (SELECT sum(quantidade * preco_unitario - coalesce(desconto, 0)) FROM public.item_venda),
       (SELECT sum(valor_liquido) FROM dw.fato_venda),
       (SELECT sum(valor_liquido) FROM dw_fn.fato_venda)
UNION ALL
SELECT 'vendas distintas',
       (SELECT count(DISTINCT venda_id) FROM public.item_venda)::numeric,
       (SELECT count(DISTINCT id_venda) FROM dw.fato_venda)::numeric,
       (SELECT count(DISTINCT id_venda) FROM dw_fn.fato_venda)::numeric;
