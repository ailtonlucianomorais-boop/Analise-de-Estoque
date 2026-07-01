# Projeto Mitra — Análise de Estoque (Replicação Automatizada)

## Visão Geral

Replicar a planilha **"Analise estoque.xlsx"** no Mitra, alimentada automaticamente via integração com o **SankhyaW (ERP)**. O projeto consolida dados de estoque, compras, vendas, transferências e produção para gerar a aba **Análise** de forma dinâmica, eliminando o preenchimento manual.

---

## Empresas (plantas)

Script de validação CODEMP × Planta (usar em todos os datasets):
```sql
SELECT CODEMP, NOME AS PLANTA
FROM TPRPLP
WHERE CODEMP NOT IN (51, 0, 53, 54, 999)
```

| Cód. ERP | Nome            | Coluna na planilha |
|----------|-----------------|--------------------|
| 1        | ESTRELA         | C / K              |
| 2        | CATALÃO         | D / L              |
| 3        | SENGÉS          | E / M              |
| 4        | PAULINIA        | F / N              |
| 5        | PINDAMONHANGABA | G / O              |

---

## Grupos de produto (escopo deste projeto)

| CODGRUPOPROD | Descrição              | Inclui? |
|--------------|------------------------|---------|
| 1010000      | TORETES                | ✅      |
| 11010000     | MADEIRAS SERRADAS      | ✅      |
| 2020000      | MADEIRAS DE EUCALIPTO  | ✅      |
| 1020000      | FIXADORES              | ❌      |
| 1060000      | COMPENSADOS            | ❌ fora do escopo |

---

## Parâmetros globais

| Parâmetro        | Tipo | Descrição                                          |
|------------------|------|----------------------------------------------------|
| `P_REF1`         | Data | Data de referência do estoque (último dia do mês)  |
| `P_EMPRESA`      | Lista| Códigos das empresas (exceto 51, 0, 53, 54, 999)  |
| `PERIODO ANTERIOR` | Data | Último dia do mês anterior ao de análise         |
| `PERIODO ATUAL`  | Data | Último dia do mês em análise                       |

> **Importante — formato de data:** todas as comparações na aba Análise usam o **serial numérico do Excel** (ex: 46173 = último dia do mês). Todas as queries devem retornar datas como tipo DATE, nunca como texto. O Mitra converte automaticamente para serial Excel ao popular a planilha.

---

## Dataset 1 — Dados_Estoque

**Fonte:** SankhyaW — script `Dados_Estoque.txt` (query Oracle existente)
**Frequência:** Mensal — data de referência = último dia do mês
**Parâmetros:**
- `:P_REF1` → data de referência (último dia do mês)
- `:P_EMPRESA` → lista de CODEMPs
- `:P_CLASS` → todos os grupos (1 a 8)
- `:P_VALIDA` → `'0'`

### Colunas necessárias *(hachurradas em amarelo)*

| Col | Campo ERP     | Nome            | Tipo    | Usado na Análise como                          |
|-----|---------------|-----------------|---------|------------------------------------------------|
| A   | CODEMP        | Emp             | Inteiro | Critério de planta (1-5)                       |
| B   | DATA          | Data            | Data    | Critério de período (serial Excel)             |
| D   | GRUPO (CASE)  | Grupo           | Texto   | Critério de tipo: "MADEIRA" / "palete" / "embalagem" |
| G   | QTDE          | Qtde            | Decimal | **Estoque de Madeira em M³** (col G da Análise) |
| H   | CUBPALETE     | Cub Total Palete| Decimal | **Estoque de PA em M³** (col K da Análise)     |

> Colunas C (Código), E (Classificação), F (UM), I (Vlr. Unit), J (Estoque Final) **não são necessárias** para este projeto.

### Como a Análise usa este dataset

