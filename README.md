# Farmacia BD II - Sistema de vendas de uma rede de farmacias

Projeto da disciplina Banco de Dados II (UCSAL), professor Adelito Tosta Inacio da Silva.

Equipe: Matheus Teixeira Rodrigues e Erick Dias Rodrigues da Silva.

Caminho completo: sistema OLTP (Java/JPA) -> ETL -> Data Warehouse -> OLAP e mineracao de dados.

## Entregas

| Entrega | Conteudo | Onde esta |
|---|---|---|
| 1 | Sistema OLTP (Java, JPA, consultas, carga) | `src/`, `pom.xml`, `sql/01` e `sql/02` |
| 2 | DW (estrela e floco de neve) e scripts ETL | `sql/dw/03` a `06` |
| 3 | Consultas OLAP, comparacao de tempos e mineracao | `sql/dw/08`, `sql/dw/09`, `sql/dw/resultados/`, `mineracao/` |

Diagramas (UML, modelo relacional, estrela e floco de neve): pasta `diagramas/`.

## Entrega 1 - OLTP

JPA 2.1 + Hibernate 5.2.10.Final + PostgreSQL. Maven. Aplicacao de console (nao ha API REST).

### Preparar o banco (Docker, porta 5433)
```
docker run -d --name farmacia-pg -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=farmacia -p 5433:5432 postgres:15
```
O `persistence.xml` ja aponta para `localhost:5433/farmacia` (postgres/postgres). Para outro banco use
`-Dbd2.url=... -Dbd2.user=... -Dbd2.password=...`. As tabelas sao criadas automaticamente (`hbm2ddl.auto=update`).

### Scripts SQL prontos (pasta `sql/`)
- `01_ddl_oltp.sql` - DDL gerado pelo Hibernate
- `02_carga_dados.sql` - todos os dados (INSERTs): carga completa sem precisar rodar o Java
```
psql -U postgres -d farmacia -f sql/01_ddl_oltp.sql
psql -U postgres -d farmacia -f sql/02_carga_dados.sql
```

### Executar (o projeto deve estar em um caminho SEM acentos)
```
mvn compile exec:java -Dexec.mainClass=br.edu.bd2.carga.CargaDados      # carga (use --reset para recarregar)
mvn compile exec:java -Dexec.mainClass=br.edu.bd2.app.Main              # console (CRUD + consultas)
mvn compile exec:java -Dexec.mainClass=br.edu.bd2.app.Main -Dbd2.showSql=true   # mostra o SQL
mvn compile exec:java -Dexec.mainClass=br.edu.bd2.app.ExportarDDL       # gera sql/01_ddl_oltp.sql
```
Se rodar no JDK 17+ o arquivo `.mvn/jvm.config` ja libera o acesso necessario ao Hibernate 5.2.

### Estrutura do codigo
- `modelo/` 12 entidades (heranca JOINED, @Embeddable, @Enumerated, 1:1, 1:N bidirecional, N:N)
- `dao/GenericDAO` CRUD com transacao; `consultas/` 10 JPQL (2 @NamedQuery) e 3 Criteria
- `carga/CargaDados` 5 lojas, 200 clientes, 122 medicamentos, 2.000 vendas em 2 anos
- `app/Main` menu de console: clientes, medicamentos, cadastrar venda e consultas

## Entrega 2 - Data Warehouse e ETL

Roda no mesmo PostgreSQL, com o banco `farmacia` ja carregado (Entrega 1). Execute em ordem:

```
psql -U postgres -d farmacia -f sql/dw/03_ddl_dw_estrela.sql
psql -U postgres -d farmacia -f sql/dw/04_ddl_dw_floco_de_neve.sql
psql -U postgres -d farmacia -f sql/dw/05_staging_e_controle.sql
psql -U postgres -d farmacia -f sql/dw/06_etl_procedures.sql
```

Depois, para carregar o DW:
```
CALL etl.sp_executar();
SELECT * FROM etl.vw_conferencia;
```

- `03` e `04`: DDL do DW nos esquemas `dw` (estrela) e `dw_fn` (floco de neve). Grao: um item vendido. Fato com 4 medidas e 5 dimensoes (tempo, produto, cliente, loja, pagamento). Chaves substitutas `sk_` e membro -1 "Nao informado".
- `05`: esquemas `stg` (area de preparacao) e `etl` (controle, log e conferencia).
- `06`: procedures do ETL (`sp_extrair`, `sp_transformar`, `sp_carregar_dimensoes`, `sp_carregar_fato`, `sp_executar`, `sp_reiniciar`). Carga incremental por marca d'agua (id da venda) e SCD tipo 2 em `dim_cliente`.
- `contagens_carga_inicial.txt`: contagens da carga inicial (4.152 itens, R$ 87.368,44, 2.000 vendas, iguais no OLTP e nas duas fatos).

## Entrega 3 - OLAP e mineracao

### OLAP e tempos
```
psql -U postgres -d farmacia -f sql/dw/08_consultas_olap.sql
psql -U postgres -d farmacia -f sql/dw/09_comparacao_tempo.sql
```
- `08`: 10 consultas OLAP (ROLLUP, CUBE, drill-down, slice/dice e tabelas cruzadas com FILTER).
- `09`: a mesma consulta no OLTP, na estrela e no floco de neve, com `EXPLAIN ANALYZE`.
- `resultados/`: `saida_olap.txt` (saida do `08`) e os tempos medidos na base original (4.152 itens) e na base ampliada de teste (419.352 itens).

### Mineracao (regras de associacao com Apriori)
Requer Python 3 com `pandas` e `mlxtend`.
```
pip install pandas mlxtend
cd mineracao
python mineracao_apriori.py
```
- `exportar_cestas.sql`: exporta as cestas (venda, medicamento) do OLTP para `cestas_vendas.csv`.
- `mineracao_apriori.py`: suporte minimo 3%, confianca minima 50%, lift maior que 1.
- `regras_apriori.csv`, `itens_frequentes.csv` e `saida_apriori.txt`: resultados (10 regras, 30 conjuntos frequentes).

## Observacoes
- Os dados sao sinteticos (gerados com `Random(42)`), entao as regras de associacao nao representam clientes reais.
- A carga incremental do ETL detecta apenas vendas novas.
- A base ampliada usada nos testes de tempo e apenas uma copia de teste.

## Uso de IA
Usamos IA no codigo apenas como apoio. Todo o raciocinio, as decisoes de modelagem e a orquestracao do projeto foram da equipe.
