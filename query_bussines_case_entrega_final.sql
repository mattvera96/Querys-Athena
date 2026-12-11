
-----DE TRANSACCIONES----
WITH
clientes_maestro AS (
    SELECT nro_cuenta, cod_persona, relacion
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE DATE(partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) 
      AND relacion = 'P'
),
seguimiento_diario AS (
    SELECT 
        cod_persona,
        flag_tc,
        cant_tc_txr_objetivo,
        flag_td,
        cant_td_txr_objetivo,
        partition_date,
        anio_mes_particion
    FROM (
        SELECT 
            cod_persona,
            flag_tc,
            cant_tc_txr_objetivo,
            flag_td,
            cant_td_txr_objetivo,
            partition_date,
            SUBSTRING(partition_date, 1, 7) AS anio_mes_particion,
            ROW_NUMBER() OVER (
                PARTITION BY cod_persona, SUBSTRING(partition_date, 1, 7)
                ORDER BY partition_date DESC
            ) AS rn_ultimo_dia
        FROM "ueno_common"."stk_ben_desafio_mundialista_diario_v2"
        WHERE partition_date = '2026-06-01'
    )
    WHERE rn_ultimo_dia = 1
),
user_engagement_mensual AS (
    SELECT
        CAST(external_user_id AS varchar) AS cod_persona,
        date_format(DATE(SUBSTRING(formatted_time, 1, 10)), '%Y-%m') AS mes_engagement
    FROM ueno_staging.ueno_braze_users_messages_inappmessage_impression
    WHERE
        UPPER(campaign_name) LIKE '%RETOS MUNDIAL%'
        AND DATE(SUBSTRING(formatted_time, 1, 10)) BETWEEN DATE '2026-03-01' AND DATE '2026-07-31'
        AND partition_date >= '2026-01-01'
    GROUP BY 1, 2
),
base_historica_tarjetas AS (
    SELECT
        CAST(c.cod_persona AS VARCHAR) AS cod_persona,
        date_format(DATE(SUBSTRING(t.fec_operacion, 1, 10)), '%Y-%m') AS mes,
        CASE WHEN t.nro_cuenta = t.cta_externa THEN 'TC' ELSE 'TD' END AS producto_tarjeta,
        CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS monto_gs,
        t.nro_comprobante
    FROM AwsDataCatalog.ueno_staging.ueno_tarjetas_ah_con_dia_det t
    INNER JOIN clientes_maestro c 
        ON (CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END) = c.nro_cuenta
    WHERE t.fec_operacion <> '1'
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
      AND t.partition_date >= '2025-09-01'
      AND DATE(SUBSTRING(t.fec_operacion, 1, 10)) BETWEEN DATE '2025-10-01' AND DATE '2026-01-31'
),
promedios_historicos_tc AS (
    SELECT 
        cod_persona,
        (CAST(SUM(CASE WHEN monto_gs >= 100000 THEN monto_gs ELSE 0 END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_monto_prom_tc,
        (CAST(COUNT(DISTINCT CASE WHEN monto_gs >= 100000 THEN nro_comprobante END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_trx_prom_tc
    FROM base_historica_tarjetas
    WHERE producto_tarjeta = 'TC'
    GROUP BY 1
),
promedios_historicos_td AS (
    SELECT 
        cod_persona,
        (CAST(SUM(CASE WHEN monto_gs >= 50000 THEN monto_gs ELSE 0 END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_monto_prom_td,
        (CAST(COUNT(DISTINCT CASE WHEN monto_gs >= 50000 THEN nro_comprobante END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_trx_prom_td
    FROM base_historica_tarjetas
    WHERE producto_tarjeta = 'TD'
    GROUP BY 1
),
transacciones_campana AS (
    SELECT
        CAST(c.cod_persona AS VARCHAR) AS cod_persona,
        date_format(DATE(SUBSTRING(t.fec_operacion, 1, 10)), '%Y-%m') AS mes,
        CASE WHEN t.nro_cuenta = t.cta_externa THEN 'TC' ELSE 'TD' END AS producto_tarjeta,
        CAST(SPLIT(t.imp_mon_movimiento, ',')[1] AS BIGINT) AS monto_gs,
        t.nro_comprobante
    FROM AwsDataCatalog.ueno_staging.ueno_tarjetas_ah_con_dia_det t
    INNER JOIN clientes_maestro c 
        ON (CASE WHEN t.nro_cuenta <> t.cta_externa THEN t.cta_externa ELSE t.nro_cuenta END) = c.nro_cuenta
    WHERE t.fec_operacion <> '1'
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO','DEBITO AUTOMATICO')
      AND t.partition_date >= '2026-01-01'
      AND DATE(SUBSTRING(t.fec_operacion, 1, 10)) BETWEEN DATE '2026-03-01' AND DATE '2026-07-31'
),
metricas_campana_mes AS (
    SELECT 
        cod_persona,
        mes,
        COUNT(DISTINCT CASE WHEN producto_tarjeta = 'TC' AND monto_gs >= 100000 THEN nro_comprobante END) AS tx_validas_tc,
        SUM(CASE WHEN producto_tarjeta = 'TC' AND monto_gs >= 100000 THEN monto_gs ELSE 0 END) AS gasto_tc,
        COUNT(DISTINCT CASE WHEN producto_tarjeta = 'TD' AND monto_gs >= 50000  THEN nro_comprobante END) AS tx_validas_td,
        SUM(CASE WHEN producto_tarjeta = 'TD' AND monto_gs >= 50000  THEN monto_gs ELSE 0 END) AS gasto_td
    FROM transacciones_campana
    GROUP BY 1, 2
),
-- DETALLE INDIVIDUAL DE INCREMENTALIDAD DE GANADORES TC
incremental_ganadores_tc AS (
    SELECT 
        m.mes,
        m.cod_persona,
        m.tx_validas_tc AS trx_actuales,
        m.gasto_tc AS gasto_actual,
        -- Si el cliente es nuevo y no tiene historial, asumimos que su base es 0 para que todo su consumo sume como incremental
        COALESCE(h.hist_trx_prom_tc, 0.0) AS hist_trx_promedio,
        COALESCE(h.hist_monto_prom_tc, 0.0) AS hist_gasto_promedio
    FROM metricas_campana_mes m
    INNER JOIN seguimiento_diario sd ON m.cod_persona = CAST(sd.cod_persona AS VARCHAR) --AND m.mes = sd.anio_mes_particion
    --INNER JOIN user_engagement_mensual b ON m.cod_persona = b.cod_persona AND m.mes = b.mes_engagement
    LEFT JOIN promedios_historicos_tc h ON m.cod_persona = h.cod_persona
    WHERE sd.flag_tc = 'true'
      AND m.tx_validas_tc >= CAST(sd.cant_tc_txr_objetivo AS BIGINT)
),
-- DETALLE INDIVIDUAL DE INCREMENTALIDAD DE GANADORES TD
incremental_ganadores_td AS (
    SELECT 
        m.mes,
        m.cod_persona,
        m.tx_validas_td AS trx_actuales,
        m.gasto_td AS gasto_actual,
        COALESCE(h.hist_trx_prom_td, 0.0) AS hist_trx_promedio,
        COALESCE(h.hist_monto_prom_td, 0.0) AS hist_gasto_promedio
    FROM metricas_campana_mes m
    INNER JOIN seguimiento_diario sd ON m.cod_persona = CAST(sd.cod_persona AS VARCHAR) --AND m.mes = sd.anio_mes_particion
    --INNER JOIN user_engagement_mensual b ON m.cod_persona = b.cod_persona AND m.mes = b.mes_engagement
    LEFT JOIN promedios_historicos_td h ON m.cod_persona = h.cod_persona
    WHERE sd.flag_td = 'true'
      AND m.tx_validas_td >= CAST(sd.cant_td_txr_objetivo AS BIGINT)
)

-- =========================================================================
-- REPORTE FINAL: VALOR INCREMENTAL NETO GENERADO POR LA CAMPAÑA
-- =========================================================================
SELECT 
    'TARJETA DE CREDITO' AS tipo_desafio,
    mes,
    COUNT(DISTINCT cod_persona) AS total_ganadores,
    SUM(trx_actuales) AS total_trx_mes,
    -- Sumarización del delta directo (Actual vs Pasado) por usuario ganador
    CAST(SUM(CAST(trx_actuales AS DOUBLE) - hist_trx_promedio) AS BIGINT) AS transacciones_incrementales,
    SUM(gasto_actual) AS facturacion_total_mes,
    CAST(SUM(CAST(gasto_actual AS DOUBLE) - hist_gasto_promedio) AS BIGINT) AS facturacion_incremental_gs
FROM incremental_ganadores_tc
GROUP BY 1, 2

UNION ALL

SELECT 
    'TARJETA DE DEBITO' AS tipo_desafio,
    mes,
    COUNT(DISTINCT cod_persona) AS total_ganadores,
    SUM(trx_actuales) AS total_trx_mes,
    CAST(SUM(CAST(trx_actuales AS DOUBLE) - hist_trx_promedio) AS BIGINT) AS transacciones_incrementales,
    SUM(gasto_actual) AS facturacion_total_mes,
    CAST(SUM(CAST(gasto_actual AS DOUBLE) - hist_gasto_promedio) AS BIGINT) AS facturacion_incremental_gs
FROM incremental_ganadores_td
GROUP BY 1, 2
ORDER BY tipo_desafio, mes;

-------------------------------
/*ahorro programado*/
-----------------------------------------

WITH
cotizacion AS (
    SELECT
        dt_fecha AS fecha,
        cod_moneda,
        val_cotizacion AS val_conversion
    FROM ueno_common.dim_cotizaciones_usd
    WHERE cod_moneda = 'USD'
),
clientes_maestro AS (
    SELECT nro_cuenta, cod_persona, relacion
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE DATE(partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) 
      AND relacion = 'P'
),
seguimiento_diario AS (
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
        WHERE partition_date >= '2026-03-01'
    )
    WHERE rn_ultimo_dia = 1
), 
base_general AS (
    SELECT * FROM seguimiento_diario 
    WHERE (date_format(fecha_ap, '%Y-%m') = anio_mes_particion 
       OR date_format(fecha_cda, '%Y-%m') = anio_mes_particion)
),
-- Vistas de In-App Messages / Push en Braze
user_engagement_mensual AS (
    SELECT
        CAST(external_user_id AS varchar) AS cod_persona,
        date_format(DATE(SUBSTRING(formatted_time, 1, 10)), '%Y-%m') AS mes_engagement,
        COUNT(DISTINCT id) AS total_impressions
    FROM ueno_staging.ueno_braze_users_messages_inappmessage_impression
    WHERE
        UPPER(campaign_name) LIKE '%RETOS MUNDIAL%'
        AND DATE(SUBSTRING(formatted_time, 1, 10)) BETWEEN DATE '2026-03-01' AND DATE '2026-07-31'
        AND partition_date >= '2026-01-01'
    GROUP BY 1, 2
),
-- DETALLE DE TODOS LOS AHORROS PROGRAMADOS (AHP) APERTURADOS
detalle_ahp AS (
    SELECT 
        CAST(ct.cod_persona AS VARCHAR) AS cod_persona,
        date_format(CAST(SUBSTRING(CAST(ah.fec_apertura AS varchar), 1, 10) AS date), '%Y-%m') AS mes,
        ah.fec_apertura, 
        CAST(SUBSTRING(CAST(ah.fec_apertura AS varchar), 1, 10) AS date) AS fecha_apertura,
        ah.nro_cuenta,
        CASE
            WHEN ah.cod_moneda = 'USD' THEN CAST(SPLIT(p.mto_cuota, ',')[1] AS BIGINT) * COALESCE(c.val_conversion, 1)
            ELSE CAST(SPLIT(p.mto_cuota, ',')[1] AS BIGINT)
        END AS monto_cuota_gs
    FROM "ueno_staging"."ueno_bankitti_ah_cta_plazos" ah
    INNER JOIN clientes_maestro ct ON ah.nro_cuenta = ct.nro_cuenta
    LEFT JOIN "ueno_staging"."ueno_bankitti_ah_pro_cuotas" p 
        ON ah.nro_cuenta = p.nro_cuenta AND CAST(p.nro_cuota AS INT) = 1
    LEFT JOIN cotizacion c 
        ON CAST(SUBSTRING(CAST(ah.fec_apertura AS varchar), 1, 10) AS date) = c.fecha
    WHERE ah.partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ah_cta_plazos)
      AND CAST(SUBSTRING(CAST(ah.fec_apertura AS varchar), 1, 10) AS date) BETWEEN DATE '2026-03-01' AND DATE '2026-07-31'
),
-- IDENTIFICAMOS EXCLUSIVAMENTE EL PRIMER AHP QUE LOGRÓ LA META EN EL MES
ahp_validos_ordenados AS (
    SELECT 
        bg.cod_persona,
        bg.anio_mes_particion AS mes,
        da.nro_cuenta AS ahp_ganador,
        da.fecha_apertura,
        da.monto_cuota_gs,
        CAST(bg.cant_ap_txr_objetivo AS BIGINT) AS reto_campana,
        -- Numeramos secuencialmente del más antiguo al más nuevo sólo los que cumplen el reto
        ROW_NUMBER() OVER (
            PARTITION BY bg.cod_persona, bg.anio_mes_particion
            ORDER BY da.fec_apertura ASC
        ) AS rn_primer_ahp_cumplidor
    FROM base_general bg
    INNER JOIN detalle_ahp da 
        ON CAST(bg.cod_persona AS VARCHAR) = da.cod_persona
       AND bg.anio_mes_particion = da.mes
    WHERE bg.flag_ap = 'true'
      -- Filtro de Cumplimiento: La cuota calculada debe ser mayor o igual al objetivo asignado
      AND da.monto_cuota_gs >= CAST(bg.cant_ap_txr_objetivo AS BIGINT)
),
primer_ahp_victoria AS (
    SELECT 
        a.cod_persona,
        a.mes,
        a.ahp_ganador,          
        a.fecha_apertura,
        a.monto_cuota_gs,
        a.reto_campana,
        b.total_impressions AS impresiones_push_mes 
    FROM ahp_validos_ordenados a
    left JOIN user_engagement_mensual b 
        ON CAST(a.cod_persona AS VARCHAR) = b.cod_persona 
      AND a.mes = b.mes_engagement
    WHERE a.rn_primer_ahp_cumplidor = 1
)
-- ==========================================
-- RESULTADO FINAL METRICAS MENSUALES UNIFICADAS
-- ==========================================
SELECT 
    mes,
    COUNT(DISTINCT cod_persona) AS total_ganadores_ahp,
    COUNT(DISTINCT ahp_ganador) AS cant_apert,           -- Conteo exacto de 1 cuenta por ganador
    SUM(monto_cuota_gs) AS monto_acumulado_primeras_cuotas,
    SUM(reto_campana) AS monto_reto
FROM primer_ahp_victoria 
GROUP BY 1
ORDER BY 1;

-------------------------------
/*cda*/
-----------------------------------------
WITH
cotizacion AS (
    SELECT
        dt_fecha AS fecha,
        cod_moneda,
        val_cotizacion AS val_conversion
    FROM ueno_common.dim_cotizaciones_usd
    WHERE cod_moneda = 'USD'
),
clientes_maestro AS (
    SELECT nro_cuenta, cod_persona, relacion
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE DATE(partition_date) = DATE(CURRENT_DATE - INTERVAL '5' DAY) 
      AND relacion = 'P'
),
seguimiento_diario AS (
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
        WHERE partition_date >= '2026-03-01'
    )
    WHERE rn_ultimo_dia = 1
), 
base_general AS (
    SELECT * FROM seguimiento_diario 
    WHERE (date_format(fecha_ap, '%Y-%m') = anio_mes_particion 
       OR date_format(fecha_cda, '%Y-%m') = anio_mes_particion)
),
-- NUEVA CTE: Vistas de In-App Messages / Push en Braze
user_engagement_mensual AS (
    SELECT
        CAST(external_user_id AS varchar) AS cod_persona,
        date_format(DATE(SUBSTRING(formatted_time, 1, 10)), '%Y-%m') AS mes_engagement,
        COUNT(DISTINCT id) AS total_impressions
    FROM ueno_staging.ueno_braze_users_messages_inappmessage_impression
    WHERE
        UPPER(campaign_name) LIKE '%RETOS MUNDIAL%'
        AND DATE(SUBSTRING(formatted_time, 1, 10)) BETWEEN DATE '2026-03-01' AND DATE '2026-07-31'
        AND partition_date >= '2026-01-01'
    GROUP BY 1, 2
),
-- DETALLE DE TODOS LOS CDA APERTURADOS
detalle_cda AS (
    SELECT 
        CAST(d.cod_persona AS VARCHAR) AS cod_persona,
        date_format(CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE), '%Y-%m') AS mes,
        ah.fec_apertura, 
        CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE) AS fecha_apertura,
        ah.nro_cuenta,
        CASE 
            WHEN ah.cod_moneda = 'USD' THEN CAST(SPLIT(ah.sal_total, ',')[1] AS BIGINT) * COALESCE(c.val_conversion, 1)  
            ELSE CAST(SPLIT(ah.sal_total, ',')[1] AS BIGINT)
        END AS monto_cda_gs
    FROM ueno_staging.ueno_bankitti_ah_cta_certificados ah
    LEFT JOIN clientes_maestro cli ON ah.nro_cuenta = cli.nro_cuenta
    INNER JOIN ueno_common.dim_persona_fisica d ON cli.cod_persona = CAST(d.cod_persona AS VARCHAR)
    LEFT JOIN cotizacion c ON CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE) = c.fecha
    WHERE 
        ah.partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ah_cta_certificados)
        AND ah.estado = 'N'
        AND CAST(SUBSTRING(ah.fec_apertura, 1, 10) AS DATE) >= DATE'2025-03-01'
),
-- EVALUAMOS EL ORDEN DE LOS CDA QUE CUMPLIERON EL OBJETIVO
cda_validos_ordenados AS (
    SELECT 
        bg.cod_persona,
        bg.anio_mes_particion AS mes,
        dc.nro_cuenta AS cda_ganador,
        dc.fecha_apertura,
        dc.monto_cda_gs AS monto_cda_ganador,
        CAST(bg.fc_mont_cda_objetivo AS BIGINT) AS reto_campana, -- Casteado aquí para evitar problemas adelante
        ROW_NUMBER() OVER (
            PARTITION BY bg.cod_persona, bg.anio_mes_particion
            ORDER BY dc.fec_apertura ASC
        ) AS rn_primer_cda_cumplidor
    FROM base_general bg
    INNER JOIN detalle_cda dc 
        ON CAST(bg.cod_persona AS VARCHAR) = dc.cod_persona
       AND bg.anio_mes_particion = dc.mes
    WHERE bg.flag_mont_cda = 'true'
      AND dc.monto_cda_gs >= CAST(bg.fc_mont_cda_objetivo AS BIGINT)
),
primer_cda_victoria AS (
    SELECT 
        c.cod_persona,
        c.mes,
        c.cda_ganador,          
        c.fecha_apertura,
        c.monto_cda_ganador,
        c.reto_campana,
        b.total_impressions AS impresiones_push_mes 
    FROM cda_validos_ordenados c
    left JOIN user_engagement_mensual b 
        ON CAST(c.cod_persona AS VARCHAR) = b.cod_persona
       AND c.mes = b.mes_engagement
    WHERE c.rn_primer_cda_cumplidor = 1 
    -- Eliminamos el ORDER BY que estaba aquí
)
SELECT 
    mes,
    COUNT(DISTINCT cod_persona) AS personas,
    COUNT(DISTINCT cda_ganador) AS cant_apert,
    SUM(monto_cda_ganador) AS monto_acumulado,
    SUM(reto_campana) AS monto_reto -- Suma directa y segura
FROM primer_cda_victoria 
GROUP BY 1
ORDER BY 1--; -- El ordenamiento se hace aquí, al final de todo el script

--------------------------------------------------------------------------
/* PRESTAMO*/
---------------------------------------------------------------------------

WITH seguimiento_diario AS (
    SELECT 
        cod_persona,
        flag_prestamo,
        cant_prestamo_txr_objetivo,
        fecha_prestamo,
        partition_date,
        anio_mes_particion
    FROM (
        SELECT 
            cod_persona,
            flag_prestamo, 
            cant_prestamo_txr_objetivo, 
            DATE(ts_processed_timestamp_prestamo ) AS fecha_prestamo,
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
    WHERE (date_format(fecha_prestamo, '%Y-%m') = anio_mes_particion)
),
base_prestamo_ganadores AS (
    SELECT 
        cod_persona,
        anio_mes_particion AS mes  -- Traemos el mes formateado 'YYYY-MM'
    FROM base_general 
    WHERE flag_prestamo = 'true'
    
),
base_prestamo as  (
select cod_persona,
       dt_fecha_inicio,
       fc_monto_lc,
       partition_date
from stk_pre_prestamo  where cod_estado ='C'  AND  partition_date = '2026-05-26' 
AND dt_fecha_inicio >=date'2026-03-01'
)-- Bloque de cruce final:
SELECT 
   -- g.cod_persona,
    g.mes AS mes_ganador,
   -- p.dt_fecha_inicio AS fecha_desembolso,
   -- date_format(p.dt_fecha_inicio, '%Y-%m'),
    sum(p.fc_monto_lc )AS monto_desembolsado
FROM base_prestamo_ganadores g
INNER JOIN base_prestamo p 
    ON g.cod_persona = p.cod_persona
   AND date_format(p.dt_fecha_inicio, '%Y-%m') = g.mes
 group by 1
 --------------------------------------------------------
 /*PAGO DE SERVICIOS*/
 ----------------------------------------------------------
 
 WITH
-- =========================================================================
-- STEP 1: SEGÚN TU PREMISA, CAPTURAMOS LA FOTO AL CIERRE FINAL DE LA CAMPAÑA
-- =========================================================================
seguimiento_diario AS (
    SELECT 
        cod_persona,
        flag_pserv,
        cant_pserv_txr_objetivo
    FROM (
        SELECT 
            cod_persona,
            flag_pserv,
            cant_pserv_txr_objetivo,
            ROW_NUMBER() OVER (
                PARTITION BY cod_persona 
                ORDER BY partition_date DESC
            ) AS rn_ultimo_registro
        FROM "ueno_common"."stk_ben_desafio_mundialista_diario_v2"
        WHERE partition_date = '2026-06-01' -- Foto final real post-cierre de campaña
    )
    WHERE rn_ultimo_registro = 1
),

-- =========================================================================
-- STEP 2: ENGAGEMENT MENSUAL (BRAZE)
-- =========================================================================
user_engagement_mensual AS (
    SELECT
        CAST(external_user_id AS varchar) AS cod_persona,
        date_format(DATE(SUBSTRING(formatted_time, 1, 10)), '%Y-%m') AS mes_engagement
    FROM ueno_staging.ueno_braze_users_messages_inappmessage_impression
    WHERE UPPER(campaign_name) LIKE '%RETOS MUNDIAL%'
      AND DATE(SUBSTRING(formatted_time, 1, 10)) BETWEEN DATE '2026-03-01' AND DATE '2026-05-31'
      AND partition_date >= '2026-01-01'
    GROUP BY 1, 2
),

-- =========================================================================
-- STEP 3: BASE HISTÓRICA DE PAGOS (OCT '25 A ENE '26) CON TU FILTRO DE >= 70.000
-- =========================================================================
base_historica_pagos AS (
    SELECT
        d.cod_persona,
        date_format(date(f.dt_fecha_pago), '%Y-%m') AS mes,
        CAST(f.fc_monto_transaccion AS BIGINT) AS monto_pago,
        f.cod_nro_transaccion
    FROM "awsdatacatalog"."ueno_common"."fact_ps_pago" f
    INNER JOIN "awsdatacatalog"."ueno_common"."dim_persona" d 
        ON d.cod_persona = f.cod_persona AND d.cod_tipo_persona = 'F'
    WHERE f.flag_par_reversado = false
      AND f.desc_movimiento <> 'SUSCRIP SONY ONE'
      AND CAST(f.fc_monto_transaccion AS BIGINT) >= 70000
      AND date(f.dt_fecha_pago) BETWEEN date '2025-10-01' AND date '2026-01-31'
),

-- =========================================================================
-- STEP 4: PROMEDIOS HISTÓRICOS MENSUALES DE PAGOS
-- =========================================================================
promedios_historicos_ps AS (
    SELECT 
        cod_persona,
        (CAST(SUM(CASE WHEN monto_pago >= 70000 THEN monto_pago ELSE 0 END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_monto_prom_ps,
        (CAST(COUNT(DISTINCT CASE WHEN monto_pago >= 70000 THEN cod_nro_transaccion END) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_trx_prom_ps
    FROM base_historica_pagos
    GROUP BY 1
),

-- =========================================================================
-- STEP 5: TRANSACCIONES DURANTE LA CAMPAÑA (MARZO A MAYO '26)
-- =========================================================================
transacciones_campana_ps AS (
    SELECT
        d.cod_persona,
        date_format(date(f.dt_fecha_pago), '%Y-%m') AS mes,
        CAST(f.fc_monto_transaccion AS BIGINT) AS monto_pago,
        f.cod_nro_transaccion
    FROM "awsdatacatalog"."ueno_common"."fact_ps_pago" f
    INNER JOIN "awsdatacatalog"."ueno_common"."dim_persona" d 
        ON d.cod_persona = f.cod_persona AND d.cod_tipo_persona = 'F'
    WHERE f.flag_par_reversado = false
      AND f.desc_movimiento <> 'SUSCRIP SONY ONE'
      AND CAST(f.fc_monto_transaccion AS BIGINT) >= 70000
      AND date(f.dt_fecha_pago) BETWEEN date '2026-03-01' AND date '2026-05-31'
),

-- =========================================================================
-- STEP 6: MÉTRICAS DE CAMPAÑA AGRUPADAS POR MES
-- =========================================================================
metricas_campana_mes_ps AS (
    SELECT 
        cod_persona,
        mes,
        COUNT(DISTINCT cod_nro_transaccion) AS tx_validas_ps,
        SUM(monto_pago) AS gasto_ps
    FROM transacciones_campana_ps
    GROUP BY 1, 2
),


universos_ganadores_ps AS (
    SELECT DISTINCT 
        m.cod_persona
    FROM metricas_campana_mes_ps m
    INNER JOIN seguimiento_diario smf ON m.cod_persona = smf.cod_persona
    WHERE smf.flag_pserv = 'true'
      AND m.tx_validas_ps >= CAST(smf.cant_pserv_txr_objetivo AS BIGINT)
),

-- =========================================================================
-- STEP 8: DETALLE INDIVIDUAL DE INCREMENTALIDAD DE GANADORES PS
-- =========================================================================
incremental_ganadores_ps AS (
    SELECT 
        m.mes,
        m.cod_persona,
        m.tx_validas_ps AS trx_actuales,
        m.gasto_ps AS gasto_actual,
        COALESCE(h.hist_trx_prom_ps, 0.0) AS hist_trx_promedio,
        COALESCE(h.hist_monto_prom_ps, 0.0) AS hist_gasto_promedio
    FROM metricas_campana_mes_ps m
    INNER JOIN universos_ganadores_ps ug ON m.cod_persona = ug.cod_persona
    -- Filtro de engagement para el mes analizado
    --INNER JOIN user_engagement_mensual b ON m.cod_persona = b.cod_persona AND m.mes = b.mes_engagement
    LEFT JOIN promedios_historicos_ps h ON m.cod_persona = h.cod_persona
)

-- =========================================================================
-- REPORTE FINAL: VALOR INCREMENTAL NETO GENERADO EN PAGO DE SERVICIOS
-- =========================================================================
SELECT 
    'PAGO DE SERVICIOS' AS tipo_desafio,
    mes,
    COUNT(DISTINCT cod_persona) AS total_ganadores_analizados,
    SUM(trx_actuales) AS total_trx_mes,
    -- Delta Directo de transacciones
    CAST(SUM(CAST(trx_actuales AS DOUBLE) - hist_trx_promedio) AS BIGINT) AS transacciones_incrementales,
    SUM(gasto_actual) AS facturacion_total_mes,
    -- Delta Directo de volumen en Guaraníes
    CAST(SUM(CAST(gasto_actual AS DOUBLE) - hist_gasto_promedio) AS BIGINT) AS facturacion_incremental_gs
FROM incremental_ganadores_ps
GROUP BY 1, 2
ORDER BY mes;


-----------------------------------------------------------------------------------------------------------
----cash in

-----------------------------------------------------------------------------------------------------------
WITH 
-- =========================================================================
-- STEP 1: CAPTURAMOS LA FOTO AL CIERRE FINAL DE LA CAMPAÑA
-- =========================================================================
seguimiento_metas_fijas AS (
    SELECT 
        cod_persona,
        flag_monto_cash,
        fc_obj_monto_cash_in
    FROM (
        SELECT 
            cast(cod_persona as bigint) as cod_persona,
            case when flag_monto_cash = 'true' then 'true' else 'false' end as flag_monto_cash,
            cast(fc_mont_cash_objetivo as bigint) as fc_obj_monto_cash_in,
            ROW_NUMBER() OVER (
                PARTITION BY cod_persona 
                ORDER BY partition_date DESC
            ) AS rn_ultimo_registro
        FROM "ueno_common"."stk_ben_desafio_mundialista_diario_v2"
        WHERE partition_date = '2026-06-01' -- Foto final real post-cierre
    )
    WHERE rn_ultimo_registro = 1
),

-- =========================================================================
-- STEP 2: METADATOS DE CUENTAS TITULARES Y COTIZACIONES (AUXILIARES REQUERIDOS)
-- =========================================================================
cuentas AS (
    SELECT distinct
        nro_cuenta AS cod_nro_cuenta, 
        cast(cod_persona as bigint) as cod_persona
    FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"
    WHERE relacion = 'P'
      AND partition_date = (SELECT max(partition_date) FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes")
),

cotizaciones_usd AS (
    SELECT
        dt_fecha,
        max_by(val_cotizacion, fec_modificacion) as val_cotizacion
    FROM (
        SELECT dt_fecha, val_cotizacion, cast(partition_date as timestamp) AS fec_modificacion
        FROM "awsdatacatalog"."ueno_common"."dim_cotizaciones_usd"
        WHERE cod_moneda = 'USD'
    ) GROUP BY dt_fecha
),

-- =========================================================================
-- STEP 3: LOGICA NATIVA DE EXTRACCIÓN DE TRANSFERENCIAS (CASH IN)
-- =========================================================================
transferencias_base AS (
    SELECT 
        date(s.fec_valor) as fecha_valor, 
        s.monto, 
        CASE WHEN s.cod_moneda = 'USD' THEN s.monto * CAST(cot.val_cotizacion AS decimal (18,2)) ELSE s.monto END AS fc_monto_lc, 
        cast(s.nro_cta_beneficiario as varchar) as nro_cta_beneficiario,
        cast(coalesce(s.cod_per_beneficiario, cast(c2.cod_persona as varchar)) as bigint) AS cod_persona_beneficiario,
        s.nro_referencia
    FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_snp_transferencias_v2_nrt" s 
    LEFT JOIN cuentas c2 ON c2.cod_nro_cuenta = s.nro_cta_beneficiario 
    LEFT JOIN cotizaciones_usd cot ON cot.dt_fecha = date(CAST(s.fec_valor AS timestamp)) 
    WHERE date(s.fec_valor) >= date('2025-10-01')
      AND s.cod_msj_swift IN (8,102,103,4)
      AND s.fec_recepcion IS NOT NULL -- Garantiza que sea CASH IN
      AND s.nro_doc_beneficiario <> s.nro_doc_solicitante -- flag_cuenta_propia = false
      AND s.situacion = 'L' AND s.estado = 'A'
      AND s.usu_insercion NOT IN ('APNWEPA')
),

-- =========================================================================
-- STEP 4: LOGICA NATIVA DE EXTRACCIÓN DE MOVIMIENTOS (DEPOSITOS EFECTIVO/CHQ)
-- =========================================================================
depositos_base AS (
    SELECT 
        cast(m.fec_insercion as date) as fecha_valor,
        CASE WHEN m.cod_moneda = 'USD' THEN m.monto * CAST(cot.val_cotizacion AS decimal (18,2)) ELSE m.monto END AS fc_monto_lc, 
        m.nro_cuenta,
        cast(c1.cod_persona as bigint) as cod_persona
    FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ge_movimientos_v2_nrt" m
    LEFT JOIN cuentas c1 ON c1.cod_nro_cuenta = m.nro_cuenta 
    LEFT JOIN cotizaciones_usd cot ON cot.dt_fecha = date(CAST(m.fec_valor AS timestamp)) 
    WHERE date(m.fec_insercion) >= date('2025-10-01')
      AND m.reversado = 'N'
      AND m.monto > 0
      AND (
            (m.cod_modulo = 4 AND m.cod_modalidad = 41) 
            OR (m.cod_modulo = 3 AND m.cod_modalidad NOT IN (33,36))
          )
      AND (
            (m.cod_tra_padre = 393 AND m.cod_transaccion = 613) OR 
            (m.cod_tra_padre = 351 AND m.cod_transaccion = 690) OR 
            (m.cod_tra_padre = 8535 AND m.cod_transaccion = 8515) OR 
            (m.cod_tra_padre = 8906 AND m.cod_transaccion = 9729) OR
            (m.cod_tra_padre = 352 AND m.cod_transaccion IN (632, 607, 610)) OR 
            m.cod_tra_padre = 565
          )
),

-- =========================================================================
-- STEP 5: COMPILACIÓN DEL HISTÓRICO TOTAL (OCT '25 A ENE '26)
-- =========================================================================
hist_trfs AS (
    SELECT date_format(fecha_valor, '%Y-%m') as mes, cod_persona_beneficiario as cod_persona, sum(fc_monto_lc) as monto, count(distinct nro_referencia) as trx FROM transferencias_base
    WHERE fecha_valor BETWEEN date '2025-10-01' AND date '2026-01-31' GROUP BY 1, 2
),
hist_deps AS (
    SELECT date_format(fecha_valor, '%Y-%m') as mes, cod_persona, sum(fc_monto_lc) as monto, count(1) as trx FROM depositos_base
    WHERE fecha_valor BETWEEN date '2025-10-01' AND date '2026-01-31' GROUP BY 1, 2
),
base_historica_cash_in AS (
    SELECT coalesce(t.mes, d.mes) as mes, coalesce(t.cod_persona, d.cod_persona) as cod_persona, (coalesce(t.monto, 0) + coalesce(d.monto, 0)) as monto_total, (coalesce(t.trx, 0) + coalesce(d.trx, 0)) as trx_total
    FROM hist_trfs t FULL OUTER JOIN hist_deps d ON t.cod_persona = d.cod_persona AND t.mes = d.mes
),
promedios_historicos_cash AS (
    SELECT 
        cod_persona,
        (CAST(SUM(monto_total) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_monto_prom_cash,
        (CAST(SUM(trx_total) AS DOUBLE) / COUNT(DISTINCT mes)) AS hist_trx_prom_cash
    FROM base_historica_cash_in
    GROUP BY 1
),

-- =========================================================================
-- STEP 6: COMPILACIÓN DURANTE LA CAMPAÑA MENSUALIZADA (MAR '26 A MAY '26)
-- =========================================================================
campana_trfs AS (
    SELECT date_format(fecha_valor, '%Y-%m') as mes, cod_persona_beneficiario as cod_persona, sum(fc_monto_lc) as monto, count(distinct nro_referencia) as trx FROM transferencias_base
    WHERE fecha_valor BETWEEN date '2026-03-01' AND date '2026-05-31' GROUP BY 1, 2
),
campana_deps AS (
    SELECT date_format(fecha_valor, '%Y-%m') as mes, cod_persona, sum(fc_monto_lc) as monto, count(1) as trx FROM depositos_base
    WHERE fecha_valor BETWEEN date '2026-03-01' AND date '2026-05-31' GROUP BY 1, 2
),
metricas_campana_mes_cash AS (
    SELECT 
        coalesce(t.mes, d.mes) as mes, 
        coalesce(t.cod_persona, d.cod_persona) as cod_persona, 
        (coalesce(t.monto, 0) + coalesce(d.monto, 0)) as monto_actual, 
        (coalesce(t.trx, 0) + coalesce(d.trx, 0)) as trx_actuales
    FROM campana_trfs t 
    FULL OUTER JOIN campana_deps d ON t.cod_persona = d.cod_persona AND t.mes = d.mes
),

-- =========================================================================
-- STEP 7: EL "CLUB DE GANADORES" DE CASH IN (METAS INDIVIDUALES EVALUADAS)
-- =========================================================================
universos_ganadores_cash AS (
    SELECT DISTINCT 
        m.cod_persona
    FROM metricas_campana_mes_cash m
    INNER JOIN seguimiento_metas_fijas smf ON m.cod_persona = smf.cod_persona
    WHERE smf.flag_monto_cash = 'true'
      AND m.monto_actual >= COALESCE(smf.fc_obj_monto_cash_in, 1200000) -- Si no tiene meta asignada, cae el default de ueno (1.2M Gs)
),

-- =========================================================================
-- STEP 8: DETALLE INDIVIDUAL DE INCREMENTALIDAD DE GANADORES CASH IN
-- =========================================================================
incremental_ganadores_cash AS (
    SELECT 
        m.mes,
        m.cod_persona,
        m.trx_actuales,
        m.monto_actual AS gasto_actual,
        COALESCE(h.hist_trx_prom_cash, 0.0) AS hist_trx_promedio,
        COALESCE(h.hist_monto_prom_cash, 0.0) AS hist_gasto_promedio
    FROM metricas_campana_mes_cash m
    INNER JOIN universos_ganadores_cash ug ON m.cod_persona = ug.cod_persona
    LEFT JOIN promedios_historicos_cash h ON m.cod_persona = h.cod_persona
)

-- =========================================================================
-- REPORTE FINAL: VALOR INCREMENTAL NETO GENERADO EN CASH IN
-- =========================================================================
SELECT 
    'CASH IN' AS tipo_desafio,
    mes,
    COUNT(DISTINCT cod_persona) AS total_ganadores_analizados,
    SUM(trx_actuales) AS total_trx_mes,
    CAST(SUM(CAST(trx_actuales AS DOUBLE) - hist_trx_promedio) AS BIGINT) AS transacciones_incrementales,
    SUM(gasto_actual) AS facturacion_total_mes,
    CAST(SUM(CAST(gasto_actual AS DOUBLE) - hist_gasto_promedio) AS BIGINT) AS facturacion_incremental_gs
FROM incremental_ganadores_cash
WHERE mes is not null
GROUP BY 1, 2
ORDER BY mes;