```
SUMIFS(Dados_Estoque!$G:$G,          → soma Qtde (Madeira)
  Dados_Estoque!$A:$A, [CODEMP],     → por planta
  Dados_Estoque!$B:$B, [PERIODO],    → por período (serial date)
  Dados_Estoque!$D:$D, "MADEIRA")    → grupo Madeira

SUMIFS(Dados_Estoque!$H:$H,          → soma Cub Total Palete (PA)
  Dados_Estoque!$A:$A, [CODEMP],
  Dados_Estoque!$B:$B, [PERIODO],
  Dados_Estoque!$D:$D, "palete")     → grupo Palete

SUMIFS(Dados_Estoque!$G:$G,          → soma Qtde (Embalagem, para estoque inicial de PA)
  Dados_Estoque!$A:$A, [CODEMP],
  Dados_Estoque!$B:$B, [PERIODO],
  Dados_Estoque!$D:$D, "embalagem")
```

### Regra de negócio — Compensado

- Registros com `DATA < 30/04/2026`: custo via `AD_CUSTOFAM`
- Registros com `DATA >= 30/04/2026`: custo via `TGFCUS`

*(Compensado fora do escopo de análise, mas a query original ainda o processa)*

---

## Dataset 2 — Dados_Produções

**Fonte:** ⚠️ **Cadastro manual no Mitra** — informação não existe no SankhyaW
**Frequência:** Mensal, após fechamento do mês

### Estrutura do cadastro a criar no Mitra

| Campo                         | Tipo      | Obrigatório | Observação                                                  |
|-------------------------------|-----------|-------------|-------------------------------------------------------------|
| **PERÍODO** (col A)           | Data      | Sim         | Último dia do mês (serial Excel, para compatibilidade com SUMIFS) |
| **PLANTA** (col B)            | Texto     | Sim         | estrela / catalão / sengés / paulinia / pindamonhangaba *(minúsculas)* |
| **SETOR** (col C)             | Texto     | Sim         | serraria / paletes / embalagens / beneficiamento / frota / ... *(minúsculas)* |
| CONCATENADO 1 (col D)         | Calculado | —           | `PLANTA & SETOR`                                            |
| CONCATENADO 2 (col E)         | Calculado | —           | `PERÍODO & PLANTA & SETOR`                                  |
| GASTOS PRÓPRIOS (col F)       | Decimal   | Sim         | R$                                                          |
| GASTOS DE APOIO (col G)       | Decimal   | Sim         | R$                                                          |
| GASTOS PRÓPRIOS + APOIO (col H) | Calculado | —         | `F + G`                                                     |
| GASTOS CORPORATIVOS (col I)   | Decimal   | Sim         | R$                                                          |
| CUSTO TOTAL REALIZADO (col J) | Calculado | —           | `H + I`                                                     |
| **VOLUME PROCESSADO M³** (col K) | Decimal | Sim        | **Usado diretamente nas fórmulas da Análise**               |

> ⚠️ Os valores de PLANTA e SETOR devem ser em **letras minúsculas** para corresponder aos critérios `"serraria"`, `"paletes"`, `"embalagens"` usados nas fórmulas SUMIFS da aba Análise.

**Chave única:** `PERÍODO + PLANTA + SETOR`

### Como a Análise usa este dataset

```
(+) Serraria:
SUMIFS(Dados_Produções!$K:$K,
  Dados_Produções!$A:$A, [PERIODO],
  Dados_Produções!$B:$B, [PLANTA],
  Dados_Produções!$C:$C, "serraria")

(-) Produção de Paletes + Embalagens (consumo de madeira):
SUMIFS(K, A=[PERIODO], B=[PLANTA], C="paletes")
+ SUMIFS(K, A=[PERIODO], B=[PLANTA], C="embalagens")
```

---

## Dataset 3 — Dados_compras

**Fonte:** SankhyaW — script `Query_Compras.sql`
**Frequência:** Mensal
**Parâmetros:**
- `:DT.INI` / `:DT.FIN` → primeiro e último dia do mês
- `:P_EMPRESAS` → lista de CODEMPs

