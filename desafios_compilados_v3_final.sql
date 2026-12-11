---falta agregar los ultimos dos OUTLIERS_DETECTADOS
WITH 
CLUSTER_TRX_TC AS (
 WITH TX_TC AS (
        SELECT t.nro_comprobante,
            date(substring(fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
            LEFT JOIN "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" c ON CASE
                WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa
                ELSE t.nro_cuenta
            END = c.nro_cuenta
            AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY)
            AND c.relacion = 'P'
        WHERE 1 = 1
            AND t.nro_cuenta = t.cta_externa
            AND t.fec_operacion <> '1'
            AND t.des_movimiento NOT IN (
                'ADELANTO DE EFECTIVO',
                'RETIRO EN EFECTIVO',
                'DEV. CONSUMO CONTADO',
                'DEBITO AUTOMATICO'
            ) --- NO DEBE SER A CUOTAS
            AND t.partition_date >= '2025-09-01'
            AND date(substring(fec_operacion, 1, 10)) BETWEEN date '2025-10-01' AND date '2026-01-31'
            AND CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) >= 100000
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS tx_promedio_mensual
        FROM TX_TC
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_BASES AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
        FROM ESTADISTICAS
    ),
    -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
    NORMALES_RANKING AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY tx_promedio_mensual ASC
            ) AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM NORMALES_RANKING
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
	),

	tc_black_seg AS (
		SELECT 
			ge.cod_persona,ta.cod_modalidad,
			ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
		FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
		INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
		WHERE ta.cod_modalidad IN (54, 55) 
		  AND ta.estado = 'N'
	)
    --- RESULTADO FINAL ---
    SELECT u.cod_persona,
        'TRX_TC' AS RETO,
        tx_promedio_mensual AS base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 1
            WHEN cluster_id IN (6, 7) THEN 2
            WHEN cluster_id IN (8) THEN 3
            WHEN cluster_id IN (9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN(11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 25
            WHEN B.cod_persona is not null and cluster_id IN (11) then CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.50)) AS BIGINT )
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 3
            WHEN cluster_id IN (6, 7) THEN 6
            WHEN cluster_id IN (8) THEN 8
            WHEN cluster_id IN (9) THEN 12
            WHEN cluster_id IN (10) THEN 20
            WHEN cluster_id IN (11) THEN CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.30)) AS BIGINT )
        END AS meta
    FROM UNIVERSO_COMPLETO U
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona and ranking_persona = 1

    UNION ALL
    SELECT u.cod_persona,
        'TRX_TC_3C' AS RETO,
        tx_promedio_mensual AS base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 1
            WHEN cluster_id IN (6, 7) THEN 2
            WHEN cluster_id IN (8) THEN 3
            WHEN cluster_id IN (9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN(11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10,11) then 10
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 1
            WHEN cluster_id IN (6, 7) THEN 3
            WHEN cluster_id IN (8) THEN 3
            WHEN cluster_id IN (9) THEN 3
            WHEN cluster_id IN (10) THEN 3
            WHEN cluster_id IN (11) THEN 5
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona and ranking_persona = 1
),
--- AQUI ESTAN TC Y TC3C
CLUSTER_TRX_TD AS (
    WITH TX_TD AS (
        SELECT t.nro_comprobante,
            date(substring(fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
            LEFT JOIN "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" c ON CASE
                WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa
                ELSE t.nro_cuenta
            END = c.nro_cuenta
            AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY)
            AND c.relacion = 'P'
        WHERE 1 = 1
            AND t.nro_cuenta <> t.cta_externa
            AND t.fec_operacion <> '1'
            AND t.des_movimiento NOT IN (
                'ADELANTO DE EFECTIVO',
                'RETIRO EN EFECTIVO',
                'DEV. CONSUMO CONTADO',
                'DEBITO AUTOMATICO'
            )
            AND t.partition_date >= '2025-09-01'
            AND date(substring(fec_operacion, 1, 10)) BETWEEN date '2025-10-01' AND date '2026-01-31'
            AND CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) >= 50000
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS tx_promedio_mensual
        FROM TX_TD
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_BASES AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
        FROM ESTADISTICAS
    ),
    -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
    NORMALES_RANKING AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY tx_promedio_mensual ASC
            ) AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual > limite_superior_outlier
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
    ),

    tc_black_seg AS (
    SELECT 
        ge.cod_persona,ta.cod_modalidad,
        ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
    FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
    INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
    WHERE ta.cod_modalidad IN (54, 55) 
      AND ta.estado = 'N'
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM NORMALES_RANKING
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ) --- RESULTADO FINAL ---
    SELECT U.cod_persona,
        'TRX_TD' AS RETO,
        tx_promedio_mensual AS base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4) THEN 1
            WHEN cluster_id IN (5, 6, 7) THEN 2
            WHEN cluster_id IN (8) THEN 3
            WHEN cluster_id IN (9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN(11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 22
            WHEN B.cod_persona is not null and cluster_id IN (11) then CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.50)) AS BIGINT )
            WHEN cluster_id IN (1, 2, 3, 4) THEN 3
            WHEN cluster_id IN (5, 6, 7) THEN 6
            WHEN cluster_id IN (8) THEN 8
            WHEN cluster_id IN (9) THEN 12
            WHEN cluster_id IN (10) THEN 20
            WHEN cluster_id IN (11) THEN CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.30)) AS BIGINT)
        END AS meta
    FROM UNIVERSO_COMPLETO U
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona and ranking_persona = 1

),
CLUSTER_TRX_PS AS (
	WITH TX_PS AS (
        select cod_nro_transaccion,
            date(dt_fecha_pago) as FECHA,
            CAST(fc_monto_transaccion AS BIGINT) AS MONTO_PAGO,
            d.cod_persona
        from "awsdatacatalog"."ueno_common"."fact_ps_pago" f
            join "awsdatacatalog"."ueno_common"."dim_persona" d on d.cod_persona = f.cod_persona
            and d.cod_tipo_persona = 'F'
        WHERE 1 = 1
            and flag_reversado = false
            and desc_movimiento <> 'SUSCRIP SONY ONE'
            AND CAST(fc_monto_transaccion AS BIGINT) >= 70000
            AND date(dt_fecha_pago) BETWEEN date '2025-10-01' AND date '2026-01-31'
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS tx_promedio_mensual
        FROM TX_PS
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_BASES AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
        FROM ESTADISTICAS
    ),
    -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
    NORMALES_RANKING AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY tx_promedio_mensual ASC
            ) AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM NORMALES_RANKING
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
    ),

    tc_black_seg AS (
        SELECT 
            ge.cod_persona,ta.cod_modalidad,
            ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
        INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
        WHERE ta.cod_modalidad IN (54, 55) 
          AND ta.estado = 'N'
    )
       --- RESULTADO FINAL ---
    SELECT CAST(u.cod_persona AS VARCHAR) AS cod_persona,
        'TRX_PS' AS RETO,
        tx_promedio_mensual AS base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4) THEN 1
            WHEN cluster_id IN (5, 6) THEN 2
            WHEN cluster_id IN (7, 8) THEN 3
            WHEN cluster_id IN (9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN(11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 10
            WHEN B.cod_persona is not null and cluster_id IN (11) then CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.50)) AS BIGINT )
            WHEN cluster_id IN (1, 2, 3, 4) THEN 3
            WHEN cluster_id IN (5, 6) THEN 4
            WHEN cluster_id IN (7, 8) THEN 6
            WHEN cluster_id IN (9) THEN 8
            WHEN cluster_id IN (10) THEN 8
            WHEN cluster_id IN(11) THEN CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.30)) AS BIGINT)
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  CAST(u.cod_persona AS VARCHAR) = B.cod_persona
    and ranking_persona = 1
),
CLUSTER_GASTO_TC AS (
    WITH TX_TC AS (
        SELECT t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
            LEFT JOIN "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" c ON CASE
                WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa
                ELSE t.nro_cuenta
            END = c.nro_cuenta
            AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY)
            AND c.relacion = 'P'
        WHERE 1 = 1
            AND t.nro_cuenta = t.cta_externa -- Para cambiar a tc o td
            AND t.fec_operacion <> '1'
            AND t.des_movimiento NOT IN (
                'ADELANTO DE EFECTIVO',
                'RETIRO EN EFECTIVO',
                'DEV. CONSUMO CONTADO',
                'DEBITO AUTOMATICO'
            )
            AND t.partition_date >= '2025-09-01'
            AND date(substring(fec_operacion, 1, 10)) BETWEEN date '2025-10-01' AND date '2026-01-31'
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS monto_promedio_mensual
        FROM TX_TC
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_OUTLIERS AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
        FROM ESTADISTICAS
    ),
    RANKING_DINAMICO AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY monto_promedio_mensual ASC
            ) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM RANKING_DINAMICO
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
    ),

    tc_black_seg AS (
        SELECT 
            ge.cod_persona,ta.cod_modalidad,
            ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
        INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
        WHERE ta.cod_modalidad IN (54, 55) 
          AND ta.estado = 'N'
    ) --- RESULTADO FINAL ---
    SELECT u.cod_persona,
        'GASTO_TC' AS RETO,
        monto_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1) THEN 1
            WHEN cluster_id IN (2) THEN 2
            WHEN cluster_id IN (3, 4, 5) THEN 3
            WHEN cluster_id IN (6, 7, 8) THEN 4
            WHEN cluster_id IN (9, 10) THEN 5
            WHEN cluster_id IN (11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8,9,10) then 7500000---o usamos el minimo del cluster 6 
            WHEN B.cod_persona is not null and cluster_id IN (11) then ROUND((monto_promedio_mensual * 1.50) / 100000.0) * 100000
            WHEN cluster_id IN (1) THEN 60000
            WHEN cluster_id IN (2) THEN 180000
            WHEN cluster_id IN (3, 4, 5) THEN 500000
            WHEN cluster_id IN (6, 7, 8) THEN 1000000
            WHEN cluster_id IN (9, 10) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
            WHEN cluster_id IN (11) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona
    and ranking_persona = 1
),
CLUSTER_GASTO_TD AS (
 WITH TX_TD AS (
        SELECT t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
            LEFT JOIN "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" c ON CASE
                WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa
                ELSE t.nro_cuenta
            END = c.nro_cuenta
            AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY)
            AND c.relacion = 'P'
        WHERE 1 = 1
            AND t.nro_cuenta <> t.cta_externa
            AND t.fec_operacion <> '1'
            AND t.des_movimiento NOT IN (
                'ADELANTO DE EFECTIVO',
                'RETIRO EN EFECTIVO',
                'DEV. CONSUMO CONTADO',
                'DEBITO AUTOMATICO'
            )
            AND t.partition_date >= '2025-09-01'
            AND date(substring(fec_operacion, 1, 10)) BETWEEN date '2025-10-01' AND date '2026-01-31'
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(SUM(MONTO_COMPRA) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS monto_promedio_mensual
        FROM TX_TD
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_OUTLIERS AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
        FROM ESTADISTICAS
    ),
    RANKING_DINAMICO AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY monto_promedio_mensual ASC
            ) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM RANKING_DINAMICO
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
    ),

    tc_black_seg AS (
        SELECT 
            ge.cod_persona,ta.cod_modalidad,
            ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
        INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
        WHERE ta.cod_modalidad IN (54, 55) 
          AND ta.estado = 'N'
    ) --- RESULTADO FINAL ---
    SELECT u.cod_persona,
        'GASTO_TD' AS RETO,
        monto_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1) THEN 1
            WHEN cluster_id IN (2) THEN 2
            WHEN cluster_id IN (3, 4, 5) THEN 3
            WHEN cluster_id IN (6, 7, 8) THEN 4
            WHEN cluster_id IN (9, 10) THEN 5
            WHEN cluster_id IN(11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8,9,10) then 7500000---
            WHEN B.cod_persona is not null and cluster_id IN (11) then ROUND((monto_promedio_mensual * 1.50) / 100000.0) * 100000
            WHEN cluster_id IN (1) THEN 60000
            WHEN cluster_id IN (2) THEN 180000
            WHEN cluster_id IN (3, 4, 5) THEN 500000
            WHEN cluster_id IN (6, 7, 8) THEN 1000000
            WHEN cluster_id IN (9, 10) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
            WHEN cluster_id IN(11) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona
    and ranking_persona = 1
),
CLUSTER_TRX_NFC AS (
    WITH TX_NFC AS (
        SELECT t.nro_comprobante,
            date(substring(t.fec_operacion, 1, 10)) AS FECHA,
            CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) AS MONTO_COMPRA,
            c.cod_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
            LEFT JOIN "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" c ON CASE
                WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa
                ELSE t.nro_cuenta
            END = c.nro_cuenta
            AND DATE(c.partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY)
            AND c.relacion = 'P'
        WHERE 1 = 1
            AND t.fec_operacion <> '1'
            AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO')
            AND t.partition_date >= '2025-09-01'
            AND date(substring(fec_operacion, 1, 10)) BETWEEN date '2025-10-01' AND date '2026-01-31'
            AND billetera IN ('103', '216', '337', '897')
            AND CAST(SPLIT(t.imp_mon_movimiento, ',') [1] AS BIGINT) >= 50000
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(COUNT(*) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS tx_promedio_mensual
        FROM TX_NFC
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(tx_promedio_mensual, 0.85) OVER() AS Q3
        FROM METRICAS_USUARIO
    ),
    FILTRADO_BASES AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
        FROM ESTADISTICAS
    ),
    -- 1. Usuarios normales (Calculamos clusters solo sobre estos)
    NORMALES_RANKING AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY tx_promedio_mensual ASC
            ) AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            tx_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_BASES
        WHERE tx_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM NORMALES_RANKING
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
    ),

    tc_black_seg AS (
        SELECT 
            ge.cod_persona,ta.cod_modalidad,
            ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
        INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
        WHERE ta.cod_modalidad IN (54, 55) 
          AND ta.estado = 'N'
    ) --- RESULTADO FINAL --- --- RESULTADO FINAL ---
    SELECT u.cod_persona,
        'TRX_NFC' AS RETO,
        tx_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 1
            WHEN cluster_id IN (6, 7) THEN 2
            WHEN cluster_id IN (8) THEN 3
            WHEN cluster_id IN (9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN (11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 25
            WHEN B.cod_persona is not null and cluster_id IN (11) then CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.50)) AS BIGINT )
            WHEN cluster_id IN (1, 2, 3, 4, 5) THEN 3
            WHEN cluster_id IN (1, 2, 3) THEN 3
            WHEN cluster_id IN (4, 5, 6) THEN 8
            WHEN cluster_id IN (7, 8) THEN 10
            WHEN cluster_id IN (9) THEN 18
            WHEN cluster_id IN (10) THEN 25
            WHEN cluster_id IN (11) THEN CAST(ROUND(tx_promedio_mensual +(tx_promedio_mensual * 0.30)) AS BIGINT)
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  U.cod_persona = B.cod_persona
    and ranking_persona = 1
),
CLUSTER_AHP_CDA AS (
 with __dbt__cte__ep_hup_api_customers_batch as (
        with ueno_hup_api_customers_pre as (
            select person_code as cod_persona,
                trim(gv_id) as gv_id,
                createdat
            from "awsdatacatalog"."ueno_staging"."ueno_hup_api_customers"
        ),
        ueno_hup_api_customers_rank2 as (
            select gv_id,
                max_by(trim(cod_persona), createdat) as cod_persona,
                max_by((createdat), createdat) as createdat
            from ueno_hup_api_customers_pre
            group by gv_id
        )
        select distinct cod_persona,
            gv_id,
            createdat
        from ueno_hup_api_customers_rank2
    ),
    __dbt__cte__ep_saldo_promedio_cah as (
        with ueno_hup_api_customers as (
            SELECT *
            FROM __dbt__cte__ep_hup_api_customers_batch
        ),
        dim_cotizaciones_usd as (
            SELECT dt_fecha,
                val_cotizacion
            FROM "awsdatacatalog"."ueno_common"."dim_cotizaciones_usd"
            WHERE -- dt_fecha = date('2025-10-09')
                cod_moneda = 'USD'
        )
        /*CUENTAS ESTADO S - BLOQUEO SALDO - CON UNICA CAUSA EN GE_BLOQUEOS Y CAUSA 503 */
        -- caso 3 (hipotetico): bloque saldo con 1 causa -> (segundas oportunidades) y no tiene otra causa ni otro bloqueo en stk ca saldo -> suma
,
        ge_bloqueos_unicos_503 as (
            select nro_cuenta,
                fec_inicio,
                cod_causa,
                monto,
                tipo,
                observacion
            from "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_bloqueos" --tenemos el campo cod_causa = 503, y
            where partition_date = '2025-10-09'
                and nro_cuenta not like '%/%'
                and tipo = 'S' --bloqueo saldo
                and cod_causa = '503' --segunda oportunidad
                and nro_cuenta not in (
                    select nro_cuenta
                    from "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_bloqueos"
                    where partition_date = '2025-10-09'
                    group by 1
                    having count(*) > 1
                ) --cuentas con + de una causa de bloqueo
        )
        /*CAH*/
,
        cuentas_cah_bloqueo_saldo as (
            select s.cod_nro_cuenta,
                s.cod_modulo,
                s.cod_persona,
                s.cod_estado,
                s.desc_estado,
                s.cod_moneda,
                s.fc_saldo_neto,
                s.partition_date,
                b.*
            FROM "awsdatacatalog"."ueno_common"."stk_ca_saldo" s
                inner join ge_bloqueos_unicos_503 b on s.cod_nro_cuenta = cast(b.nro_cuenta as bigint) -- CAUSA UNICA Y CAUSA 503
            where s.partition_date between cast(
                    date_add('day', -30, date('2025-09-30')) as varchar
                )
                and '2026-01-31'
                and s.cod_estado = 'S' -- BLOQUEO SALDO
                and desc_tipo_cliente = 'FISICA' --and s.cod_persona = 690695
        ),
        cuentas_cah_normal_abierta as (
            select s.cod_nro_cuenta,
                s.cod_modulo,
                s.cod_persona,
                s.cod_estado,
                s.desc_estado,
                s.cod_moneda,
                s.fc_saldo_neto,
                s.partition_date
            FROM "awsdatacatalog"."ueno_common"."stk_ca_saldo" s
            where s.partition_date between '2025-10-01' and '2026-01-31'
                and S.cod_estado in ('A', 'N') --ABIERTA, NORMAL
                and desc_tipo_cliente = 'FISICA' --and s.cod_persona = 690695
        ),
        cuentas_cah_saldo as (
            select cod_persona,
                cod_nro_cuenta,
                cod_modulo,
                fc_saldo_neto,
                cod_moneda,
                cod_estado,
                partition_date
            from cuentas_cah_bloqueo_saldo
            union all
            select cod_persona,
                cod_nro_cuenta,
                cod_modulo,
                fc_saldo_neto,
                cod_moneda,
                cod_estado,
                partition_date
            from cuentas_cah_normal_abierta
        ),
        clientes_pre as (
            select s.partition_date,
                gv_id,
                s.cod_persona,
                sum(fc_saldo_neto) as fc_saldo_neto,
                sum(
                    case
                        when s.cod_moneda = 'USD' then s.fc_saldo_neto * c.val_cotizacion
                        else s.fc_saldo_neto
                    end
                ) fc_saldo_neto_gs
            from cuentas_cah_saldo s
                inner join ueno_hup_api_customers h on s.cod_persona = cast(h.cod_persona as bigint)
                left join dim_cotizaciones_usd c on s.partition_date = cast(c.dt_fecha as varchar)
                and s.cod_moneda = 'USD' --and s.cod_persona =690695
            group by 1,
                2,
                3
        ),
        tabla as (
            select gv_id,
                cod_persona,
                avg(fc_saldo_neto_gs) as saldo_promedio_mensual
            from clientes_pre
            group by 1,
                2
        )
        select *
        from tabla
        where saldo_promedio_mensual >= 0 --500.000
    ),
    clientes as (
        SELECT *
        FROM __dbt__cte__ep_saldo_promedio_cah
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(saldo_promedio_mensual, 0.05) OVER() AS Q1,
            APPROX_PERCENTILE(saldo_promedio_mensual, 0.95) OVER() AS Q3
        FROM clientes
    ),
    FILTRADO_OUTLIERS AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
        FROM ESTADISTICAS
    ),
    RANKING_DINAMICO AS (
        SELECT cod_persona,
            saldo_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY saldo_promedio_mensual ASC
            ) AS cluster_id --ACA DEFINO CUANTOS CLUSTER QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE saldo_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            saldo_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE saldo_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM RANKING_DINAMICO
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
	),

	tc_black_seg AS (
		SELECT 
			ge.cod_persona,ta.cod_modalidad,
			ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
		FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
		INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
		WHERE ta.cod_modalidad IN (54, 55) 
		  AND ta.estado = 'N'
	) --- RESULTADO FINAL ---
    SELECT cast(u.cod_persona as varchar) as cod_persona,
        'AHP' AS RETO,
        saldo_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4) THEN 1
            WHEN cluster_id IN (5, 6) THEN 2
            WHEN cluster_id IN (7) THEN 3
            WHEN cluster_id IN (8, 9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN (11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 500000
            WHEN B.cod_persona is not null and cluster_id IN (11) then 1000000
            WHEN cluster_id IN (1, 2, 3, 4) THEN 30000
            WHEN cluster_id IN (5, 6) THEN 50000
            WHEN cluster_id IN (7) THEN 100000
            WHEN cluster_id IN (8, 9) THEN 200000
            WHEN cluster_id IN (10) THEN 300000
            WHEN cluster_id IN (11) THEN 500000
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  cast(u.cod_persona as varchar) = B.cod_persona
	and ranking_persona = 1
    UNION ALL
    SELECT cast(u.cod_persona as varchar) as cod_persona,
        'CDA' AS RETO,
        saldo_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2, 3, 4) THEN 1
            WHEN cluster_id IN (5, 6) THEN 2
            WHEN cluster_id IN (7) THEN 3
            WHEN cluster_id IN (8, 9) THEN 4
            WHEN cluster_id IN (10) THEN 5
            WHEN cluster_id IN (11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 50000000
            WHEN B.cod_persona is not null and cluster_id IN (11) then 100000000
            WHEN cluster_id IN (1, 2, 3, 4, 6, 7, 8, 9, 10) THEN 5000000
            WHEN cluster_id IN (11) THEN 10000000
        END AS meta
    FROM UNIVERSO_COMPLETO u
     LEFT JOIN tc_black_seg B ON  cast(u.cod_persona as varchar) = B.cod_persona
	and ranking_persona = 1

),
CLUSTER_CASH_IN AS (
  with cotizacion AS (
        SELECT dt_fecha AS fecha,
            cod_moneda,
            val_cotizacion AS val_conversion
        FROM "awsdatacatalog"."ueno_common"."dim_cotizaciones_usd"
        WHERE cod_moneda = 'USD'
    ),
    ah_movimientos_his AS (
        SELECT *
        FROM (
                SELECT *,
                    row_number() over (
                        partition by fecha,
                        hora,
                        cod_usuario,
                        nro_secuencia
                        order by partition_date desc
                    ) as ranking
                FROM (
                        SELECT fec_valor,
                            hora,
                            cod_usuario,
                            nro_secuencia,
                            reversado,
                            fecha,
                            partition_date
                        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ah_movimientos_his"
                        WHERE cod_modalidad NOT IN ('33', '36')
                            AND partition_date >= '2025-08-01'
                    )
            )
        WHERE ranking = 1
    ) --dt_fecha_valor_transaccion + hora_transaccion + cod_usuario + cod_nro_secuencia es lo que se usa para crear el ID de la tabla fact_ca_movimiento
,
    movimientos_reversados_ca AS (
        SELECT CAST(CAST(fec_valor as TIMESTAMP) AS DATE) AS dt_fecha_valor_transaccion,
            hora AS hora_transaccion,
            cod_usuario,
            nro_secuencia AS cod_nro_secuencia,
            1 AS flag_movimiento_reversado
        FROM ah_movimientos_his
        WHERE reversado = 'S' -- Puede ser 'S' o 'N' y aparece asi en ambas filas (anulada y anulacion)
    ),
    movimientos_ca AS (
        SELECT f.cod_persona,
            f.cod_nro_cuenta,
            'CA' AS tipo_cuenta,
            cast(f.ts_fecha_movimiento as date) dt_fecha_movimiento,
            f.desc_transaccion_padre,
            f.desc_tipo_transaccion,
            f.cod_moneda,
            count(distinct f.id) as cantidad_transacciones,
            sum(fc_monto) as fc_monto,
            sum(fc_monto_lc) as fc_monto_lc,
            -- sum(IF(f.cod_moneda = 'USD', f.fc_monto_lc, f.fc_monto)) AS fc_monto_lc, 
            sum((f.fc_monto_lc / val_conversion)) AS fc_monto_usd
        from "awsdatacatalog"."ueno_common"."fact_ca_movimiento" f
            LEFT JOIN cotizacion g ON DATE(CAST(fecha AS TIMESTAMP)) = DATE(f.ts_fecha_movimiento)
            LEFT JOIN movimientos_reversados_ca a ON f.dt_fecha_valor_transaccion = a.dt_fecha_valor_transaccion
            AND f.hora_transaccion = a.hora_transaccion
            AND f.cod_usuario = a.cod_usuario
            AND f.cod_nro_secuencia = a.cod_nro_secuencia --agregamos ventana de 5 dias para adelante y 5 para atras para optimizar la query y no perder las trf donde no coincide la particion con la fecha de la trasnferencia
        WHERE true
            AND DATE(f.dt_fecha_transaccion) BETWEEN DATE '2025-10-01' AND DATE '2026-01-31'
            AND f.flag_reversado = false
            AND a.flag_movimiento_reversado IS NULL
            AND f.cod_tipo_transaccion = 'C'
            AND F.cod_transaccion_movimiento NOT IN ('9789', '702', '8951', '9724')
            AND F.cod_transaccion_padre NOT IN ('388') --ENTRE CUENTAS ueno
            and F.cod_modulo_padre not in ('3', '7')
            AND UPPER(desc_concepto) <> 'CDB'
        group by 1,
            2,
            3,
            4,
            5,
            6,
            7
    ),
    cc_movimientos_his AS (
        SELECT *
        FROM (
                SELECT *,
                    row_number() over (
                        partition by fecha,
                        hora,
                        cod_usuario,
                        nro_secuencia
                        order by partition_date desc
                    ) as ranking
                FROM (
                        SELECT fec_valor,
                            hora,
                            cod_usuario,
                            nro_secuencia,
                            reversado,
                            fecha,
                            partition_date
                        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_cc_movimientos_his"
                        WHERE cod_modalidad IN ('41') --limit 100
                            AND partition_date >= '2025-08-01'
                    )
            )
        WHERE ranking = 1
    ) --dt_fecha_valor_transaccion + hora_transaccion + cod_usuario + cod_nro_secuencia es lo que se usa para crear el ID de la tabla fact_ca_movimiento
,
    movimientos_reversados_cc AS (
        SELECT CAST(CAST(fec_valor as TIMESTAMP) AS DATE) AS dt_fecha_valor_transaccion,
            hora AS hora_transaccion,
            cod_usuario,
            nro_secuencia AS cod_nro_secuencia,
            1 AS flag_movimiento_reversado
        FROM cc_movimientos_his
        WHERE reversado = 'S' -- Puede ser 'S' o 'N' y aparece asi en ambas filas (anulada y anulacion)
    ),
    movimientos_cc AS (
        SELECT f.cod_persona,
            f.cod_nro_cuenta,
            'CC' AS tipo_cuenta,
            date(f.ts_fecha_movimiento) as dt_fecha_movimiento,
            f.desc_transaccion_padre,
            f.desc_tipo_transaccion,
            f.cod_moneda,
            COUNT(
                DISTINCT CONCAT(
                    COALESCE(CAST(f.dt_fecha_transaccion AS VARCHAR), ''),
                    COALESCE(CAST(f.hora_transaccion AS VARCHAR), ''),
                    COALESCE(CAST(f.cod_usuario AS VARCHAR), ''),
                    COALESCE(CAST(f.cod_nro_secuencia AS VARCHAR), '')
                )
            ) as cantidad_transacciones,
            -- sum(IF(f.cod_moneda = 'USD', f.fc_monto_lc, f.fc_monto)) AS fc_monto_lc, 
            sum(fc_monto) as fc_monto,
            sum(fc_monto_lc) as fc_monto_lc,
            sum((f.fc_monto_lc / val_conversion)) AS fc_monto_usd
        FROM "awsdatacatalog"."ueno_common"."fact_cc_movimiento" f
            LEFT JOIN cotizacion g ON DATE(CAST(fecha AS TIMESTAMP)) = DATE(f.ts_fecha_movimiento)
            LEFT JOIN movimientos_reversados_cc a ON f.dt_fecha_valor_transaccion = a.dt_fecha_valor_transaccion
            AND f.hora_transaccion = a.hora_transaccion
            AND f.cod_usuario = a.cod_usuario
            AND f.cod_nro_secuencia = a.cod_nro_secuencia
        WHERE true
            AND DATE(f.dt_fecha_transaccion) BETWEEN DATE '2025-10-01' AND DATE '2026-01-31'
            AND f.flag_reversado = false
            AND a.flag_movimiento_reversado IS NULL
            AND f.cod_tipo_transaccion = 'C'
            AND F.cod_transaccion_movimiento NOT IN ('9789', '702', '8951', '9724')
            AND F.cod_transaccion_padre NOT IN ('388') --ENTRE CUENTAS ueno
            and F.cod_modulo_padre not in ('3', '7')
            AND UPPER(desc_concepto) <> 'CDB'
        group by 1,
            2,
            3,
            4,
            5,
            6,
            7
    ),
    base_completa AS (
        SELECT *
        FROM movimientos_ca
        UNION ALL
        SELECT *
        FROM movimientos_cc
    ),
    final as (
        select cod_persona,
            DATE(dt_fecha_movimiento) as FECHA,
            fc_monto
        from base_completa b --where cod_persona =690695
        order by b.cod_persona desc,
            b.dt_fecha_movimiento desc
    ),
    METRICAS_USUARIO AS (
        SELECT cod_persona,
            (
                CAST(SUM(fc_monto) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
            ) AS monto_promedio_mensual
        FROM final
        GROUP BY 1
    ),
    ESTADISTICAS AS (
        SELECT *,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.15) OVER() AS Q1,
            APPROX_PERCENTILE(monto_promedio_mensual, 0.85) OVER() AS Q3 --- LOS PERCENTILES QUE ASUMO MEJOR PARA ELIMIANR LOS OUTLIERS
        FROM METRICAS_USUARIO
    ),
    FILTRADO_OUTLIERS AS (
        SELECT *,
            (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier --- filtramos outliers o valores atipicos para que el cluster sea lo mas real posible 
        FROM ESTADISTICAS
    ),
    RANKING_DINAMICO AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            NTILE(10) OVER (
                ORDER BY monto_promedio_mensual ASC
            ) AS cluster_id --ACA DEFINO CUANTOS DECILES QUIERO
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual <= limite_superior_outlier
    ),
    -- 2. Usuarios Outliers (Forzamos cluster 10)
    OUTLIERS_DETECTADOS AS (
        SELECT cod_persona,
            monto_promedio_mensual,
            11 AS cluster_id
        FROM FILTRADO_OUTLIERS
        WHERE monto_promedio_mensual > limite_superior_outlier
    ),
    -- 3. Unión de ambos universos
    UNIVERSO_COMPLETO AS (
        SELECT *
        FROM RANKING_DINAMICO
        UNION ALL
        SELECT *
        FROM OUTLIERS_DETECTADOS
    ),
    ge_cta_clientes AS (
    SELECT 
        nro_cuenta,cod_persona
    FROM (SELECT nro_cuenta,cod_persona,
            ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
          FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
          WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
          AND relacion = 'P')
    WHERE ranking_ge = 1
	),

	tc_black_seg AS (
		SELECT 
			ge.cod_persona,ta.cod_modalidad,
			ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
		FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
		INNER JOIN ge_cta_clientes ge ON ta.nro_cuenta = ge.nro_cuenta
		WHERE ta.cod_modalidad IN (54, 55) 
		  AND ta.estado = 'N'
	)--- RESULTADO FINAL ---
    SELECT CAST(u.cod_persona AS VARCHAR) AS cod_persona,
        'CASH_IN' AS RETO,
        monto_promedio_mensual as base_actual,
        CASE
            WHEN B.cod_persona is not null then 7 
            WHEN cluster_id IN (1, 2) THEN 1
            WHEN cluster_id IN (3, 4) THEN 2
            WHEN cluster_id IN (5, 6) THEN 3
            WHEN cluster_id IN (7, 8) THEN 4
            WHEN cluster_id IN (9, 10) THEN 5
            WHEN cluster_id IN (11) THEN 6
        END AS cluster_reto,
        CASE
            WHEN B.cod_persona is not null and cluster_id IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10) then 27500000
            WHEN B.cod_persona is not null and cluster_id IN (9,10,11) then ROUND((monto_promedio_mensual * 1.50) / 100000.0) * 100000 
            WHEN cluster_id IN (1) THEN 400000
            WHEN cluster_id IN (2) THEN 600000
            WHEN cluster_id IN (3) THEN 800000
            WHEN cluster_id IN (4) THEN 1200000
            WHEN cluster_id IN (5) THEN 2000000
            WHEN cluster_id IN (6) THEN 2800000
            WHEN cluster_id IN (7) THEN 4000000
            WHEN cluster_id IN (8) THEN 6000000
            WHEN cluster_id IN (9, 10) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000 --- EN ESTA LINEA ESTOS CLUSTER LLEVAN
            WHEN cluster_id IN (11) THEN ROUND((monto_promedio_mensual * 1.30) / 100000.0) * 100000 --- YA SE SUMO EL 30% 
        END AS meta
    FROM UNIVERSO_COMPLETO u
    LEFT JOIN tc_black_seg B ON  CAST(u.cod_persona AS VARCHAR) = B.cod_persona
	and ranking_persona = 1
),
SEGMENTO_BLACK AS (
    WITH ueno_hup_api_customers_clean AS (
        SELECT 
            TRIM(person_code) AS cod_persona,
            -- Solo calculamos un ranking si el objetivo final es validar que la persona existe y no está borrada
            ROW_NUMBER() OVER (PARTITION BY TRIM(person_code) ORDER BY COALESCE(updatedat, createdat) DESC) AS rn
        FROM "awsdatacatalog"."ueno_staging"."ueno_hup_api_customers"
        WHERE partition_date <= CAST(CURRENT_DATE AS VARCHAR)
          --AND (deletedat IS NULL OR deletedat = '')
    ),
    
    ge_cta_clientes_nrt AS (
        SELECT 
            nro_cuenta,
            cod_persona
        FROM (
            SELECT 
                nro_cuenta,
                cod_persona,
                ROW_NUMBER() OVER (PARTITION BY nro_cuenta ORDER BY fec_modificacion DESC) as ranking_ge
            FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
            WHERE partition_date = (SELECT MAX(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
              AND relacion = 'P'
        )
        WHERE ranking_ge = 1
    ),
    
    tc_black_final AS (
        SELECT 
            ge.cod_persona,
            ta.cod_modalidad,
            -- Usamos un solo ROW_NUMBER para obtener la tarjeta más reciente por persona
            ROW_NUMBER() OVER (PARTITION BY ge.cod_persona ORDER BY ta.fec_insercion DESC, ta.fec_modificacion DESC) AS ranking_persona
        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ta_cta_tarjetas_v2_nrt" ta
        INNER JOIN ge_cta_clientes_nrt ge ON ta.nro_cuenta = ge.nro_cuenta
        WHERE ta.cod_modalidad IN (54, 55) 
          AND ta.estado = 'N' -- 'N' equivale a valor = 1 según tu lógica
    )

    SELECT 
      distinct  cod_persona,
        cod_modalidad
        --COUNT(DISTINCT cod_persona) as total_clientes
    FROM tc_black_final
    WHERE ranking_persona = 1
    --GROUP BY 1
),
tabla as (
    SELECT f.COD_PERSONA,
    --- PROMEDIOS REALES (BASELINE) ---
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC' THEN base_actual END), 0) AS avg_real_trx_tc,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TD' THEN base_actual END), 0) AS avg_real_trx_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_PS' THEN base_actual END), 0) AS avg_real_trx_ps,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TC' THEN base_actual END), 0) AS avg_real_gasto_tc,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TD' THEN base_actual END), 0) AS avg_real_gasto_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_NFC' THEN base_actual END), 0) AS avg_real_trx_nfc,
    COALESCE(SUM(CASE WHEN RETO = 'AHP' THEN base_actual END), 0) AS avg_real_monto_ahp,
    COALESCE(SUM(CASE WHEN RETO = 'CDA' THEN base_actual END), 0) AS avg_real_monto_cda,
    COALESCE(SUM(CASE WHEN RETO = 'CASH_IN' THEN base_actual END), 0) AS avg_real_monto_cash,
    -- METAS: Si es NULL, asignamos el valor del Cluster 1 de cada reto
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 25 ELSE 3 end)) AS trx_con_tc,
    --COALESCE(SUM(case when RETO = 'TRX_TC' THEN META ELSE NULL END),3) AS trx_con_tc,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TD' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 22 ELSE 3 end)) AS trx_con_td,
   -- COALESCE(SUM(CASE WHEN RETO = 'TRX_TD' THEN META END), 3) AS trx_con_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_PS' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 22 ELSE 2 end)) AS  trx_PS,
   -- COALESCE(SUM(CASE WHEN RETO = 'TRX_PS' THEN META END), 2) AS trx_PS,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TC' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7500000 ELSE 80000 end)) AS  gasto_tc,
    --CAST(COALESCE(SUM(CASE WHEN RETO = 'GASTO_TC' THEN META END), 80000) AS BIGINT) AS gasto_tc,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TD' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7500000 ELSE 60000 end)) AS  gasto_td,
   -- CAST(COALESCE(SUM(CASE WHEN RETO = 'GASTO_TD' THEN META END), 60000) AS BIGINT) AS gasto_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_NFC' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 25 ELSE 3 end)) AS  trx_NFC,
    --COALESCE(SUM(CASE WHEN RETO = 'TRX_NFC' THEN META END), 3) AS trx_NFC,
    CAST(COALESCE(SUM(CASE WHEN RETO = 'AHP' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 1000000 ELSE 30000 end))AS BIGINT) AS monto_ahp,
   -- COALESCE(SUM(CASE WHEN RETO = 'AHP' THEN META END), 30000) AS monto_ahp,
    CAST(COALESCE(SUM(CASE WHEN RETO = 'CDA' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 50000000 ELSE 5000000 end))AS BIGINT) AS  monto_cda,
   --CAST(COALESCE(SUM(CASE WHEN RETO = 'CDA' THEN META END), 5000000) AS BIGINT) AS monto_cda,
    CAST(COALESCE(SUM(CASE WHEN RETO = 'CASH_IN' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 27500000 ELSE 200000 end))AS BIGINT) AS monto_cash_in,
    --CAST(COALESCE(SUM(CASE WHEN RETO = 'CASH_IN' THEN META END), 200000) AS BIGINT) AS monto_cash_in,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC_3C' THEN META END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 10 ELSE 2 end)) AS  trx_con_tc_3c,
   -- COALESCE(SUM(CASE WHEN RETO = 'TRX_TC_3C' THEN META END), 2) AS trx_con_tc_3c,
    --- CLUSTERS (DEFAULT 7 SI ES BLACK, 0 SI NO LO ES) ---
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_trx_con_tc,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TD' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_trx_con_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_PS' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_trx_PS,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TC' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_gasto_tc,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TD' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_gasto_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_NFC' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_trx_nfc,
    COALESCE(SUM(CASE WHEN RETO = 'AHP' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_monto_ahp,
    COALESCE(SUM(CASE WHEN RETO = 'CDA' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_monto_cda,
    COALESCE(SUM(CASE WHEN RETO = 'CASH_IN' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_monto_cash_in,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC_3C' THEN cluster_reto END), MAX(CASE WHEN B.cod_persona IS NOT NULL THEN 7 ELSE 0 END)) AS cl_trx_con_tc_3c,
    /*
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC' THEN cluster_reto END), 0) AS cl_trx_con_tc,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TD' THEN cluster_reto END), 0) AS cl_trx_con_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_PS' THEN cluster_reto END), 0) AS cl_trx_PS,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TC' THEN cluster_reto END), 0) AS cl_gasto_tc,
    COALESCE(SUM(CASE WHEN RETO = 'GASTO_TD' THEN cluster_reto END), 0) AS cl_gasto_td,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_NFC' THEN cluster_reto END), 0) AS cl_trx_nfc,
    COALESCE(SUM(CASE WHEN RETO = 'AHP' THEN cluster_reto END), 0) AS cl_monto_ahp,
    COALESCE(SUM(CASE WHEN RETO = 'CDA' THEN cluster_reto END), 0) AS cl_monto_cda,
    COALESCE(SUM(CASE WHEN RETO = 'CASH_IN' THEN cluster_reto END), 0) AS cl_monto_cash_in,
    COALESCE(SUM(CASE WHEN RETO = 'TRX_TC_3C' THEN cluster_reto END), 0) AS cl_trx_con_tc_3c,
    */
    CAST(current_date AS VARCHAR) AS partition_date
    FROM (
            SELECT * FROM CLUSTER_TRX_TC
            UNION ALL
            SELECT * FROM CLUSTER_TRX_TD
            UNION ALL
            SELECT * FROM CLUSTER_TRX_PS
            UNION ALL
            SELECT * FROM CLUSTER_GASTO_TC
            UNION ALL
            SELECT * FROM CLUSTER_GASTO_TD
            UNION ALL
            SELECT * FROM CLUSTER_TRX_NFC
            UNION ALL
            SELECT * FROM CLUSTER_AHP_CDA
            UNION ALL
            SELECT *FROM CLUSTER_CASH_IN
        ) f
   LEFT JOIN SEGMENTO_BLACK B ON F.COD_PERSONA = B.COD_PERSONA
    GROUP BY 1
)
select t.COD_PERSONA as cod_persona,
    avg_real_trx_tc,
    avg_real_trx_td,
    avg_real_trx_ps,
    avg_real_gasto_tc,
    avg_real_gasto_td,
    avg_real_trx_nfc,
    avg_real_monto_ahp,
    avg_real_monto_cda,
    avg_real_monto_cash,
    trx_con_tc as cant_obj_trx_tc,
    trx_con_td as cant_obj_trx_td,
    trx_PS as cant_obj_trx_ps,
    gasto_tc as fc_obj_gasto_tc,
    gasto_td as fc_obj_gasto_td,
    trx_NFC as cant_obj_trx_nfc,
    monto_ahp as fc_obj_monto_ahp,
    monto_cda as fc_obj_monto_cda,
    monto_cash_in as fc_obj_monto_cash_in,
    trx_con_tc_3c as cant_obj_trx_tc_cuotas,
    cl_trx_con_tc as cant_cluster_obj_trx_tc,
    cl_trx_con_td as cant_cluster_obj_trx_td,
    cl_trx_PS as cant_cluster_obj_trx_ps,
    cl_gasto_tc as fc_cluster_obj_gasto_tc,
    cl_gasto_td as fc_cluster_obj_gasto_td,
    cl_trx_nfc as cant_cluster_obj_trx_nfc,
    cl_monto_ahp as fc_cluster_obj_monto_ahp,
    cl_monto_cda as fc_cluster_obj_monto_cda,
    cl_monto_cash_in as fc_cluster_obj_monto_cash_in,
    cl_trx_con_tc_3c as cant_cluster_obj_trx_tc_cuotas,
    cast(current_timestamp as varchar) as ingested_timestamp,
    cast(partition_date as varchar) as partition_date
FROM tabla t
--join SEGMENTO_BLACK b  on t.cod_persona = b.cod_persona
--WHERE cod_persona in ('690695','463650')
