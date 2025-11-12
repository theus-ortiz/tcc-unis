CREATE OR ALTER PROCEDURE [dbo].[ZINADIMPLENCIA_PYTHON]
(
    @DATA_BASE DATE
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ref_date DATE = Cast(@DATA_BASE AS DATE);
    DECLARE @ref_month_start DATE = DATEFROMPARTS(Year(@ref_date), Month(@ref_date), 1);
    DECLARE @ref_month_end DATE = EOMONTH(@ref_date);
    DECLARE @target_start DATE = Dateadd(MONTH, 1, @ref_month_start);
    DECLARE @target_end DATE = EOMONTH(@target_start);

WITH ALUNOS
     AS (SELECT DISTINCT SMATRICPL.CODCOLIGADA,
                         SMATRICPL.RA,
                         SMATRICPL.IDHABILITACAOFILIAL,
                         SMATRICPL.CODFILIAL,
                         PPESSOA.CPF,
                         SALUNO.CODCFO,
                         CASE
                           WHEN SPLETIVO.CODTIPOCURSO = 5 THEN 'EaD'
                           WHEN SPLETIVO.CODTIPOCURSO = 1 THEN 'Presencial'
                         END                                                                                                 AS MODALIDADE,
                         SCURSO.NOME                                                                                         AS NOME_CURSO,
                         Avg(Notas.NOTA)                                                                                     AS MEDIA_NOTAS,
                         SHF.CODCCUSTO                                                                                       AS CCUSTO,
                         SPLETIVO.CODTIPOCURSO,
                         Count(DISTINCT SCONTRATO.CODCONTRATO)                                                               AS QTDE_CONTRATOS,
                         DBO.FN_CALCULAIDADE(PPESSOA.DTNASCIMENTO)                                                           AS IDADE,
                         Evasao_Aluno.QTD_TRANCACANCDESIS                                                                    AS QTD_CANCELAMENTO_TRANCAMENTO,
                         DBO.FNCALCULAPERIODOENTRADADOALUNO(SMATRICPL.IDPERLET, SMATRICPL.RA, SMATRICPL.IDHABILITACAOFILIAL) AS 'MODULO_ENTRADA',
                         BOLSA.BOLSA
         FROM   SMATRICPL (NOLOCK)
                INNER JOIN SPLETIVO (NOLOCK)
                        ON SMATRICPL.CODCOLIGADA = SPLETIVO.CODCOLIGADA
                           AND SMATRICPL.IDPERLET = SPLETIVO.IDPERLET
                INNER JOIN ZMDCONTROLMENSEDUCONNECT ZMD (NOLOCK)
                        ON SPLETIVO.CODCOLIGADA = ZMD.CODCOLIGADA
                           AND SPLETIVO.IDPERLET = ZMD.IDPERLET
                           AND ZMD.TIPO = 5
                INNER JOIN SHABILITACAOFILIAL SHF (NOLOCK)
                        ON SMATRICPL.CODCOLIGADA = SHF.CODCOLIGADA
                           AND SMATRICPL.IDHABILITACAOFILIAL = SHF.IDHABILITACAOFILIAL
                INNER JOIN SCURSO (NOLOCK)
                        ON SHF.CODCOLIGADA = SCURSO.CODCOLIGADA
                           AND SHF.CODCURSO = SCURSO.CODCURSO
                INNER JOIN SALUNO (NOLOCK)
                        ON SMATRICPL.CODCOLIGADA = SALUNO.CODCOLIGADA
                           AND SMATRICPL.RA = SALUNO.RA
                INNER JOIN PPESSOA (NOLOCK)
                        ON SALUNO.CODPESSOA = PPESSOA.CODIGO
                LEFT JOIN SCONTRATO (NOLOCK)
                       ON SCONTRATO.RA = SMATRICPL.RA
                          AND SCONTRATO.IDHABILITACAOFILIAL = SMATRICPL.IDHABILITACAOFILIAL
                          AND SCONTRATO.CODFILIAL = SMATRICPL.CODFILIAL
                          AND SCONTRATO.CODTIPOCURSO = SPLETIVO.CODTIPOCURSO
                          AND SCONTRATO.DTCANCELAMENTO IS NULL
                OUTER APPLY (SELECT NOTA
                             FROM   SHISTDISCCONCLUIDAS (NOLOCK)
                             WHERE  SHISTDISCCONCLUIDAS.CODCOLIGADA = SMATRICPL.CODCOLIGADA
                                    AND SHISTDISCCONCLUIDAS.RA = SMATRICPL.RA
                                    AND SHISTDISCCONCLUIDAS.IDHABILITACAOFILIAL = SMATRICPL.IDHABILITACAOFILIAL
                             UNION ALL
                             SELECT NOTA
                             FROM   SHISTDISCPENDENTES (NOLOCK)
                             WHERE  SHISTDISCPENDENTES.CODCOLIGADA = SMATRICPL.CODCOLIGADA
                                    AND SHISTDISCPENDENTES.RA = SMATRICPL.RA
                                    AND SHISTDISCPENDENTES.IDHABILITACAOFILIAL = SMATRICPL.IDHABILITACAOFILIAL) Notas
                OUTER APPLY (SELECT Count(MATRICPL.RA) AS QTD_TRANCACANCDESIS
                             FROM   SMATRICPL MATRICPL (NOLOCK)
                             WHERE  MATRICPL.RA = SMATRICPL.RA
                                    AND ( MATRICPL.CODSTATUS IN (SELECT CODSTATUS
                                                                 FROM   SSTATUS
                                                                 WHERE  DESCRICAO = 'Desistente')
                                           OR MATRICPL.CODSTATUS IN (SELECT CODSTATUS
                                                                     FROM   SSTATUS
                                                                     WHERE  DESCRICAO = 'Cancelado')
                                           OR MATRICPL.CODSTATUS IN (SELECT CODSTATUS
                                                                     FROM   SSTATUS
                                                                     WHERE  DESCRICAO = 'Trancado') )) Evasao_Aluno
                OUTER APPLY (SELECT Avg(SBOLSAALUNO.DESCONTO) AS 'BOLSA'
                             FROM   SCONTRATO SC_BOLSA(NOLOCK)
                                    INNER JOIN SBOLSAALUNO (NOLOCK)
                                            ON SC_BOLSA.CODCOLIGADA = SBOLSAALUNO.CODCOLIGADA
                                               AND SC_BOLSA.RA = SBOLSAALUNO.RA
                                               AND SC_BOLSA.IDPERLET = SBOLSAALUNO.IDPERLET
                                               AND SC_BOLSA.CODCONTRATO = SBOLSAALUNO.CODCONTRATO
                                               AND SBOLSAALUNO.TIPODESC = 'P'
                                               AND SBOLSAALUNO.CODSERVICO IN ( 2, 340 )
                                    INNER JOIN SBOLSA
                                            ON SBOLSAALUNO.CODCOLIGADA = SBOLSA.CODCOLIGADA
                                               AND SBOLSAALUNO.CODBOLSA = SBOLSA.CODBOLSA
                                               AND SBOLSA.NOME NOT LIKE '%PONTUALIDAD%'
                             WHERE  SC_BOLSA.RA = SMATRICPL.RA
                                    AND SC_BOLSA.IDHABILITACAOFILIAL = SMATRICPL.IDHABILITACAOFILIAL) BOLSA
         WHERE  1 = 1
                AND @ref_date BETWEEN ZMD.DATA_INICIAL AND ZMD.DATA_FINAL
                AND SPLETIVO.CODTIPOCURSO IN ( 1, 5 )
                AND SMATRICPL.CODSTATUS IN (SELECT CODSTATUS
                                            FROM   SSTATUS
                                            WHERE  DESCRICAO = 'Cursando')
                AND SMATRICPL.CODTIPOMAT IN (SELECT CODTIPOMAT
                                             FROM   STIPOMATRICULA
                                             WHERE  DESCRICAO = 'Rematrícula')
         GROUP  BY SMATRICPL.CODCOLIGADA,
                   SMATRICPL.RA,
                   SMATRICPL.IDHABILITACAOFILIAL,
                   SMATRICPL.CODFILIAL,
                   PPESSOA.CPF,
                   SALUNO.CODCFO,
                   SPLETIVO.CODTIPOCURSO,
                   SCURSO.NOME,
                   SHF.CODCCUSTO,
                   PPESSOA.DTNASCIMENTO,
                   Evasao_Aluno.QTD_TRANCACANCDESIS,
                   SMATRICPL.IDPERLET,
                   BOLSA.BOLSA
         HAVING Count(DISTINCT SCONTRATO.CODCONTRATO) > 1),
     ULTIMOS_LANCAMENTOS
     AS (SELECT FLAN.CODCFO,
                FLAN.CODCCUSTO,
                ISNULL(Count(FLAN.IDLAN), 0)                                                               AS TOTALPARCELAS,
                ISNULL(Sum(CASE
                             WHEN FLAN.STATUSLAN = 1 THEN 1
                             ELSE 0
                           END), 0)                                                                        AS PARCELASPAGAS,
                ISNULL(CASE
                         WHEN Sum(CASE
                                    WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN 1
                                    ELSE 0
                                  END) > 0 THEN 1
                         ELSE 0
                       END, 0)                                                                             AS PAGOUCOMJUROS,
                ISNULL(Count(DISTINCT CASE
                                        WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO
                                             AND FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -5, @ref_month_end) THEN FORMAT(FLAN.DATAVENCIMENTO, 'yyyyMM')
                                      END), 0)                                                             AS MESES_ATRASO_6M,
                ISNULL(Count(DISTINCT CASE
                                        WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO
                                             AND FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -11, @ref_month_end) THEN FORMAT(FLAN.DATAVENCIMENTO, 'yyyyMM')
                                      END), 0)                                                             AS MESES_ATRASO_12M,
                ISNULL(Avg(CASE
                             WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN Datediff(DAY, FLAN.DATAVENCIMENTO, FLAN.DATABAIXA)
                           END), 0)                                                                        AS MEDIA_DIAS_ATRASO,
                ISNULL(Max(CASE
                             WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN Datediff(DAY, FLAN.DATAVENCIMENTO, FLAN.DATABAIXA)
                           END), 0)                                                                        AS MAX_DIAS_ATRASO,
                ISNULL(Cast(Sum(CASE
                                  WHEN FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN 1
                                  ELSE 0
                                END) * 1.0 / NULLIF(Count(FLAN.IDLAN), 0) AS DECIMAL(10, 4)), 0)           AS PERCENTUAL_ATRASO,
                ISNULL(CASE
                         WHEN Sum(CASE
                                    WHEN FLAN.STATUSLAN IN ( 0, 4 )
                                         AND FLAN.DATABAIXA IS NULL THEN 1
                                    ELSE 0
                                  END) > 0 THEN 1
                         ELSE 0
                       END, 0)                                                                             AS POSSUI_DEBITO_ATIVO,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -0, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end THEN 1
                             ELSE 0
                           END), 0)                                                                        AS TOTAL_1M,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -0, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                  AND ( FLAN.DATABAIXA IS NULL
                                         OR FLAN.DATABAIXA > FLAN.DATAVENCIMENTO ) THEN 1
                             ELSE 0
                           END), 0)                                                                        AS LATE_1M,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -2, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end THEN 1
                             ELSE 0
                           END), 0)                                                                        AS TOTAL_3M,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -2, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                  AND ( FLAN.DATABAIXA IS NULL
                                         OR FLAN.DATABAIXA > FLAN.DATAVENCIMENTO ) THEN 1
                             ELSE 0
                           END), 0)                                                                        AS LATE_3M,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -5, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end THEN 1
                             ELSE 0
                           END), 0)                                                                        AS TOTAL_6M,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -5, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                  AND ( FLAN.DATABAIXA IS NULL
                                         OR FLAN.DATABAIXA > FLAN.DATAVENCIMENTO ) THEN 1
                             ELSE 0
                           END), 0)                                                                        AS LATE_6M,
                ISNULL(Avg(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -2, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                  AND FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN Datediff(DAY, FLAN.DATAVENCIMENTO, FLAN.DATABAIXA)
                           END), 0)                                                                        AS MEDIA_DIAS_ATRASO_3M,
                ISNULL(Stdev(CASE
                               WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -5, @ref_month_end)
                                    AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                    AND FLAN.DATABAIXA > FLAN.DATAVENCIMENTO THEN Datediff(DAY, FLAN.DATAVENCIMENTO, FLAN.DATABAIXA)
                             END), 0)                                                                      AS STD_DIAS_ATRASO_6M,
                ISNULL(Datediff(DAY, (SELECT Max(FL2.DATABAIXA)
                                      FROM   FLAN FL2 (NOLOCK)
                                      WHERE  FL2.CODCFO = FLAN.CODCFO
                                             AND FL2.CODCCUSTO = FLAN.CODCCUSTO
                                             AND FL2.DATABAIXA IS NOT NULL
                                             AND FL2.DATABAIXA <= @ref_month_end), @ref_month_end), 99999) AS DAYS_SINCE_LAST_PAYMENT,
                ISNULL(Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO >= Dateadd(MONTH, -11, @ref_month_end)
                                  AND FLAN.DATAVENCIMENTO <= @ref_month_end
                                  AND FLAN.STATUSLAN IN ( 0, 4 )
                                  AND FLAN.DATABAIXA IS NULL THEN 1
                             ELSE 0
                           END), 0)                                                                        AS COUNT_DEBITOS_ABERTOS_12M
         FROM   FLAN (NOLOCK)
                INNER JOIN ALUNOS
                        ON FLAN.CODCFO = ALUNOS.CODCFO
                           AND FLAN.CODCCUSTO = ALUNOS.CCUSTO
         WHERE  FLAN.STATUSLAN IN ( 0, 1, 4 )
                AND FLAN.CODTDO = '02.0004'
                AND FLAN.DATAVENCIMENTO <= @ref_month_end
         GROUP  BY FLAN.CODCFO,
                   FLAN.CODCCUSTO),
     TARGET_INADIMPLENCIA
     AS (SELECT FLAN.CODCFO,
                FLAN.CODCCUSTO,
                CASE
                  WHEN Sum(CASE
                             WHEN FLAN.DATAVENCIMENTO BETWEEN @target_start AND @target_end
                                  AND ( ( FLAN.DATABAIXA IS NULL
                                          AND FLAN.DATAVENCIMENTO <= @target_end )
                                         OR ( FLAN.DATABAIXA > FLAN.DATAVENCIMENTO ) ) THEN 1
                             ELSE 0
                           END) > 0 THEN 1
                  ELSE 0
                END AS INADIMPLENTE
         FROM   FLAN (NOLOCK)
                INNER JOIN ALUNOS
                        ON FLAN.CODCFO = ALUNOS.CODCFO
                           AND FLAN.CODCCUSTO = ALUNOS.CCUSTO
         WHERE  FLAN.CODTDO = '02.0004'
                AND FLAN.STATUSLAN IN ( 0, 1, 4 )
         GROUP  BY FLAN.CODCFO,
                   FLAN.CODCCUSTO)