### Filtros fixos (hardcoded na query)

**Grupos** (nível 2 da hierarquia):
- `1010000 - TORETES`
- `11010000 - MADEIRAS SERRADAS`
- `2020000 - MADEIRAS DE EUCALIPTO`

**Operações** (`TOP.DESCROPER`):
- `COMPRA - MATÉRIA PRIMA`
- `COMPRA - MATÉRIA PRIMA - AGUAS PRATA`
- `COMPRA MP - ENTREGUE A INDUSTRIALIZADOR`
- `CONTRA NOTA - COMPRA MATERIA PRIMA`

### Colunas e posições *(hachurradas em verde)*

| Col | Campo              | Tipo    | Observação                                              |
|-----|--------------------|---------|---------------------------------------------------------|
| **A** | Período          | **Data** | `LAST_DAY(TRUNC(DTENTSAI,'MM'))` — serial Excel, NOT texto |
| **B** | CÓDIGO           | Texto   | M1 / M2 / M3                                           |
| C   | (vazio/auxiliar)   | —       | —                                                       |
| **D** | Classificação    | Texto   | 1° / 2° / 3° / Mista                                   |
| **E** | ESTRELA (M³)     | Decimal | Volume comprado — CODEMP=1                              |
| **F** | CATALÃO (M³)     | Decimal | CODEMP=2                                                |
| **G** | SENGÉS (M³)      | Decimal | CODEMP=3                                                |
| **H** | PAULINIA (M³)    | Decimal | CODEMP=4                                                |
| **I** | PINDAMONHANGABA (M³) | Decimal | CODEMP=5                                            |

> ⚠️ **Col A deve ser tipo DATE** (último dia do mês), não texto. A Análise faz: `SUMIFS(Dados_compras!E:E, Dados_compras!$A:$A, [serial_periodo])`. Se col A for texto, o SUMIFS retorna zero.

### Agregação esperada (Mitra ou na query)

A query retorna uma linha por item de NF. O Mitra deve pivotar e agregar:

```
GROUP BY LAST_DAY(TRUNC(DTENTSAI,'MM')), CLASSIFICACAO, CODEMP
SUM(QTDE_M3) → colunas E-I conforme CODEMP
```

### Como a Análise usa este dataset

```
(+) Compras do período atual, por planta:
C14 = SUMIFS(Dados_compras!E:E, Dados_compras!$A:$A, [PERIODO_ATUAL])  → ESTRELA
D14 = SUMIFS(Dados_compras!F:F, Dados_compras!$A:$A, [PERIODO_ATUAL])  → CATALÃO
... etc.
```

---

## Dataset 4 — Dados_vendas

**Fonte:** SankhyaW — script `Dados_vendas.txt` (query Oracle existente)
**Frequência:** Mensal
**Parâmetros:**
- `:P_PERIODO.INI` / `:P_PERIODO.FIN`
- `:P_CODEMP`
- `:P_TIPO` → 1=Palete, 2=Embalagem, 3=Madeira

### Colunas necessárias *(hachurradas em amarelo)*

| Col | Campo ERP   | Nome         | Tipo    | Usado na Análise como                                 |
|-----|-------------|--------------|---------|-------------------------------------------------------|
| **A** | DTNEG     | Data Ajust.  | Data    | Critério de período (serial Excel)                    |
| **F** | TIPO      | Tipo         | Texto   | Critério de tipo: "MADEIRA" / "palete" / "embalagem"  |
| **N** | CUBTOTAL  | M3 Total     | Decimal | Volume vendido em M³ (somado nas fórmulas)            |
| **V** | CODEMP    | Cód. Empresa | Inteiro | Critério de planta (1-5)                              |

### Como a Análise usa este dataset

