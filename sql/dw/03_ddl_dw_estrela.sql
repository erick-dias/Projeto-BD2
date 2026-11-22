-- =====================================================================
-- ENTREGA 2 - Modelo ESTRELA (esquema dw)
-- Granularidade: um item vendido em uma venda (1 linha de item_venda).
-- Ordem de execucao: 03 -> 04 -> 05 -> 06 -> 07
-- =====================================================================
DROP SCHEMA IF EXISTS dw CASCADE;
CREATE SCHEMA dw;

-- Dimensao TEMPO (obrigatoria): sk no formato AAAAMMDD
CREATE TABLE dw.dim_tempo (
    sk_tempo    INT         PRIMARY KEY,
    data        DATE        NOT NULL UNIQUE,
    dia         SMALLINT    NOT NULL,
    mes         SMALLINT    NOT NULL,
    nome_mes    VARCHAR(15) NOT NULL,
    trimestre   SMALLINT    NOT NULL,
    semestre    SMALLINT    NOT NULL,
    ano         SMALLINT    NOT NULL,
    dia_semana  VARCHAR(15) NOT NULL
);

-- Dimensao PRODUTO (desnormalizada: produto + categoria + departamento)
CREATE TABLE dw.dim_produto (
    sk_produto    SERIAL       PRIMARY KEY,
    id_origem     BIGINT       UNIQUE,            -- chave natural (medicamento.id)
    nome          VARCHAR(120) NOT NULL,
    tarja         VARCHAR(20)  NOT NULL,
    laboratorio   VARCHAR(80)  NOT NULL,
    categoria     VARCHAR(80)  NOT NULL,
    departamento  VARCHAR(80)  NOT NULL
);

-- Dimensao CLIENTE com SCD tipo 2 (cidade e estado)
CREATE TABLE dw.dim_cliente (
    sk_cliente   SERIAL       PRIMARY KEY,
    id_origem    BIGINT,                          -- chave natural (pessoa.id)
    nome         VARCHAR(120) NOT NULL,
    cidade       VARCHAR(80)  NOT NULL,           -- SCD 2
    estado       CHAR(2)      NOT NULL,           -- SCD 2
    data_inicio  DATE         NOT NULL,
    data_fim     DATE,                            -- NULL = versao em vigor
    atual        BOOLEAN      NOT NULL DEFAULT TRUE
);
CREATE UNIQUE INDEX ux_dw_dim_cliente_atual ON dw.dim_cliente (id_origem) WHERE atual;

-- Dimensao LOJA (desnormalizada: loja + cidade + estado)
CREATE TABLE dw.dim_loja (
    sk_loja    SERIAL       PRIMARY KEY,
    id_origem  BIGINT       UNIQUE,
    nome       VARCHAR(80)  NOT NULL,
    bairro     VARCHAR(80)  NOT NULL,
    cidade     VARCHAR(80)  NOT NULL,
    estado     CHAR(2)      NOT NULL
);

-- Dimensao FORMA DE PAGAMENTO
CREATE TABLE dw.dim_pagamento (
    sk_pagamento     SERIAL      PRIMARY KEY,
    forma_pagamento  VARCHAR(30) NOT NULL UNIQUE
);

-- Membros "Nao informado" (sk = -1): evitam perder linhas do fato quando falta uma chave
INSERT INTO dw.dim_tempo      VALUES (-1, DATE '1900-01-01', 1, 1, 'Não informado', 1, 1, 1900, 'Não informado');
INSERT INTO dw.dim_produto    (sk_produto, id_origem, nome, tarja, laboratorio, categoria, departamento)
                              VALUES (-1, NULL, 'Não informado', 'NAO INFORMADA', 'Não informado', 'Não informado', 'Não informado');
INSERT INTO dw.dim_cliente    (sk_cliente, id_origem, nome, cidade, estado, data_inicio, atual)
                              VALUES (-1, NULL, 'Não informado', 'Não informado', 'NI', DATE '1900-01-01', FALSE);
INSERT INTO dw.dim_loja       (sk_loja, id_origem, nome, bairro, cidade, estado)
                              VALUES (-1, NULL, 'Não informado', 'Não informado', 'Não informado', 'NI');
INSERT INTO dw.dim_pagamento  (sk_pagamento, forma_pagamento) VALUES (-1, 'NAO INFORMADO');

-- FATO de vendas
CREATE TABLE dw.fato_venda (
    sk_tempo       INT           NOT NULL REFERENCES dw.dim_tempo,
    sk_produto     INT           NOT NULL REFERENCES dw.dim_produto,
    sk_cliente     INT           NOT NULL REFERENCES dw.dim_cliente,
    sk_loja        INT           NOT NULL REFERENCES dw.dim_loja,
    sk_pagamento   INT           NOT NULL REFERENCES dw.dim_pagamento,
    id_venda       BIGINT        NOT NULL,         -- dimensao degenerada
    quantidade     INT           NOT NULL,         -- medida
    valor_bruto    NUMERIC(12,2) NOT NULL,         -- medida
    desconto       NUMERIC(12,2) NOT NULL,         -- medida
    valor_liquido  NUMERIC(12,2) NOT NULL          -- medida
);
CREATE INDEX ix_dw_fato_tempo     ON dw.fato_venda (sk_tempo);
CREATE INDEX ix_dw_fato_produto   ON dw.fato_venda (sk_produto);
CREATE INDEX ix_dw_fato_cliente   ON dw.fato_venda (sk_cliente);
CREATE INDEX ix_dw_fato_loja      ON dw.fato_venda (sk_loja);
CREATE INDEX ix_dw_fato_pagamento ON dw.fato_venda (sk_pagamento);
CREATE INDEX ix_dw_fato_venda     ON dw.fato_venda (id_venda);
