WITH
ASIGNACION_METAS_TC AS (
    WITH TX_TC AS (
            SELECT 
                t.nro_comprobante,
                date(substring(fec_operacion,1,10)) AS FECHA,
                CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS MONTO_COMPRA,
                c.cod_persona
            FROM AwsDataCatalog.ueno_staging.ueno_tarjetas_ah_con_dia_det t
            LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
              ON CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END = c.nro_cuenta 
              AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
            WHERE 1=1
              AND  t.nro_cuenta = t.cta_externa 
              AND t.fec_operacion <> '1'
              AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')--- NO DEBE SER A CUOTAS
              AND t.partition_date >= '2025-09-01' 
              AND date(substring(fec_operacion,1,10)) BETWEEN date'2025-09-01' AND date'2025-12-30'
              AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) >=100000 
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual,
                count(distinct nro_comprobante) as cant_total_trx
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
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS BIGINT) as tx_promedio_mensual,
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        ),
         RESULTADO_FINAL AS ( ---
            SELECT 
                cod_persona,
                tx_promedio_mensual_v2,
                cant_total_trx,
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
            UNION ALL
              SELECT 
                cod_persona,
                tx_promedio_mensual_v2,
                cant_total_trx,
                'TRX_TC_3C' AS RETO,
                CASE 
                    WHEN cluster_id IN (1,2,3,4,5) THEN 1
                    WHEN cluster_id IN (6,7) THEN 2
                    WHEN cluster_id IN (8) THEN 3
                    WHEN cluster_id IN (9) THEN 4
                    WHEN cluster_id IN (10) THEN 5
                    WHEN cluster_id IN(11)THEN 6
                END AS cluster_reto, 
                CASE 
                    WHEN cluster_id IN (1,2,3,4,5) THEN 1
                    WHEN cluster_id IN (6,7) THEN 3
                    WHEN cluster_id IN (8) THEN 3
                    WHEN cluster_id IN (9) THEN 3
                    WHEN cluster_id IN (10) THEN 3
                    WHEN cluster_id IN (11) THEN 5
                END AS meta
            FROM UNIVERSO_COMPLETO
        ),

        CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((tx_promedio_mensual_v2 *3)+meta) AS total_tx_proyectadas_usuario,
                round((tx_promedio_mensual_v2 *4)) AS tx_reales_4_meses_base,
                GREATEST(meta - tx_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
         ROUND(SUM(cant_total_trx), 0) AS tx_reales_4_meses_base,
        ROUND(SUM(total_tx_proyectadas_usuario), 0) AS tx_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        ROUND(SUM(total_tx_proyectadas_usuario) - SUM(cant_total_trx), 0) AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(total_tx_proyectadas_usuario) / SUM(cant_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS proyeccion_20_pct,
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1
),
ASIGNACION_METAS_TD AS (
        WITH TX_TC AS (
            SELECT 
                t.nro_comprobante,
                date(substring(fec_operacion,1,10)) AS FECHA,
                CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS MONTO_COMPRA,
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
              AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) >= 50000 
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual,
                count(distinct nro_comprobante) as cant_total_trx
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
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS BIGINT) as tx_promedio_mensual,
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        ),
         RESULTADO_FINAL AS (
        SELECT 
            cod_persona,
            'TRX_TD' AS RETO,
            tx_promedio_mensual_v2,
            cant_total_trx,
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
                WHEN cluster_id IN (9) THEN 12
                WHEN cluster_id IN (10) THEN 20
                WHEN cluster_id IN (11) THEN tx_promedio_mensual
            END AS meta
        FROM UNIVERSO_COMPLETO
        ),
        CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((tx_promedio_mensual_v2 *3)+meta) AS total_tx_proyectadas_usuario,
                round((tx_promedio_mensual_v2 *4)) AS tx_reales_4_meses_base,
                GREATEST(meta - tx_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
        ROUND(SUM(cant_total_trx), 0) AS tx_reales_4_meses_base,
        ROUND(SUM(total_tx_proyectadas_usuario), 0) AS tx_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        ROUND(SUM(total_tx_proyectadas_usuario) - SUM(cant_total_trx), 0) AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(total_tx_proyectadas_usuario) / SUM(cant_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS proyeccion_20_pct,
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1
 ),
ASIGNACION_METAS_MONTO_GASTADO_TC as (
 WITH TX_TC AS (
        SELECT 
            t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS MONTO_COMPRA,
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
            (CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS monto_promedio_mensual,
            CAST(SUM(MONTO_COMPRA) AS DOUBLE) as monto_total_trx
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
            monto_promedio_mensual as  monto_promedio_mensual_v2,
            monto_total_trx,
            NTILE(10) OVER (ORDER BY monto_promedio_mensual ASC) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual <= limite_superior_outlier
    ),
        -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT 
            cod_persona,
           ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000  AS monto_promedio_mensual,
           monto_promedio_mensual as  monto_promedio_mensual_v2,
           monto_total_trx,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual > limite_superior_outlier
    ),
      -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
      SELECT * FROM RANKING_DINAMICO
      UNION ALL
      SELECT * FROM OUTLIERS_DETECTADOS
    ),
    RESULTADO_FINAL as (
        SELECT 
        cod_persona,
        'GASTO_TC' AS RETO,
        monto_promedio_mensual_v2,
        monto_total_trx,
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
            WHEN cluster_id IN (9,10)  THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
             WHEN cluster_id IN (11)  THEN monto_promedio_mensual
        END AS meta
    FROM UNIVERSO_COMPLETO
    ),
    CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((monto_promedio_mensual_v2 *3)+meta) AS monto_total_proyectadas_usuario,
                round((monto_promedio_mensual_v2 *4)) AS monto_reales_4_meses_base,
                GREATEST(meta - monto_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
        CAST(ROUND(SUM(monto_total_trx), 0) AS BIGINT) AS monto_reales_4_meses_base,
        CAST(ROUND(SUM(monto_total_proyectadas_usuario), 0) as bigint ) AS monto_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        CAST(ROUND(SUM(monto_total_proyectadas_usuario) - SUM(monto_total_trx), 0) AS bigint )  AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(monto_total_proyectadas_usuario) / SUM(monto_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS bigint ) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS bigint ) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS bigint ) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS bigint ) AS proyeccion_20_pct,
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS bigint ) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1
),  
ASIGNACION_METAS_MONTO_GASTADO_TD as (
     WITH TX_TD AS (
        SELECT 
            t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS MONTO_COMPRA,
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
            (CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS monto_promedio_mensual,
            CAST(SUM(MONTO_COMPRA) AS DOUBLE) as monto_total_trx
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
            monto_promedio_mensual as  monto_promedio_mensual_v2,
            monto_total_trx,
            NTILE(10) OVER (ORDER BY monto_promedio_mensual ASC) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual <= limite_superior_outlier
    ),
        -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT 
            cod_persona,
           ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000  AS monto_promedio_mensual,
           monto_promedio_mensual as  monto_promedio_mensual_v2,
           monto_total_trx,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual > limite_superior_outlier
    ),
      -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
      SELECT * FROM RANKING_DINAMICO
      UNION ALL
      SELECT * FROM OUTLIERS_DETECTADOS
    ),
    RESULTADO_FINAL as (
        SELECT 
        cod_persona,
        'GASTO_TD' AS RETO,
        monto_promedio_mensual_v2,
        monto_total_trx,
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
        WHEN cluster_id IN (9,10)  THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
        WHEN cluster_id IN(11) THEN monto_promedio_mensual
    END AS meta
    FROM UNIVERSO_COMPLETO
    ),
    CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((monto_promedio_mensual_v2 *3)+meta) AS monto_total_proyectadas_usuario,
                round((monto_promedio_mensual_v2 *4)) AS monto_reales_4_meses_base,
                GREATEST(meta - monto_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
        CAST(ROUND(SUM(monto_total_trx), 0) AS BIGINT) AS monto_reales_4_meses_base,
        CAST(ROUND(SUM(monto_total_proyectadas_usuario), 0) as bigint ) AS monto_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        CAST(ROUND(SUM(monto_total_proyectadas_usuario) - SUM(monto_total_trx), 0) AS bigint )  AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(monto_total_proyectadas_usuario) / SUM(monto_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS bigint ) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS bigint ) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS bigint ) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS bigint ) AS proyeccion_20_pct,
        CAST(ROUND(SUM(monto_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS bigint ) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1
),
ASIGNACION_METAS_PAGOS_SERV AS (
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
      AND CAST(fc_monto_transaccion AS BIGINT)>=70000
      AND date(dt_fecha_pago) BETWEEN date'2025-09-01' AND date'2025-12-30'
     ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual,
                 count(distinct cod_nro_transaccion) as cant_total_trx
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
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS BIGINT) as tx_promedio_mensual,
                tx_promedio_mensual as  tx_promedio_mensual_v2,
                cant_total_trx,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        ),
        
         RESULTADO_FINAL AS ( ---
            SELECT 
                CAST(cod_persona AS VARCHAR) AS cod_persona ,
                'TRX_PS' AS RETO,
                tx_promedio_mensual_v2,
                cant_total_trx,
                CASE 
                    WHEN cluster_id IN (1,2,3,4) THEN 1
                    WHEN cluster_id IN (5,6) THEN 2
                    WHEN cluster_id IN (7,8) THEN 3
                    WHEN cluster_id IN (9) THEN 4
                    WHEN cluster_id IN (10) THEN 5
                    WHEN cluster_id IN(11) THEN 6
                END AS cluster_reto, 
                CASE 
                    WHEN cluster_id IN (1,2,3,4) THEN 3
                    WHEN cluster_id IN (5,6) THEN 4
                    WHEN cluster_id IN (7,8) THEN 6
                    WHEN cluster_id IN (9) THEN 8
                    WHEN cluster_id IN (10) THEN 8
                    WHEN cluster_id IN(11) THEN tx_promedio_mensual
                    END AS meta
            FROM UNIVERSO_COMPLETO
        ),
         CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((tx_promedio_mensual_v2 *3)+meta) AS total_tx_proyectadas_usuario,
                round((tx_promedio_mensual_v2 *4)) AS tx_reales_4_meses_base,
                GREATEST(meta - tx_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
         ROUND(SUM(cant_total_trx), 0) AS tx_reales_4_meses_base,
        ROUND(SUM(total_tx_proyectadas_usuario), 0) AS tx_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        ROUND(SUM(total_tx_proyectadas_usuario) - SUM(cant_total_trx), 0) AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(total_tx_proyectadas_usuario) / SUM(cant_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS proyeccion_20_pct,
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1

),
ASIGNACION_CLUSTER_TRX_NFC AS (
    WITH TX_NFC AS (
          
        SELECT 
            t.nro_comprobante,
           date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS MONTO_COMPRA,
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
          AND CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) >=50000
        ),
        
        METRICAS_USUARIO AS (
            SELECT 
                cod_persona,
                (CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))) AS tx_promedio_mensual,
                count(distinct nro_comprobante) as cant_total_trx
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
                tx_promedio_mensual as tx_promedio_mensual_v2,
                cant_total_trx,
                NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual <= limite_superior_outlier
        ),
        
        -- 2. Usuarios Outliers (Forzamos cluster 10)
        OUTLIERS_DETECTADOS AS (
            SELECT 
                cod_persona,
                --tx_promedio_mensual,
				CAST(ROUND(tx_promedio_mensual+(tx_promedio_mensual*0.30)) AS BIGINT) as tx_promedio_mensual,
				 tx_promedio_mensual as tx_promedio_mensual_v2 ,
				 cant_total_trx,
                11 AS cluster_id
            FROM FILTRADO_BASES
            WHERE tx_promedio_mensual > limite_superior_outlier
        ),
        
        -- 3. Unión de ambos universos
        UNIVERSO_COMPLETO AS (
            SELECT * FROM NORMALES_RANKING
            UNION ALL
            SELECT * FROM OUTLIERS_DETECTADOS
        ),
        
        RESULTADO_FINAL as (---
        SELECT 
            cod_persona,
            'TRX_NFC' AS RETO,
            tx_promedio_mensual_v2,
            cant_total_trx,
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
        ),
        CALCULO_INCREMENTAL_POR_USUARIO AS (
            SELECT 
                 *,
                round((tx_promedio_mensual_v2 *3)+meta) AS total_tx_proyectadas_usuario,
                round((tx_promedio_mensual_v2 *4)) AS tx_reales_4_meses_base,
                GREATEST(meta - tx_promedio_mensual_v2, 0) AS incremental_positivo_usuario
            FROM RESULTADO_FINAL
        )

    --- PROYECCIÓN DE ESCENARIOS REALISTAS ---
    SELECT 
        --ROUND(SUM(cant_total_trx)) as totales_mes,
        --ROUND(SUM(tx_reales_4_meses_base), 0) AS tx_reales_4_meses_base,
        RETO,
         ROUND(SUM(cant_total_trx), 0) AS tx_reales_4_meses_base,
        ROUND(SUM(total_tx_proyectadas_usuario), 0) AS tx_proyectadas_4_meses_reto,
        -- El crecimiento real que aporta la campaña
        ROUND(SUM(total_tx_proyectadas_usuario) - SUM(cant_total_trx), 0) AS incremento_neto_tx,
        -- Porcentaje de crecimiento sobre el total
        ROUND(((SUM(total_tx_proyectadas_usuario) / SUM(cant_total_trx)) - 1) * 100, 2) AS pct_crecimiento_campana,
        -- ESCENARIO 5% CONSERVADOR
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.05), 0) AS proyeccion_5_pct,
        
        -- ESCENARIO 10% BASE
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.10), 0) AS proyeccion_10_pct,
        
        -- ESCENARIO 15% OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.15), 0) AS proyeccion_15_pct,
        
        -- ESCENARIO 20% MUY OPTIMISTA
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.20), 0) AS proyeccion_20_pct,
        ROUND(SUM(cant_total_trx) + (SUM(incremental_positivo_usuario) * 0.30), 0) AS proyeccion_30_pct
    FROM CALCULO_INCREMENTAL_POR_USUARIO
    GROUP BY 1
)--,
SELECT 
    RETO,
    CAST(tx_reales_4_meses_base as bigint) AS tx_reales_4_meses_base,
    CAST(tx_proyectadas_4_meses_reto as bigint) AS tx_proyectadas_4_meses_reto,
    CAST(incremento_neto_tx as bigint) AS incremento_neto_tx,
    pct_crecimiento_campana  AS pct_crecimiento_campana,
    CAST(proyeccion_5_pct  as bigint)AS proyeccion_5_pct,
    CAST(proyeccion_10_pct as bigint)AS proyeccion_10_pct,
    CAST(proyeccion_15_pct as bigint)AS proyeccion_15_pct,
    CAST(proyeccion_20_pct as bigint)AS proyeccion_20_pct,
    CAST(proyeccion_30_pct as bigint)AS proyeccion_30_pct
FROM 
    (
    SELECT * FROM ASIGNACION_METAS_TC
    UNION ALL
    SELECT * FROM ASIGNACION_METAS_TD
    UNION ALL
    SELECT * FROM ASIGNACION_METAS_MONTO_GASTADO_TC
    UNION ALL
    SELECT * FROM ASIGNACION_METAS_MONTO_GASTADO_TD
    UNION ALL
    SELECT * FROM ASIGNACION_METAS_PAGOS_SERV
    UNION ALL
    SELECT * FROM ASIGNACION_CLUSTER_TRX_NFC
    )   