```
(-) Saídas — Vendas de Madeira (por planta):
SUMIFS(Dados_vendas!$N:$N,
  Dados_vendas!$A:$A, [PERIODO],
  Dados_vendas!$F:$F, "MADEIRA",
  Dados_vendas!$V:$V, [CODEMP])

(-) Saídas — Vendas de Paletes:
  ... $F:$F, "palete" ...

(-) Saídas — Vendas de Embalagens:
  ... $F:$F, "embalagem" ...
```

> ⚠️ **Bug identificado:** célula G20 da aba Análise tem `#REF!` — fórmula de Vendas Madeira da planta PINDAMONHANGABA no período atual está com referência quebrada. Corrigir manualmente.

---

## Dataset 5 — Dados_transf

**Fonte:** SankhyaW — script `Query_Transferencias.sql`
**Frequência:** Mensal
**Parâmetros:**
- `:DT.INI` / `:DT.FIN`
- `:P_EMPRESAS`

### Filtros fixos

**Grupos:** mesmos de Dados_compras (TORETES, MADEIRAS SERRADAS, MADEIRAS DE EUCALIPTO)

**Operação:** `ENTRADA TRANSFENCIA DE PRODUTOS`
> ⚠️ Verificar grafia exata no SankhyaW (falta o "S" em TRANSFERÊNCIA)

### Colunas necessárias *(todas hachurradas em amarelo)*

| Col | Campo         | Tipo      | Valores / Observação                                    |
|-----|---------------|-----------|---------------------------------------------------------|
| **A** | Período     | **Data**  | `LAST_DAY(TRUNC(DTENTSAI,'MM'))` — serial Excel         |
| **B** | Produto     | Texto     | `MADEIRA` ou `KIT` *(exatamente assim, maiúsculas)*     |
| **C** | ESTRELA     | Decimal   | Volume M³ recebido — CODEMP=1                           |
| **D** | CATALÃO     | Decimal   | CODEMP=2                                                |
| **E** | SENGÉS      | Decimal   | CODEMP=3                                                |
| **F** | PAULINIA    | Decimal   | CODEMP=4                                                |
| **G** | PINDAMONHANGABA | Decimal | CODEMP=5                                              |
| **H** | TOTAL       | Calculado | `SUM(C:G)`                                              |

> ⚠️ **Col A deve ser tipo DATE** (mesmo que Dados_compras). **Col B** deve conter "MADEIRA" ou "KIT" — as fórmulas SUMIFS usam esses valores (case-insensitive no Excel, mas manter consistência).

### Como a Análise usa este dataset

```
(-) Saídas — Transferências de Madeira (planta origem):
SUMIFS(Dados_transf!C:C, Dados_transf!$A:$A, [PERIODO], Dados_transf!$B:$B, "madeira")

(-) Transferências de PA recebidas (KIT = paletes em trânsito):
SUMIFS(Dados_transf!C:C, Dados_transf!$A:$A, [PERIODO], Dados_transf!$B:$B, "kit")
```

---

## Aba Análise — Lógica de Cálculo

A aba compara dois períodos (ANTERIOR e ATUAL) em dois blocos por planta (C-G = Madeira; K-O = PA):

### Bloco Madeira (cols C–H)

```
(+) Estoque Inicial de Madeira        = SUMIFS(Estoque $G, [CODEMP], [PERIODO_ANT], Grupo="MADEIRA")
(+) Serraria                          = SUMIFS(Produções $K, [PLANTA], [PERIODO_ATU], Setor="serraria")
(+) Compras + Transf. Recebidas       = SUMIFS(Compras $E-I, [PERIODO_ATU])  ← sem filtro de MADEIRA/KIT
(-) Produção Paletes + Embalagens     = SUMIFS(Produções $K, [PLANTA], [PERIODO_ATU], Setor="paletes")
                                       + SUMIFS(Produções $K, [PLANTA], [PERIODO_ATU], Setor="embalagens")
(-) Vendas de Madeira                 = SUMIFS(Vendas $N, [PERIODO_ATU], Tipo="MADEIRA", [CODEMP])
(-) Transferências de Madeira (saída) = SUMIFS(Transf $C-G, [PERIODO_ATU], Produto="madeira")
(=) Estoque Projetado                 = Inicial + Serraria + Compras - Produção - Vendas - Transf
(=) Desvio (absoluto)                 = Estoque Atual (Período Atual) − Estoque Projetado
(=) Desvio (%)                        = Desvio / (|Desvio| + IF(Serraria=0, Produção, Serraria))
```

