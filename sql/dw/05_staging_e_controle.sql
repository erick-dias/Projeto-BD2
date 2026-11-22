-- =====================================================================
-- ENTREGA 2 - Area de STAGING (stg) e tabelas de controle do ETL (etl)
-- O staging guarda uma copia do OLTP; as transformacoes acontecem nele,
-- sem alterar o sistema original e sem sujar o DW.
-- =====================================================================
DROP SCHEMA IF EXISTS stg CASCADE; CREATE SCHEMA stg;
DROP SCHEMA IF EXISTS etl CASCADE; CREATE SCHEMA etl;

CREATE TABLE stg.cliente (id BIGINT, nome VARCHAR(255), cidade VARCHAR(255), estado VARCHAR(255), data_cadastro DATE);
CREATE TABLE stg.loja    (id BIGINT, nome VARCHAR(255), bairro VARCHAR(255), cidade VARCHAR(255), estado VARCHAR(255));
CREATE TABLE stg.produto (id BIGINT, nome VARCHAR(255), tarja VARCHAR(255), laboratorio VARCHAR(255),
                          categoria VARCHAR(255), departamento VARCHAR(255));
CREATE TABLE stg.venda   (id BIGINT, data_venda DATE, forma_pagamento VARCHAR(255), cliente_id BIGINT, loja_id BIGINT);
CREATE TABLE stg.item_venda (id BIGINT, venda_id BIGINT, medicamento_id BIGINT, quantidade INT,
                             preco_unitario NUMERIC(19,2), desconto NUMERIC(19,2),
                             valor_bruto NUMERIC(19,2), valor_liquido NUMERIC(19,2));

-- Controle da carga incremental: ultima venda ja carregada no DW
CREATE TABLE etl.controle (
    id               INT PRIMARY KEY CHECK (id = 1),
    ultima_venda_id  BIGINT    NOT NULL DEFAULT 0,
    atualizado_em    TIMESTAMP NOT NULL DEFAULT now()
);
INSERT INTO etl.controle (id) VALUES (1);

-- Registro das contagens de linhas (antes e depois) de cada etapa
CREATE TABLE etl.log (
    id            SERIAL    PRIMARY KEY,
    execucao      INT       NOT NULL,
    etapa         VARCHAR(30) NOT NULL,
    tabela        VARCHAR(60) NOT NULL,
    linhas_antes  BIGINT,
    linhas_depois BIGINT,
    momento       TIMESTAMP NOT NULL DEFAULT now()
);
