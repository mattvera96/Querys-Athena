WITH fechas AS (
  SELECT
    date_trunc('month', CAST(max(partition_date) AS DATE)) AS max_periodo
  FROM gv_staging.gv_bcp_crc_depositos_por_persona
),
params AS (
  SELECT
    substr(cast(date_trunc('month', date_add('month', -5, max_periodo)) AS varchar),1,7) AS p1,
    substr(cast(date_trunc('month', date_add('month', -4, max_periodo)) AS varchar),1,7) AS p2,
    substr(cast(date_trunc('month', date_add('month', -3, max_periodo)) AS varchar),1,7) AS p3,
    substr(cast(date_trunc('month', date_add('month', -2, max_periodo)) AS varchar),1,7) AS p4,
    substr(cast(date_trunc('month', date_add('month', -1, max_periodo)) AS varchar),1,7) AS p5,
    substr(cast(max_periodo AS varchar),1,7) AS p6
  FROM fechas
),
base AS (
  SELECT
    numerodocumento,
    codtipodocumento,
    substr(cast(date_trunc('month', CAST(partition_date AS DATE)) AS varchar),1,7) AS depos_periodo,
    SUM(CAST(totaldepositossistema AS DOUBLE)) AS depos_total
  FROM gv_staging.gv_bcp_crc_depositos_por_persona
  WHERE CAST(partition_date AS DATE) >= (
    SELECT date_trunc('month', date_add('month', -5, max_periodo)) FROM fechas
  )
  GROUP BY numerodocumento, codtipodocumento, nombres, apellidos, substr(cast(date_trunc('month', CAST(partition_date AS DATE)) AS varchar),1,7)
),
pivot AS (
  SELECT
    b.numerodocumento,
    b.codtipodocumento,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p1 THEN b.depos_total END), 0.0) AS depos_mes_1,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p2 THEN b.depos_total END), 0.0) AS depos_mes_2,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p3 THEN b.depos_total END), 0.0) AS depos_mes_3,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p4 THEN b.depos_total END), 0.0) AS depos_mes_4,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p5 THEN b.depos_total END), 0.0) AS depos_mes_5,
    COALESCE(MAX(CASE WHEN b.depos_periodo = p.p6 THEN b.depos_total END), 0.0) AS depos_mes_6
  FROM base b
  CROSS JOIN params p
  GROUP BY b.numerodocumento, b.codtipodocumento
),
FINAL AS (
SELECT
  numerodocumento,
  codtipodocumento,
  depos_mes_1,
  depos_mes_2,
  depos_mes_3,
  depos_mes_4,
  depos_mes_5,
  depos_mes_6,
  -- Promedio 6M (solo sobre valores > 0)
  CASE
    WHEN (
      (CASE WHEN depos_mes_1 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_2 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_3 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_4 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_5 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_6 > 0 THEN 1 ELSE 0 END)
    ) > 0
    THEN (
      depos_mes_1 + depos_mes_2 + depos_mes_3 + depos_mes_4 + depos_mes_5 + depos_mes_6
    ) / (
      (CASE WHEN depos_mes_1 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_2 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_3 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_4 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_5 > 0 THEN 1 ELSE 0 END) +
      (CASE WHEN depos_mes_6 > 0 THEN 1 ELSE 0 END)
    )
    ELSE 0
  END AS depos_promedio_6m,
  -- Tendencia lineal (pendiente 6M)
  (
    (6 * (1*depos_mes_1 + 2*depos_mes_2 + 3*depos_mes_3 + 4*depos_mes_4 + 5*depos_mes_5 + 6*depos_mes_6)
     - 21 * (depos_mes_1 + depos_mes_2 + depos_mes_3 + depos_mes_4 + depos_mes_5 + depos_mes_6)
    ) / 105.0
  ) AS depos_tendencia_6m
FROM pivot
ORDER BY numerodocumento
),
PERSONAS AS (
    SELECT DISTINCT
        NRO_DOCUMENTO,
        COD_PERSONA,
        NOMBRE_COMPLETO,
        DESC_TIPO_PERSONA
    FROM UENO_COMMON.DIM_PERSONA
),
PASIVOS AS (
SELECT 
        COD_PERSONA,
        SUM(CASE WHEN MARCA = 'AHORRO' THEN CAST(SALDO_GS AS BIGINT) ELSE NULL END) SALDO_AH_VISTA ,
        MAX(CASE WHEN MARCA = 'CDA' THEN 'SI' ELSE 'NO' END) AS POSEE_CDA
        FROM UENO_COMMON.STK_CARTERA_PASIVA
    WHERE CAST(PARTITION_DATE AS DATE) IN (DATE'2025-12-24')
      AND ESTADO_COD <> 'C'
    GROUP BY 1
)
SELECT -- F.depos_mes_6 ,
 distinct P.COD_PERSONA--,
--PA.POSEE_CDA,
--SALDO_AH_VISTA
FROM FINAL F 
INNER JOIN PERSONAS P ON F.numerodocumento=P.NRO_DOCUMENTO
INNER JOIN PASIVOS PA ON CAST(P.COD_PERSONA  AS VARCHAR)=PA.COD_PERSONA 
WHERE depos_mes_6 >5000000 
AND P.COD_PERSONA IS NOT NULL
AND  SALDO_AH_VISTA<2000000
AND POSEE_CDA='NO'