### Bloco PA — Produto Acabado (cols K–P)

```
(+) Estoque Inicial de Paletes        = SUMIFS(Estoque $H, [CODEMP], [PERIODO_ANT], Grupo="palete")
(+) Estoque Inicial de Embalagens     = SUMIFS(Estoque $G, [CODEMP], [PERIODO_ANT], Grupo="embalagem")
(-) Transf. de KIT Recebidas          = SUMIFS(Transf $C-G, [PERIODO_ATU], Produto="kit")
(+) Produção Paletes + Embalagens     = SUMIFS(Produções $K, [PLANTA], [PERIODO_ATU], Setor="paletes")
                                       + SUMIFS(Produções $K, [PLANTA], [PERIODO_ATU], Setor="embalagens")
(-) Vendas de Paletes                 = SUMIFS(Vendas $N, [PERIODO_ATU], Tipo="palete", [CODEMP])
(-) Vendas de Embalagens              = SUMIFS(Vendas $N, [PERIODO_ATU], Tipo="embalagem", [CODEMP])
(=) Estoque Projetado                 = Inicial_Pal + Inicial_Emb - Transf_KIT + Produção - Vendas_Pal - Vendas_Emb
(=) Desvio (absoluto)                 = (Estoque Atual Pal + Estoque Atual Emb) − Estoque Projetado
(=) Desvio (%)                        = Desvio / (|Desvio| + Produção)
```

---

## Fluxo de Atualização Mensal

```
1. Fechamento do mês no SankhyaW
2. Mitra executa automaticamente:
   a. Query_Compras.sql       (período = mês fechado)
   b. Dados_vendas.txt        (período = mês fechado)
   c. Query_Transferencias.sql (período = mês fechado)
   d. Dados_Estoque.txt       (data = último dia do mês)
3. Responsável lança manualmente Dados_Produções no Mitra
4. Mitra recalcula aba Análise automaticamente
```

---

## Pendências

| # | Item                                                                                        | Responsável |
|---|---------------------------------------------------------------------------------------------|-------------|
| 1 | Criar formulário de cadastro manual de Produções no Mitra (campos A-K, chave PERÍODO+PLANTA+SETOR) | Mitra/TI    |
| 2 | Corrigir `#REF!` em G20 da aba Análise (Vendas Madeira — PINDAMONHANGABA, período atual)   | Ailton      |
| 3 | Validar grafia exata de `ENTRADA TRANSFENCIA DE PRODUTOS` no SankhyaW                       | TI          |
| 4 | Confirmar data de corte da regra de Compensado (hoje hardcoded como 30/04/2026)             | Negócio     |
| 5 | Garantir que Mitra popula cols A de Dados_compras e Dados_transf como DATE (não texto)      | Mitra/TI    |

---

## Anexos — Scripts SQL

| Arquivo                    | Dataset          | Status    | Observação                                    |
|----------------------------|------------------|-----------|-----------------------------------------------|
| `Dados_Estoque.txt`        | Dados_Estoque    | ✅ Pronto | Query original — usar sem alteração           |
| `Query_Compras.sql`        | Dados_compras    | ✅ Pronto | Query refinada — col A retorna LAST_DAY(mês)  |
| `Dados_vendas.txt`         | Dados_vendas     | ✅ Pronto | Query original — usar sem alteração           |
| `Query_Transferencias.sql` | Dados_transf     | ✅ Pronto | Query nova — base idêntica à de Compras       |
| *(cadastro manual)*        | Dados_Produções  | ⚠️ Pendente | Formulário a criar no Mitra                 |
