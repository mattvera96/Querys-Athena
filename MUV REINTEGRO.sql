WITH
REINTEGRO_BASE AS (
 SELECT 
        -- Granularidad diaria
        DATE(COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                      (f.ts_fecha_compra     - INTERVAL '3' HOUR ))) AS periodo,
        DATE(DATE_TRUNC('MONTH',COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra  - INTERVAL '3' HOUR )) ) )  periodo_mes ,               
        COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                 (f.ts_fecha_compra     - INTERVAL '3' HOUR )) AS ts_fecha_reintegro,
        f.ts_fecha_compra,
        f.id_operacion,
        f.cod_transaccion,
        f.id_auto,
        f.cod_persona,
        case when f.desc_medio_pago is null then SUBSTRING(f.id_operacion, 1, 2) else f.desc_medio_pago end as desc_medio_pago,
        f.cod_comercio,
        f.cod_nivel_loyalty,
        CAST(f.fc_monto_reintegro_lc AS BIGINT) AS fc_monto_reintegro_lc,
        CASE 
            WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc 
                 THEN f.cod_persona  
            ELSE NULL 
        END AS cliente_llego_a_tope,
        CASE 
            WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc 
                 THEN COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                               (f.ts_fecha_compra     - INTERVAL '3' HOUR )) 
            ELSE NULL 
        END AS fecha_tope_reintegro,
        f.desc_tipo_fuente
 FROM ueno_common.fact_ben_reintegro f
 WHERE 1=1
   AND (UPPER(desc_categoria_promocion) LIKE ('%MUV%') OR  TRY_CAST(trim(cod_comercio) AS BIGINT) IN  (6757017,7305667,900000009000137) )
   
   AND COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                (f.ts_fecha_compra     - INTERVAL '3' HOUR ))  >= DATE '2024-01-01'
   AND DATE(partition_date) >= DATE '2024-01-01'
   AND flag_reversado = false
   AND desc_tipo_fuente NOT IN ('MIGRATION') 
   
),
IDS_REINTEGRO AS (
    SELECT DISTINCT cod_transaccion
    FROM REINTEGRO_BASE
     WHERE cod_transaccion IS NOT NULL AND desc_medio_pago='TC'
     
),
IDS_REINTEGRO_AUTO_ID AS (
     SELECT 
        DISTINCT id_auto
     FROM REINTEGRO_BASE
     WHERE cod_transaccion IS NULL AND desc_medio_pago='TC'
),
IDS_REINTEGRO_DEBITO AS (
    SELECT nro_transaccion -- ESTE PARA TRANSACCIONAL CON request_id 
           ,nro_documento   -- Y ESTE ES EL COD_TRANSACCION EN FACT_BEN_REINTEGRO 
           ,'TD' AS tipo_tarjeta
    FROM ueno_staging.ueno_bankitti_cv_log_glo_pro D
    INNER JOIN REINTEGRO_BASE R ON  D.nro_documento =R.COD_TRANSACCION AND R.desc_medio_pago IN ('TC','TD')
    WHERE 1=1 
          AND respuesta = 'approved'
),
NIVEL_MAX AS (
    SELECT periodo,
           cod_persona,
           MAX(CAST(cod_nivel_loyalty AS INT)) AS nivel
    FROM REINTEGRO_BASE 
    WHERE desc_medio_pago IN ('TC','TD')
    GROUP BY 1,2
),        
REINTEGRO_FINAL AS (
    SELECT r.periodo,
           ts_fecha_reintegro,
           ts_fecha_compra,
           id_operacion,
           cod_transaccion,
           r.cod_persona,
           desc_medio_pago,
           cod_comercio,
           cod_nivel_loyalty,
           nivel,
           fc_monto_reintegro_lc,
           cliente_llego_a_tope,
           fecha_tope_reintegro,
           desc_tipo_fuente,
           -- ahora calculan por día
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY R.periodo_mes, R.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_mes,
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY EXTRACT(WEEK FROM r.periodo), R.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_week,
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY R.periodo_mes, desc_medio_pago, R.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_mes_medio_pago,
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY R.periodo_mes, cliente_llego_a_tope ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS cliente_llego_a_tope_total,
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY R.periodo_mes , R.cod_persona, nivel ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_mes_nivel,
           CASE WHEN (ROW_NUMBER() OVER(PARTITION BY R.periodo_mes, cliente_llego_a_tope, nivel ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END AS cliente_llego_a_tope_por_nivel,
           '1-MUV' AS brand,
           'REINTEGRO' AS tipo_mov
    FROM REINTEGRO_BASE r
    LEFT JOIN NIVEL_MAX n 
           ON r.periodo = n.periodo 
          AND r.cod_persona = n.cod_persona
          AND desc_medio_pago IN ('TC','TD')
),
TRX_TC AS (
    SELECT
        DATE(SUBSTRING(fec_operacion,1,10)) AS periodo,
        CAST(DATE_TRUNC('month', DATE(SUBSTRING(fec_operacion,1,10))) AS DATE) as periodo_mes,
        EXTRACT(WEEK FROM DATE(SUBSTRING(fec_operacion,1,10))) AS numero_semana,
        DATE(SUBSTRING(fec_operacion,1,10)) AS date_dt,
        nro_comprobante,
        request_id,
        cod_comercio AS commerce_code,
        nom_comercio AS commerce_name,
        cod_autorizacion,
        CAST(SPLIT(a.imp_mon_movimiento, ',')[1] AS INT) AS fc_monto_transaccion_lc,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END AS nro_cuenta,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'TD' ELSE 'TC' END AS tipo_tarjeta,
        cod_ica_adquiriente,
        mcc, 
        c.cod_persona,
        CASE 
            WHEN UPPER(nom_comercio) LIKE '%MUV%' THEN  '1-MUV'
            WHEN UPPER(nom_comercio) LIKE '%UBER%' THEN '2-UBER'
            WHEN UPPER(nom_comercio) LIKE '%BOLT%' THEN '3-BOLT'
            ELSE nom_comercio 
        END AS brand,
      CASE WHEN (UPPER(nom_comercio) LIKE '%MUV%')  THEN 1  ELSE 0  END AS es_muv,
      CASE WHEN (UPPER(nom_comercio) LIKE '%UBER%') THEN 1  ELSE 0  END AS es_uber,
      CASE WHEN (UPPER(nom_comercio) LIKE '%BOLT%') THEN 1  ELSE 0  END AS es_bolt,
      'TRANSACCION' AS tipo_mov,
      CASE WHEN r.cod_transaccion IS NOT NULL OR ra.id_auto IS NOT NULL OR rd.nro_transaccion IS NOT NULL THEN 'Con Reintegro' ELSE 'Sin Reintegro' END AS flag_tuvo_reintegro
    
    FROM ueno_staging.ueno_tarjetas_ah_con_dia_det a
   LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END = c.nro_cuenta 
        AND DATE(c.partition_date)=DATE (CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    LEFT JOIN IDS_REINTEGRO r ON a.nro_comprobante = r.cod_transaccion AND CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'TD' ELSE 'TC' END ='TC'
    LEFT JOIN IDS_REINTEGRO_AUTO_ID ra ON a.id_auto = SUBSTRING(ra.id_auto, 4, 10)  AND CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'TD' ELSE 'TC' END ='TC'
    LEFT JOIN IDS_REINTEGRO_DEBITO RD ON a.request_id=RD.nro_transaccion and CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'TD' ELSE 'TC' END=RD.tipo_tarjeta
    WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN DATE '2024-08-01' AND current_date 
      --AND cod_ica_adquiriente IN ('34038', '1863')
      AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO')
      AND (--UPPER(nom_comercio) LIKE '%MUV%'  OR 
           REGEXP_LIKE(nom_comercio, '(?i)^MUV($|[ \\-_/])') OR
           UPPER(nom_comercio) LIKE '%UBER%' OR 
           TRY_CAST(trim(cod_comercio) AS BIGINT) IN  (6757017,7305667,900000009000137) OR
           UPPER(nom_comercio) LIKE '%BOLT%')
      --AND a.nro_cuenta = a.cta_externa
      AND mcc IN ('5964','4121','7399','5399')
),
TRX_TC_FINAL as (
     SELECT T.*,
             CASE WHEN (ROW_NUMBER() OVER(PARTITION BY T.periodo_mes,T.cod_persona ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_mes,
             CASE WHEN (ROW_NUMBER() OVER(PARTITION BY T.numero_semana,T.cod_persona ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_week,
             CASE WHEN (ROW_NUMBER() OVER(PARTITION BY T.periodo_mes,brand,T.cod_persona ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_mes_brand,
             CASE WHEN (ROW_NUMBER() OVER(PARTITION BY T.numero_semana,brand,T.cod_persona ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END AS clientes_compradores_week_brand,
             CASE WHEN MAX(T.es_muv) OVER (PARTITION BY T.cod_persona) = 1 AND 
                       MAX(T.es_uber)OVER (PARTITION BY T.cod_persona) = 0 AND
                       MAX(T.es_bolt)OVER (PARTITION BY T.cod_persona) = 0
                     THEN 'cliente_solo_muv'
                  WHEN MAX(T.es_muv) OVER (PARTITION BY T.cod_persona) = 0 AND 
                       MAX(T.es_uber)OVER (PARTITION BY T.cod_persona) = 1 AND
                       MAX(T.es_bolt)OVER (PARTITION BY T.cod_persona) = 0
                     THEN 'cliente_solo_uber'
                  WHEN MAX(T.es_muv) OVER (PARTITION BY T.cod_persona) = 0 AND 
                       MAX(T.es_uber)OVER (PARTITION BY T.cod_persona) = 0 AND
                       MAX(T.es_bolt)OVER (PARTITION BY T.cod_persona) = 1
                     THEN 'cliente_solo_bolt'         
                  WHEN MAX(T.es_muv) OVER (PARTITION BY T.cod_persona) = 1 AND 
                       MAX(T.es_uber)OVER (PARTITION BY T.cod_persona) = 1 AND
                       MAX(T.es_bolt)OVER (PARTITION BY T.cod_persona) = 1
                     THEN 'cliente_multi_plat'     
                  
            END AS etiqueta_cliente
     FROM TRX_TC T
     
 


),
CLIENTES_TOPE AS (
    SELECT 
         DATE_TRUNC('MONTH', r.periodo) as periodo,
        r.cod_persona,
        r.desc_medio_pago,
        MIN(r.fecha_tope_reintegro) AS fecha_tope,
        MAX(CASE WHEN t.date_dt > r.fecha_tope_reintegro THEN 1 ELSE 0 END) AS sigue_comprando,
        MAX(CASE WHEN t.date_dt > r.fecha_tope_reintegro AND t.brand='1-MUV' THEN 1 ELSE 0 END) AS usa_muv_post,
        MAX(CASE WHEN t.date_dt > r.fecha_tope_reintegro AND t.brand='2-UBER' THEN 1 ELSE 0 END) AS usa_uber_post,
		MAX(CASE WHEN t.date_dt > r.fecha_tope_reintegro AND t.brand='3-BOLT' THEN 1 ELSE 0 END) AS usa_bolt_post
    FROM REINTEGRO_BASE r
    LEFT JOIN TRX_TC t
           ON r.cod_persona = t.cod_persona
          AND DATE_TRUNC('MONTH', t.periodo) = DATE_TRUNC('MONTH', r.periodo) 
    WHERE r.cliente_llego_a_tope IS NOT NULL
    GROUP BY 1,2,3
),
ANALISIS_POST_TOPE AS (
      SELECT
       DATE_TRUNC('MONTH', periodo) AS periodo_mes,
       desc_medio_pago, 
       COUNT(DISTINCT cod_persona) AS total_clientes_que_llegaron_al_tope,
        
        -- NUEVA SEGMENTACION DE CLIENTES POST-TOPE
        COUNT(DISTINCT CASE WHEN usa_muv_post = 1 AND usa_uber_post = 0 and usa_bolt_post = 0 THEN cod_persona END) AS seg_leal_a_muv,
        COUNT(DISTINCT CASE WHEN usa_muv_post = 0 AND (usa_uber_post = 1 or usa_bolt_post = 1 )THEN cod_persona END) AS seg_migro_a_compe,
        COUNT(DISTINCT CASE WHEN usa_muv_post = 1 AND (usa_uber_post = 1 or usa_bolt_post = 1 )THEN cod_persona END) AS seg_hibrido_post_tope,
        COUNT(DISTINCT CASE WHEN sigue_comprando = 0 THEN cod_persona END) AS seg_inactivo_post_tope
     FROM CLIENTES_TOPE
     GROUP BY 1,2
),
DATOS_COMBINADOS AS (
    SELECT
        periodo,
        EXTRACT(WEEK FROM periodo) AS numero_semana,  -- < para filtro de week
        ts_fecha_reintegro,
        cod_persona,
        id_operacion,
        nivel,
        cod_nivel_loyalty,
        desc_medio_pago,
        fc_monto_reintegro_lc,
        0 AS fc_monto_transaccion_lc,
        clientes_compradores_mes,
        clientes_compradores_week,
        clientes_compradores_mes_medio_pago,
        0 as clientes_compradores_mes_brand,
        0 as clientes_compradores_week_brand,
        cliente_llego_a_tope_total,
        clientes_compradores_mes_nivel,
        cliente_llego_a_tope_por_nivel,
        brand,
        tipo_mov,
        null as flag_tuvo_reintegro,
        null as etiqueta_cliente
    FROM REINTEGRO_FINAL
    UNION ALL
    SELECT
        periodo,
        numero_semana,  -- < para filtro de week
        date_dt,
        cod_persona,
        nro_comprobante,
        NULL AS nivel,
        NULL as cod_nivel_loyalty,
        tipo_tarjeta AS desc_medio_pago,
        0 AS fc_monto_reintegro_lc,
        fc_monto_transaccion_lc,
        clientes_compradores_mes AS clientes_compradores_mes,
        clientes_compradores_week as clientes_compradores_week,
        0 AS clientes_compradores_mes_medio_pago,
        clientes_compradores_mes_brand as clientes_compradores_mes_brand,
        clientes_compradores_week_brand as clientes_compradores_week_brand,
        0 AS cliente_llego_a_tope_total,
        0 AS clientes_compradores_mes_nivel,
        0 AS cliente_llego_a_tope_por_nivel,
        brand,
        tipo_mov,
        flag_tuvo_reintegro,
        etiqueta_cliente
    FROM TRX_TC_FINAL
),       
RESULTADO AS (
    SELECT
         periodo,
         numero_semana,
         nivel,
         cod_nivel_loyalty,
         brand,
         tipo_mov,
         flag_tuvo_reintegro,
         etiqueta_cliente,
         desc_medio_pago,
         SUM(clientes_compradores_mes) AS clientes_compradores_all,
         SUM(CASE WHEN tipo_mov = 'REINTEGRO' then clientes_compradores_mes else 0 end)as clientes_compradores_mes,
         SUM(CASE WHEN tipo_mov = 'REINTEGRO' then clientes_compradores_week else 0 end)as clientes_compradores_week,
         SUM(clientes_compradores_mes_medio_pago) AS clientes_compradores_mes_medio_pago,
         SUM(fc_monto_reintegro_lc) AS fc_monto_reintegro_lc,
         COUNT(DISTINCT CASE WHEN tipo_mov = 'REINTEGRO' THEN id_operacion END) AS transaccion_reintegro,
         COUNT(DISTINCT id_operacion) AS transaccion_ALL,
         SUM(clientes_compradores_mes_nivel) AS clientes_compradores_mes_nivel,
         SUM(cliente_llego_a_tope_total) AS cliente_llego_a_tope_total,
         SUM(cliente_llego_a_tope_por_nivel) AS cliente_llego_a_tope_por_nivel,
         SUM(fc_monto_transaccion_lc) AS venta,
         SUM(CASE WHEN tipo_mov = 'TRANSACCION' then clientes_compradores_mes else 0 end) as clientes,
         SUM(CASE WHEN tipo_mov = 'TRANSACCION' then clientes_compradores_week else 0 end) as clientes_week,
         SUM(clientes_compradores_mes_brand) AS clientes_compradores_mes_brand,
         SUM(clientes_compradores_week_brand) AS clientes_compradores_week_brand,
         COUNT(DISTINCT CASE WHEN tipo_mov = 'TRANSACCION' THEN id_operacion END) AS trx,
         TRY(SUM(fc_monto_transaccion_lc) / COUNT(DISTINCT CASE WHEN tipo_mov = 'TRANSACCION' THEN id_operacion END)) AS tkt_prom,
         TRY(SUM(fc_monto_transaccion_lc) / COUNT(DISTINCT CASE WHEN tipo_mov = 'TRANSACCION' THEN cod_persona END)) AS expending
    FROM DATOS_COMBINADOS
    GROUP BY 1,2,3,4,5,6,7,8,9
)
SELECT
    r.*,
    COALESCE(a.total_clientes_que_llegaron_al_tope, 0) AS total_clientes_que_llegaron_al_tope,
    COALESCE(a.seg_leal_a_muv, 0) AS seg_leal_a_muv,
    COALESCE(a.seg_migro_a_compe, 0) AS seg_migro_a_compe,
    COALESCE(a.seg_hibrido_post_tope, 0) AS seg_hibrido_post_tope,
    COALESCE(a.seg_inactivo_post_tope, 0) AS seg_inactivo_post_tope
FROM RESULTADO r
LEFT JOIN ANALISIS_POST_TOPE a
    ON DATE_TRUNC('MONTH', r.periodo) = a.periodo_mes
    AND r.desc_medio_pago = a.desc_medio_pago and tipo_mov='TRANSACCION'
ORDER BY r.periodo, r.nivel, r.brand, r.tipo_mov