-- =====================================================================
-- ENTREGA 2 - Modelo FLOCO DE NEVE (esquema dw_fn)
-- Mesmo fato do modelo estrela; PRODUTO e LOJA sao normalizadas:
--   produto -> categoria -> departamento      loja -> cidade -> estado
-- =====================================================================
DROP SCHEMA IF EXISTS dw_fn CASCADE;
CREATE SCHEMA dw_fn;

CREATE TABLE dw_fn.dim_tempo (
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

-- Hierarquia do produto
CREATE TABLE dw_fn.dim_departamento (
    sk_departamento SERIAL      PRIMARY KEY,
    nome            VARCHAR(80) NOT NULL UNIQUE
);
CREATE TABLE dw_fn.dim_categoria (
    sk_categoria    SERIAL      PRIMARY KEY,
    nome            VARCHAR(80) NOT NULL,
    sk_departamento INT         NOT NULL REFERENCES dw_fn.dim_departamento,
    UNIQUE (nome, sk_departamento)
);
CREATE TABLE dw_fn.dim_produto (
    sk_produto   SERIAL       PRIMARY KEY,
    id_origem    BIGINT       UNIQUE,
    nome         VARCHAR(120) NOT NULL,
    tarja        VARCHAR(20)  NOT NULL,
    laboratorio  VARCHAR(80)  NOT NULL,
    sk_categoria INT          NOT NULL REFERENCES dw_fn.dim_categoria
);

-- Hierarquia da loja
CREATE TABLE dw_fn.dim_estado (
    sk_estado SERIAL  PRIMARY KEY,
    uf        CHAR(2) NOT NULL UNIQUE
);
CREATE TABLE dw_fn.dim_cidade (
    sk_cidade SERIAL      PRIMARY KEY,
    nome      VARCHAR(80) NOT NULL,
    sk_estado INT         NOT NULL REFERENCES dw_fn.dim_estado,
    UNIQUE (nome, sk_estado)
);
CREATE TABLE dw_fn.dim_loja (
    sk_loja   SERIAL      PRIMARY KEY,
    id_origem BIGINT      UNIQUE,
    nome      VARCHAR(80) NOT NULL,
    bairro    VARCHAR(80) NOT NULL,
    sk_cidade INT         NOT NULL REFERENCES dw_fn.dim_cidade
);

-- Cliente com SCD tipo 2 (igual ao modelo estrela)
CREATE TABLE dw_fn.dim_cliente (
    sk_cliente   SERIAL       PRIMARY KEY,
    id_origem    BIGINT,
    nome         VARCHAR(120) NOT NULL,
    cidade       VARCHAR(80)  NOT NULL,
    estado       CHAR(2)      NOT NULL,
    data_inicio  DATE         NOT NULL,
    data_fim     DATE,
    atual        BOOLEAN      NOT NULL DEFAULT TRUE
);
CREATE UNIQUE INDEX ux_dw_fn_dim_cliente_atual ON dw_fn.dim_cliente (id_origem) WHERE atual;

CREATE TABLE dw_fn.dim_pagamento (
    sk_pagamento     SERIAL      PRIMARY KEY,
    forma_pagamento  VARCHAR(30) NOT NULL UNIQUE
);

-- Membros "Nao informado" (sk = -1)
INSERT INTO dw_fn.dim_tempo         VALUES (-1, DATE '1900-01-01', 1, 1, 'Não informado', 1, 1, 1900, 'Não informado');
INSERT INTO dw_fn.dim_departamento  (sk_departamento, nome) VALUES (-1, 'Não informado');
INSERT INTO dw_fn.dim_categoria     (sk_categoria, nome, sk_departamento) VALUES (-1, 'Não informado', -1);
INSERT INTO dw_fn.dim_produto       (sk_produto, id_origem, nome, tarja, laboratorio, sk_categoria)
                                    VALUES (-1, NULL, 'Não informado', 'NAO INFORMADA', 'Não informado', -1);
INSERT INTO dw_fn.dim_estado        (sk_estado, uf) VALUES (-1, 'NI');
INSERT INTO dw_fn.dim_cidade        (sk_cidade, nome, sk_estado) VALUES (-1, 'Não informado', -1);
INSERT INTO dw_fn.dim_loja          (sk_loja, id_origem, nome, bairro, sk_cidade)
                                    VALUES (-1, NULL, 'Não informado', 'Não informado', -1);
INSERT INTO dw_fn.dim_cliente       (sk_cliente, id_origem, nome, cidade, estado, data_inicio, atual)
                                    VALUES (-1, NULL, 'Não informado', 'Não informado', 'NI', DATE '1900-01-01', FALSE);
INSERT INTO dw_fn.dim_pagamento     (sk_pagamento, forma_pagamento) VALUES (-1, 'NAO INFORMADO');

CREATE TABLE dw_fn.fato_venda (
    sk_tempo       INT           NOT NULL REFERENCES dw_fn.dim_tempo,
    sk_produto     INT           NOT NULL REFERENCES dw_fn.dim_produto,
    sk_cliente     INT           NOT NULL REFERENCES dw_fn.dim_cliente,
    sk_loja        INT           NOT NULL REFERENCES dw_fn.dim_loja,
    sk_pagamento   INT           NOT NULL REFERENCES dw_fn.dim_pagamento,
    id_venda       BIGINT        NOT NULL,
    quantidade     INT           NOT NULL,
    valor_bruto    NUMERIC(12,2) NOT NULL,
    desconto       NUMERIC(12,2) NOT NULL,
    valor_liquido  NUMERIC(12,2) NOT NULL
);
CREATE INDEX ix_dw_fn_fato_tempo     ON dw_fn.fato_venda (sk_tempo);
CREATE INDEX ix_dw_fn_fato_produto   ON dw_fn.fato_venda (sk_produto);
CREATE INDEX ix_dw_fn_fato_cliente   ON dw_fn.fato_venda (sk_cliente);
CREATE INDEX ix_dw_fn_fato_loja      ON dw_fn.fato_venda (sk_loja);
CREATE INDEX ix_dw_fn_fato_pagamento ON dw_fn.fato_venda (sk_pagamento);
CREATE INDEX ix_dw_fn_fato_venda     ON dw_fn.fato_venda (id_venda);
