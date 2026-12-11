
WITH  
CLUSTER_TRX_TC AS (

        WITH TX_TC AS (
            SELECT 
                t.nro_comprobante,
                date(substring(fec_operacion,1,10)) AS FECHA,
                CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
                c.cod_persona
            FROM AwsDataCatalog.ueno_staging.ueno_tarjetas_ah_con_dia_det t
            LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
              ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
              AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
            WHERE 1=1
              AND  t.nro_cuenta = t.cta_externa 
              AND t.fec_operacion <> '1'
              AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
              AND t.partition_date >= '2025-09-01' 
              AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
              AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) >=100000 
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual
            FROM TX_TC
            GROUP BY 1
        ),
        
        ESTADISTICAS AS (
            SELECT 
                *,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
            FROM METRICAS_USUARIO
        ),
        
        FILTRADO_BASES AS (
            SELECT 
                *,
                (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
            FROM ESTADISTICAS
        ),
        
        -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
        NORMALES_RANKING AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS INT) as tx_promedio_mensual,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        )
        
        --- RESULTADO FINAL ---
        SELECT 
            cod_persona,
            'TRX_TC' AS RETO,
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 1
                WHEN cluster_id IN (6,7) THEN 2
                WHEN cluster_id IN (8) THEN 3
                WHEN cluster_id IN (9) THEN 4
                WHEN cluster_id IN (10) THEN 5
                WHEN cluster_id IN(11)THEN 6
            END AS cluster_reto, 
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 3
                WHEN cluster_id IN (6,7) THEN 6
                WHEN cluster_id IN (8) THEN 8
                WHEN cluster_id IN (9) THEN 12
                WHEN cluster_id IN (10) THEN 20
                WHEN cluster_id IN (11) THEN tx_promedio_mensual
            END AS meta
        FROM UNIVERSO_COMPLETO
),
CLUSTER_TRX_TD AS (
        WITH TX_TC AS (
            SELECT 
                t.nro_comprobante,
                date(substring(fec_operacion,1,10)) AS FECHA,
                CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
                c.cod_persona
            FROM AwsDataCatalog.ueno_staging.ueno_tarjetas_ah_con_dia_det t
            LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
              ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
              AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
            WHERE 1=1
              AND  t.nro_cuenta <> t.cta_externa
              AND t.fec_operacion <> '1'
              AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
              AND t.partition_date >= '2025-09-01' 
              AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
              AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) >= 50000 
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual
            FROM TX_TC
            GROUP BY 1
        ),
        
        ESTADISTICAS AS (
            SELECT 
                *,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
            FROM METRICAS_USUARIO
        ),
        
        FILTRADO_BASES AS (
            SELECT 
                *,
                (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
            FROM ESTADISTICAS
        ),
        
        -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
        NORMALES_RANKING AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS INT) as tx_promedio_mensual,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        )
        
        --- RESULTADO FINAL ---
        SELECT 
            cod_persona,
            'TRX_TD' AS RETO,
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 1
                WHEN cluster_id IN (6,7) THEN 2
                WHEN cluster_id IN (8) THEN 3
                WHEN cluster_id IN (9) THEN 4
                WHEN cluster_id IN (10) THEN 5
                WHEN cluster_id IN(11) THEN 6
            END AS cluster_reto, 
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 3
                WHEN cluster_id IN (6,7) THEN 6
                WHEN cluster_id IN (8) THEN 8
                WHEN cluster_id IN (9) THEN 12
                WHEN cluster_id IN (10) THEN 20
                WHEN cluster_id IN (11) THEN tx_promedio_mensual
            END AS meta
        FROM UNIVERSO_COMPLETO
),
CLUSTER_TRX_PS AS (
     WITH TX_PS AS (
     select cod_nro_transaccion,
       date(dt_fecha_pago) as FECHA,
       CAST(fc_monto_transaccion AS BIGINT) AS MONTO_PAGO,
       d.cod_persona
    from ueno_common.fact_ps_pago  f
    join ueno_common.dim_persona d 
      on d.cod_persona = f.cod_persona 
      and d.cod_tipo_persona = 'F'
    WHERE 1=1      
      and flag_reversado = false
      and desc_movimiento <> 'SUSCRIP SONY ONE'
      AND CAST(fc_monto_transaccion AS BIGINT)>=20000
      AND date(dt_fecha_pago) BETWEEN date'2025-09-01' AND date'2025-12-30'
     ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual
            FROM TX_PS
            GROUP BY 1
        ),
        
        ESTADISTICAS AS (
            SELECT 
                *,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
            FROM METRICAS_USUARIO
        ),
        
        FILTRADO_BASES AS (
            SELECT 
                *,
                (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
            FROM ESTADISTICAS
        ),
        
        -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
        NORMALES_RANKING AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS INT) as tx_promedio_mensual,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        )
        
        --- RESULTADO FINAL ---
        SELECT 
            CAST(cod_persona AS VARCHAR) AS cod_persona ,
            'TRX_PS' AS RETO,
            CASE 
                WHEN cluster_id IN (1,2,3,4) THEN 1
                WHEN cluster_id IN (5,6,7) THEN 2
                WHEN cluster_id IN (8) THEN 3
                WHEN cluster_id IN (9) THEN 4
                WHEN cluster_id IN (10) THEN 5
                WHEN cluster_id IN(11) THEN 6
            END AS cluster_reto, 
            CASE 
                WHEN cluster_id IN (1,2,3,4) THEN 3
                WHEN cluster_id IN (5,6,7) THEN 6
                WHEN cluster_id IN (8) THEN 8
                WHEN cluster_id IN (9) THEN 10
                WHEN cluster_id IN (10) THEN 18
                WHEN cluster_id IN(11) THEN tx_promedio_mensual
                END AS meta
        FROM UNIVERSO_COMPLETO

),
CLUSTER_GASTO_TC AS (

WITH TX_TC AS (
    SELECT 
        t.nro_comprobante,
        date(substring(t.fec_operacion, 1, 10)) AS FECHA,
        CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
        c.cod_persona
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
    LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
      AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    WHERE 1=1
      AND  t.nro_cuenta = t.cta_externa -- Para cambiar a tc o td
      AND t.fec_operacion <> '1'
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
      AND t.partition_date >= '2025-09-01' 
      AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'

),

METRICAS_USUARIO AS (
    SELECT 
        cod_persona,
        (CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS monto_promedio_mensual
    FROM TX_TC
    GROUP BY 1
),

ESTADISTICAS AS (
    SELECT 
        *,
        APPROX_PERCENTILE(monto_promedio_mensual, 0.15) OVER() AS Q1,
        APPROX_PERCENTILE(monto_promedio_mensual, 0.85) OVER() AS Q3
    FROM METRICAS_USUARIO
),

FILTRADO_OUTLIERS AS (
    SELECT 
        *,
        (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
    FROM ESTADISTICAS
),

RANKING_DINAMICO AS (
    SELECT 
        cod_persona,
        monto_promedio_mensual,
        NTILE(10) OVER (ORDER BY monto_promedio_mensual ASC) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
    FROM FILTRADO_OUTLIERS
    WHERE monto_promedio_mensual <= limite_superior_outlier
),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
OUTLIERS_DETECTADOS AS (
    SELECT 
        cod_persona,
        CAST(monto_promedio_mensual * 1.30 AS BIGINT) AS monto_promedio_mensual,
        11 AS cluster_id
    FROM FILTRADO_OUTLIERS
    WHERE monto_promedio_mensual > limite_superior_outlier
),
  -- 3. Unión de ambos universos
UNIVERSO_COMPLETO AS (
  SELECT * FROM RANKING_DINAMICO
  UNION ALL
  SELECT * FROM OUTLIERS_DETECTADOS
)
       --- RESULTADO FINAL ---
 SELECT 
    cod_persona,
    'GASTO_TC' AS RETO,
    CASE 
        WHEN cluster_id IN (1) THEN 1
        WHEN cluster_id IN (2) THEN 2
        WHEN cluster_id IN (3,4,5) THEN 3
        WHEN cluster_id IN (6,7,8) THEN 4
        WHEN cluster_id IN (9,10) THEN 5
        WHEN cluster_id IN (11) THEN 6
    END AS cluster_reto, 
    CASE 
        WHEN cluster_id IN (1) THEN 60000
        WHEN cluster_id IN (2) THEN 180000
        WHEN cluster_id IN (3,4,5) THEN 500000
        WHEN cluster_id IN (6,7,8) THEN 1000000
        WHEN cluster_id IN (9,10)  THEN 2500000
         WHEN cluster_id IN (11)  THEN monto_promedio_mensual
    END AS meta
FROM UNIVERSO_COMPLETO
),
CLUSTER_GASTO_TD AS (

WITH TX_TD AS (
    SELECT 
        t.nro_comprobante,
        date(substring(t.fec_operacion, 1, 10)) AS FECHA,
        CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
        c.cod_persona
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
    LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
      AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    WHERE 1=1
      AND  t.nro_cuenta <> t.cta_externa
      AND t.fec_operacion <> '1'
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
      AND t.partition_date >= '2025-09-01' 
      AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
  
),

METRICAS_USUARIO AS (
    SELECT 
        cod_persona,
        (CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS monto_promedio_mensual
    FROM TX_TD
    GROUP BY 1
),

ESTADISTICAS AS (
    SELECT 
        *,
        APPROX_PERCENTILE(monto_promedio_mensual, 0.15) OVER() AS Q1,
        APPROX_PERCENTILE(monto_promedio_mensual, 0.85) OVER() AS Q3
    FROM METRICAS_USUARIO
),

FILTRADO_OUTLIERS AS (
    SELECT 
        *,
        (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
    FROM ESTADISTICAS
),

RANKING_DINAMICO AS (
    SELECT 
        cod_persona,
        monto_promedio_mensual,
        NTILE(10) OVER (ORDER BY monto_promedio_mensual ASC) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
    FROM FILTRADO_OUTLIERS
    WHERE monto_promedio_mensual <= limite_superior_outlier
),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
OUTLIERS_DETECTADOS AS (
    SELECT 
        cod_persona,
         CAST(monto_promedio_mensual * 1.30 AS BIGINT) AS monto_promedio_mensual,
        11 AS cluster_id
    FROM FILTRADO_OUTLIERS
    WHERE monto_promedio_mensual > limite_superior_outlier
),
  -- 3. Unión de ambos universos
UNIVERSO_COMPLETO AS (
  SELECT * FROM RANKING_DINAMICO
  UNION ALL
  SELECT * FROM OUTLIERS_DETECTADOS
)
       --- RESULTADO FINAL ---
 SELECT 
    cod_persona,
    'GASTO_TD' AS RETO,
    CASE 
        WHEN cluster_id IN (1) THEN 1
        WHEN cluster_id IN (2) THEN 2
        WHEN cluster_id IN (3,4,5) THEN 3
        WHEN cluster_id IN (6,7,8) THEN 4
        WHEN cluster_id IN (9,10) THEN 5
        WHEN cluster_id IN(11) THEN 6
    END AS cluster_reto, 
    CASE 
        WHEN cluster_id IN (1) THEN 60000
        WHEN cluster_id IN (2) THEN 180000
        WHEN cluster_id IN (3,4,5) THEN 500000
        WHEN cluster_id IN (6,7,8) THEN 1000000
        WHEN cluster_id IN (9,10)  THEN 2500000
        WHEN cluster_id IN(11) THEN monto_promedio_mensual
    END AS meta
FROM UNIVERSO_COMPLETO
),
CLUSTER_TRX_DA AS (
    WITH TX_DA AS (
        SELECT 
            t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
        LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
          ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
          AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
        WHERE 1=1 
          AND t.fec_operacion <> '1'
          AND t.des_movimiento  IN ('DEBITO AUTOMATICO')
          AND t.partition_date >= '2025-09-01' 
          AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual
            FROM TX_DA
            GROUP BY 1
        ),
        
        ESTADISTICAS AS (
            SELECT 
                *,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.20) OVER() AS Q1,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.80) OVER() AS Q3
            FROM METRICAS_USUARIO
        ),
        
        FILTRADO_BASES AS (
            SELECT 
                *,
                (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
            FROM ESTADISTICAS
        ),
        
        -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
        NORMALES_RANKING AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                10 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        )
        
        --- RESULTADO FINAL ---
        SELECT 
            cod_persona,
            'TRX_DEB_AUT' AS RETO,
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 1
                WHEN cluster_id IN (6,7) THEN 2
                WHEN cluster_id IN (8) THEN 3
                WHEN cluster_id IN (9) THEN 4
                WHEN cluster_id IN (10) THEN 5
            END AS cluster_reto, 
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 3
                WHEN cluster_id IN (6,7) THEN 5
                WHEN cluster_id IN (8) THEN 6
                WHEN cluster_id IN (9) THEN 7
                WHEN cluster_id IN (10) THEN 8
            END AS meta
        FROM UNIVERSO_COMPLETO

),
CLUSTER_TRX_NFC AS (
    WITH TX_NFC AS (
          
    SELECT 
        t.nro_comprobante,
       date(substring(t.fec_operacion, 1, 10)) AS FECHA,
        CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) AS MONTO_COMPRA,
        c.cod_persona
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
    LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
      AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    WHERE 1=1 
      AND t.fec_operacion <> '1'
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO')
      AND t.partition_date >= '2025-09-01' 
      AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
      AND  billetera IN ('103','216','337','897')       
      AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS INT) >=50000
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual
            FROM TX_NFC
            GROUP BY 1
        ),
        
        ESTADISTICAS AS (
            SELECT 
                *,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
                APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
            FROM METRICAS_USUARIO
        ),
        
        FILTRADO_BASES AS (
            SELECT 
                *,
                (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
            FROM ESTADISTICAS
        ),
        
        -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
        NORMALES_RANKING AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                tx_promedio_mensual,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        )
        
        --- RESULTADO FINAL ---
        SELECT 
            cod_persona,
            'TRX_NFC' AS RETO,
            CASE 
                WHEN cluster_id IN (1,2,3,4,5) THEN 1
                WHEN cluster_id IN (6,7) THEN 2
                WHEN cluster_id IN (8) THEN 3
                WHEN cluster_id IN (9) THEN 4
                WHEN cluster_id IN (10) THEN 5
                WHEN cluster_id IN (11) THEN 6
            END AS cluster_reto, 
            CASE 
                WHEN cluster_id IN (1,2,3) THEN 3
                WHEN cluster_id IN (4,5,6) THEN 8
                WHEN cluster_id IN (7,8) THEN 10
                WHEN cluster_id IN (9) THEN 18
                WHEN cluster_id IN (10) THEN 25
                WHEN cluster_id IN (11) THEN tx_promedio_mensual
            END AS meta
        FROM UNIVERSO_COMPLETO
)
SELECT 
COD_PERSONA,
SUM(case when RETO='TRX_TC'      THEN META ELSE NULL END) AS trx_con_tc,
SUM(case when RETO='TRX_TD_QR'   THEN META ELSE NULL END) AS trx_con_td,
SUM(case when RETO='TRX_PS'      THEN META ELSE NULL END) AS trx_PS,
SUM(case when RETO='GASTO_TC'    THEN META ELSE NULL END) AS gasto_tc,
SUM(case when RETO='GASTO_TD'    THEN META ELSE NULL END) AS gasto_td,
SUM(case when RETO='TRX_DEB_AUT' THEN META ELSE NULL END) AS trx_DA,
SUM(case when RETO='TRX_NFC'     THEN META ELSE NULL END) AS trx_NFC,
SUM(case when RETO='TRX_TC'      THEN cluster_reto ELSE NULL END) AS cl_trx_con_tc,
SUM(case when RETO='TRX_TD_QR'   THEN cluster_reto ELSE NULL END) AS cl_trx_con_td,
SUM(case when RETO='TRX_PS'      THEN cluster_reto ELSE NULL END) AS cl_trx_PS,
SUM(case when RETO='GASTO_TC'    THEN cluster_reto ELSE NULL END) AS cl_gasto_tc,
SUM(case when RETO='GASTO_TD'    THEN cluster_reto ELSE NULL END) AS cl_gasto_td,
SUM(case when RETO='TRX_DEB_AUT' THEN cluster_reto ELSE NULL END) AS cl_trx_DA,
SUM(case when RETO='TRX_NFC'     THEN cluster_reto ELSE NULL END) AS cl_trx_NFC
FROM (
    SELECT *  FROM CLUSTER_TRX_TC
    UNION ALL
    SELECT *  FROM CLUSTER_TRX_TD
    UNION ALL
    SELECT *  FROM CLUSTER_TRX_PS
    UNION ALL
    SELECT * FROM CLUSTER_GASTO_TC
    UNION ALL
    SELECT * FROM CLUSTER_GASTO_TD
    UNION ALL
    SELECT * FROM CLUSTER_TRX_DA
    UNION ALL
    SELECT * FROM CLUSTER_TRX_NFC
  )
 WHERE COD_PERSONA IN('690695','563979','779972','1076665','1606525') 
GROUP BY 1  