SELECT A.RA,
       /*A.CPF,*/
       A.MODALIDADE,
       A.NOME_CURSO,
       A.IDADE,
       A.QTD_CANCELAMENTO_TRANCAMENTO,
       Cast(A.MEDIA_NOTAS AS DECIMAL(10, 2)) AS MEDIA_NOTAS,
       Count(SHISTDISCPENDENTES.CODCOLIGADA) AS NUMERO_REPROVACOES,
       Cast(CASE
              WHEN ULTIMOS_LANCAMENTOS.TOTALPARCELAS > 0 THEN CONVERT(DECIMAL(10, 2), ULTIMOS_LANCAMENTOS.PARCELASPAGAS) / ULTIMOS_LANCAMENTOS.TOTALPARCELAS
              ELSE 0
            END AS DECIMAL(10, 2))           AS PERCENTUALPAGO,
       ULTIMOS_LANCAMENTOS.MESES_ATRASO_6M,
       ULTIMOS_LANCAMENTOS.MESES_ATRASO_12M,
       ULTIMOS_LANCAMENTOS.MEDIA_DIAS_ATRASO,
       ULTIMOS_LANCAMENTOS.MAX_DIAS_ATRASO,
       ULTIMOS_LANCAMENTOS.PERCENTUAL_ATRASO,
       ULTIMOS_LANCAMENTOS.POSSUI_DEBITO_ATIVO,
       ULTIMOS_LANCAMENTOS.TOTAL_1M,
       ULTIMOS_LANCAMENTOS.LATE_1M,
       CASE
         WHEN ULTIMOS_LANCAMENTOS.TOTAL_1M > 0 THEN Cast(ULTIMOS_LANCAMENTOS.LATE_1M * 1.0 / ULTIMOS_LANCAMENTOS.TOTAL_1M AS DECIMAL(10, 4))
         ELSE 0
       END                                   AS PERCENTUAL_ATRASO_1M,
       ULTIMOS_LANCAMENTOS.TOTAL_3M,
       ULTIMOS_LANCAMENTOS.LATE_3M,
       CASE
         WHEN ULTIMOS_LANCAMENTOS.TOTAL_3M > 0 THEN Cast(ULTIMOS_LANCAMENTOS.LATE_3M * 1.0 / ULTIMOS_LANCAMENTOS.TOTAL_3M AS DECIMAL(10, 4))
         ELSE 0
       END                                   AS PERCENTUAL_ATRASO_3M,
       ULTIMOS_LANCAMENTOS.TOTAL_6M,
       ULTIMOS_LANCAMENTOS.LATE_6M,
       CASE
         WHEN ULTIMOS_LANCAMENTOS.TOTAL_6M > 0 THEN Cast(ULTIMOS_LANCAMENTOS.LATE_6M * 1.0 / ULTIMOS_LANCAMENTOS.TOTAL_6M AS DECIMAL(10, 4))
         ELSE 0
       END                                   AS PERCENTUAL_ATRASO_6M,
       CASE
         WHEN ULTIMOS_LANCAMENTOS.TOTAL_3M > 0 THEN Cast(( CASE
                                                             WHEN ULTIMOS_LANCAMENTOS.TOTAL_1M > 0 THEN ULTIMOS_LANCAMENTOS.LATE_1M * 1.0 / ULTIMOS_LANCAMENTOS.TOTAL_1M
                                                             ELSE 0
                                                           END ) - ( CASE
                                                                       WHEN ULTIMOS_LANCAMENTOS.TOTAL_3M > 0 THEN ULTIMOS_LANCAMENTOS.LATE_3M * 1.0 / ULTIMOS_LANCAMENTOS.TOTAL_3M
                                                                       ELSE 0
                                                                     END ) AS DECIMAL(10, 4))
         ELSE 0
       END                                   AS TREND_PERCENTUAL_ATRASO_1M_MINUS_3M,
       ULTIMOS_LANCAMENTOS.MEDIA_DIAS_ATRASO_3M,
       ULTIMOS_LANCAMENTOS.STD_DIAS_ATRASO_6M,
       ULTIMOS_LANCAMENTOS.DAYS_SINCE_LAST_PAYMENT,
       ULTIMOS_LANCAMENTOS.COUNT_DEBITOS_ABERTOS_12M,
       ISNULL(T.INADIMPLENTE, 0)             AS INADIMPLENTE,
       A.MODULO_ENTRADA                      AS 'ENTRY_MODULE',
       CASE
         WHEN ( ( Month(@ref_date) IN ( 1, 7 )
                  AND A.MODULO_ENTRADA IN ( 1, 3 ) )
                 OR ( Month(@ref_date) IN ( 4, 10 )
                      AND A.MODULO_ENTRADA IN ( 2, 4 ) ) ) THEN 1
         ELSE 0
       END                                   AS FLAG_REMATRICULA,
       A.BOLSA                               AS 'BOLSA_ALUNO'
