WITH seguimiento_diario AS (
    SELECT 
        cod_persona,
        flag_ap,
        cant_ap_txr_objetivo,
        cant_ap_txr_progreso,
        fecha_ap,
        flag_mont_cda,
        fc_mont_cda_objetivo,
        fc_mont_cda_progreso,
        fecha_cda,
        partition_date,
        anio_mes_particion
    FROM (
        SELECT 
            cod_persona,
            flag_ap,
            cant_ap_txr_objetivo,
            cant_ap_txr_progreso,
            DATE(ts_processed_timestamp_ap) AS fecha_ap,
            flag_mont_cda,
            fc_mont_cda_objetivo,
            fc_mont_cda_progreso,
            DATE(ts_processed_timestamp_mont_cda) AS fecha_cda,
            partition_date,
            SUBSTRING(partition_date, 1, 7) AS anio_mes_particion,
            ROW_NUMBER() OVER (
                PARTITION BY cod_persona, SUBSTRING(partition_date, 1, 7)
                ORDER BY partition_date DESC
            ) AS rn_ultimo_dia
        FROM "ueno_common"."stk_ben_desafio_mundialista_diario_v2"
        WHERE partition_date >= '2026-03-01' -- and cod_persona =8152414
    )
    WHERE rn_ultimo_dia = 1
), 
base_general AS (
    SELECT * FROM seguimiento_diario 
    WHERE (date_format(fecha_ap, '%Y-%m') = anio_mes_particion 
       OR date_format(fecha_cda, '%Y-%m') = anio_mes_particion)
),
base_cda_ganadores AS (
    SELECT 
        cod_persona,
        anio_mes_particion AS mes  -- Traemos el mes formateado 'YYYY-MM'
    FROM base_general 
    WHERE flag_mont_cda = 'true'
),
clientes_maestro AS (
    SELECT nro_cuenta, cod_persona, relacion
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE DATE(partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) 
      AND relacion = 'P'
),
 cotizacion AS (
    SELECT 
        CAST(dt_fecha AS DATE) AS fecha,
        cod_moneda, 
        val_cotizacion AS val_conversion
    FROM "AwsDataCatalog"."ueno_common"."dim_cotizaciones_usd"
    WHERE cod_moneda = 'USD'
),
base_cda AS (
    SELECT 
        d.cod_persona,             -- Incluimos el código de persona para poder cruzar
        date_format(CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE), '%Y-%m') AS mes, -- Homologamos a formato 'YYYY-MM'
        COUNT(DISTINCT ah.nro_cuenta) AS cant_aperturas,
        SUM(CASE 
                WHEN ah.cod_moneda = 'USD' THEN CAST(SPLIT(ah.sal_total, ',')[1] AS BIGINT) * COALESCE(c.val_conversion, 1)  
                ELSE CAST(SPLIT(ah.sal_total, ',')[1] AS BIGINT)
            END) AS monto_total_gs,
        'CDA' AS producto
    FROM ueno_staging.ueno_bankitti_ah_cta_certificados ah
    LEFT JOIN clientes_maestro cli ON ah.nro_cuenta = cli.nro_cuenta -- (Asegúrate de tener esta CTE definida arriba de ser necesario)
    INNER JOIN ueno_common.dim_persona_fisica d ON cli.cod_persona = CAST(d.cod_persona AS VARCHAR)
    LEFT JOIN cotizacion c 
        ON CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE) = c.fecha
    WHERE 
        ah.partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ah_cta_certificados)
        AND ah.estado = 'N'
        AND CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE) >= DATE'2025-03-01'
       -- and cli.cod_persona ='8136996'
    GROUP BY 1, 2  -- Agrupamos por persona (1) y mes (2)
)

-- ==========================================
-- OPCIÓN A: RESUMEN MENSUAL TOTAL
-- ==========================================
SELECT 
    g.mes,
    g.cod_persona,
   -- COUNT(DISTINCT g.cod_persona) AS total_ganadores_campana,
    SUM(COALESCE(c.cant_aperturas, 0)) AS total_cdas_abiertos,
    SUM(COALESCE(c.monto_total_gs, 0)) AS monto_total_gs
FROM base_cda_ganadores g
left JOIN base_cda c 
    ON CAST(g.cod_persona AS VARCHAR) = CAST(c.cod_persona AS VARCHAR)
   AND g.mes = c.mes
GROUP BY 1--,2
--having (SUM(COALESCE(c.cant_aperturas, 0))>1)
ORDER BY 1--;

-- ==========================================
-- OPCIÓN B: DETALLE POR PERSONA
-- ==========================================
-- SELECT 
--     g.cod_persona,
--     g.mes,
--     COALESCE(c.cant_aperturas, 0) AS cant_aperturas_realizadas,
--     COALESCE(c.monto_total_gs, 0) AS monto_total_gs
-- FROM base_cda_ganadores g
-- LEFT JOIN base_cda c 
--     ON CAST(g.cod_persona AS VARCHAR) = CAST(c.cod_persona AS VARCHAR)
--    AND g.mes = c.mes;