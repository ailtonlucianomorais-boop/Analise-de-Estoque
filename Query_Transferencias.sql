/* ============================================================
   PROJETO MITRA — ANÁLISE DE ESTOQUE
   Dataset: Dados_transf
   Origem : SankhyaW (Oracle)
   Escopo : Entradas por transferência entre plantas

   Grupos  : 1010000-TORETES | 11010000-MADEIRAS SERRADAS | 2020000-MADEIRAS DE EUCALIPTO
   Operação: ENTRADA TRANSFENCIA DE PRODUTOS

   Parâmetros Mitra:
     :DT.INI    → primeiro dia do mês de referência
     :DT.FIN    → último dia do mês de referência
     :P_EMPRESAS → lista de CODEMPs (ex: 1,2,3,4,5)

   Observação: o custo de transferência usa o custo gerencial (CUSGER)
   da tabela TGFCUS, pois não há NF de compra associada.
   ============================================================ */

SELECT DISTINCT * FROM (

SELECT
    CAB.CODEMP,
    PLA.NOME                                        AS PLANTA,
    LAST_DAY(TRUNC(CAB.DTENTSAI, 'MM'))             AS PERIODO,   -- DATE: último dia do mês (serial Excel p/ SUMIFS)
    CAB.DTENTSAI                                    AS DATA,
    CAB.NUNOTA,
    CAB.NUMNOTA                                     AS NOTA_FISCAL,
    TOP.DESCROPER                                   AS OPERACAO,
    PAR.NOMEPARC                                    AS ORIGEM,           -- planta remetente
    CAB.CODTIPOPER                                  AS COD_TOP,
    PRO.CODPROD,
    PRO.DESCRPROD                                   AS PRODUTO,
    CASE WHEN PRO.AD_CLASSIFICACAO = 1 THEN '1°'
         WHEN PRO.AD_CLASSIFICACAO = 2 THEN '2°'
         WHEN PRO.AD_CLASSIFICACAO = 3 THEN '3°'
         WHEN PRO.AD_CLASSIFICACAO = 4 THEN 'Mista'
    END                                             AS CLASSIFICACAO,
    /* Grupo nível 2 da hierarquia */
    CASE
        WHEN GRU.GRAU = 4 THEN
            (SELECT GRU2.CODGRUPOPROD || ' - ' || GRU2.DESCRGRUPOPROD
               FROM TGFGRU GRU4, TGFGRU GRU3, TGFGRU GRU2
              WHERE GRU4.CODGRUPAI = GRU3.CODGRUPOPROD
                AND GRU3.CODGRUPAI = GRU2.CODGRUPOPROD
                AND GRU4.GRAU = 4 AND GRU3.GRAU = 3 AND GRU2.GRAU = 2
                AND GRU4.CODGRUPOPROD = GRU.CODGRUPOPROD)
        WHEN GRU.GRAU = 3 THEN
            (SELECT GRU2.CODGRUPOPROD || ' - ' || GRU2.DESCRGRUPOPROD
               FROM TGFGRU GRU3, TGFGRU GRU2
              WHERE GRU3.CODGRUPAI = GRU2.CODGRUPOPROD
                AND GRU3.GRAU = 3 AND GRU2.GRAU = 2
                AND GRU3.CODGRUPOPROD = GRU.CODGRUPOPROD)
        ELSE GRU.CODGRUPOPROD || ' - ' || GRU.DESCRGRUPOPROD
    END                                             AS GRUPO,
    PRO.NCM,
    PRO.CODVOL                                      AS UM,
    ITE.CONTROLE,
    ITE.CODCFO                                      AS CFOP,
    /* Volume em M³ (função padrão Sankhya) */
    QTDEVOLPADRAO2(ITE.CODPROD, ITE.QTDNEG, PRO.CODVOL, ITE.CONTROLE)   AS QTDE_M3,
    ITE.VLRTOT                                                            AS VLR_OPERACAO,
    /* Custo pelo custo gerencial (CUSGER) — sem NF de compra */
    NVL(
        (SELECT CUS.CUSGER
           FROM TGFCUS CUS
          WHERE CUS.CODPROD = ITE.CODPROD
            AND CUS.CODEMP  = CAB.CODEMP
            AND CUS.DTATUAL <= CAB.DTENTSAI
          ORDER BY CUS.DTATUAL DESC
          FETCH FIRST 1 ROWS ONLY),
        ITE.VLRTOT / QTDEVOLPADRAO2(ITE.CODPROD, ITE.QTDNEG, PRO.CODVOL, ITE.CONTROLE)
    )                                                                     AS CUSTO_UNIT,
    NVL(
        (SELECT CUS.CUSGER
           FROM TGFCUS CUS
          WHERE CUS.CODPROD = ITE.CODPROD
            AND CUS.CODEMP  = CAB.CODEMP
            AND CUS.DTATUAL <= CAB.DTENTSAI
          ORDER BY CUS.DTATUAL DESC
          FETCH FIRST 1 ROWS ONLY),
        ITE.VLRTOT / QTDEVOLPADRAO2(ITE.CODPROD, ITE.QTDNEG, PRO.CODVOL, ITE.CONTROLE)
    ) * QTDEVOLPADRAO2(ITE.CODPROD, ITE.QTDNEG, PRO.CODVOL, ITE.CONTROLE) AS VLR_CUSTO

FROM TGFCAB CAB
/* Validação CODEMP x Planta */
INNER JOIN TPRPLP PLA ON PLA.CODEMP = CAB.CODEMP
INNER JOIN TGFITE ITE ON ITE.NUNOTA  = CAB.NUNOTA
INNER JOIN TGFPRO PRO ON PRO.CODPROD = ITE.CODPROD
INNER JOIN TGFPAR PAR ON PAR.CODPARC = CAB.CODPARC
INNER JOIN TGFTOP TOP ON TOP.CODTIPOPER = CAB.CODTIPOPER
                      AND TOP.DHALTER   = CAB.DHTIPOPER
INNER JOIN TGFGRU GRU ON GRU.CODGRUPOPROD = PRO.CODGRUPOPROD

WHERE CAB.DTENTSAI BETWEEN :DT.INI AND :DT.FIN
  AND CAB.CODEMP IN :P_EMPRESAS
  AND PLA.CODEMP NOT IN (51, 0, 53, 54, 999)   -- exclui empresas auxiliares
  AND TOP.DESCROPER = 'ENTRADA TRANSFENCIA DE PRODUTOS'

) A
WHERE A.GRUPO IN (
    '1010000 - TORETES',
    '11010000 - MADEIRAS SERRADAS',
    '2020000 - MADEIRAS DE EUCALIPTO'
)
ORDER BY A.CODEMP, A.DATA, A.GRUPO, A.CLASSIFICACAO, A.ORIGEM