FROM   ALUNOS A
       LEFT JOIN SHISTDISCPENDENTES (NOLOCK)
              ON A.CODCOLIGADA = SHISTDISCPENDENTES.CODCOLIGADA
                 AND A.RA = SHISTDISCPENDENTES.RA
                 AND A.IDHABILITACAOFILIAL = SHISTDISCPENDENTES.IDHABILITACAOFILIAL
                 AND ( SHISTDISCPENDENTES.STATUS LIKE 'Reprovado%'
                        OR SHISTDISCPENDENTES.STATUS LIKE '%Recu%' )
       LEFT JOIN ULTIMOS_LANCAMENTOS
              ON A.CODCFO = ULTIMOS_LANCAMENTOS.CODCFO
                 AND A.CCUSTO = ULTIMOS_LANCAMENTOS.CODCCUSTO
       LEFT JOIN TARGET_INADIMPLENCIA T
              ON A.CODCFO = T.CODCFO
                 AND A.CCUSTO = T.CODCCUSTO
GROUP  BY A.CODCOLIGADA,
          A.IDHABILITACAOFILIAL,
          /*A.CPF,*/
          A.CODCFO,
          A.MEDIA_NOTAS,
          A.MODALIDADE,
          A.NOME_CURSO,
          A.RA,
          A.QTDE_CONTRATOS,
          ULTIMOS_LANCAMENTOS.TOTALPARCELAS,
          ULTIMOS_LANCAMENTOS.PARCELASPAGAS,
          A.IDADE,
          A.QTD_CANCELAMENTO_TRANCAMENTO,
          ULTIMOS_LANCAMENTOS.PAGOUCOMJUROS,
          ULTIMOS_LANCAMENTOS.MESES_ATRASO_6M,
          ULTIMOS_LANCAMENTOS.MESES_ATRASO_12M,
          ULTIMOS_LANCAMENTOS.MEDIA_DIAS_ATRASO,
          ULTIMOS_LANCAMENTOS.MAX_DIAS_ATRASO,
          ULTIMOS_LANCAMENTOS.PERCENTUAL_ATRASO,
          ULTIMOS_LANCAMENTOS.POSSUI_DEBITO_ATIVO,
          ULTIMOS_LANCAMENTOS.TOTAL_1M,
          ULTIMOS_LANCAMENTOS.LATE_1M,
          ULTIMOS_LANCAMENTOS.TOTAL_3M,
          ULTIMOS_LANCAMENTOS.LATE_3M,
          ULTIMOS_LANCAMENTOS.TOTAL_6M,
          ULTIMOS_LANCAMENTOS.LATE_6M,
          ULTIMOS_LANCAMENTOS.MEDIA_DIAS_ATRASO_3M,
          ULTIMOS_LANCAMENTOS.STD_DIAS_ATRASO_6M,
          ULTIMOS_LANCAMENTOS.DAYS_SINCE_LAST_PAYMENT,
          ULTIMOS_LANCAMENTOS.COUNT_DEBITOS_ABERTOS_12M,
          T.INADIMPLENTE,
          A.MODULO_ENTRADA,
          A.BOLSA 

END
GO