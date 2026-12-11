WITH
REINTEGRO_BASE AS (
    -- Tu CTE 'REINTEGRO_BASE' original va aquí (sin cambios)
 SELECT 
      
        DATE(COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                      (f.ts_fecha_compra     - INTERVAL '3' HOUR ))) AS periodo,
        DATE(DATE_TRUNC('MONTH',COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra  - INTERVAL '3' HOUR )) ) )  periodo_mes ,               
        COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                 (f.ts_fecha_compra     - INTERVAL '3' HOUR )) AS ts_fecha_reintegro,
        f.ts_fecha_compra,
        f.id_operacion,
        f.cod_transaccion,
        f.cod_persona,
        f.desc_medio_pago,
        f.cod_comercio,
        f.cod_nivel_loyalty,
        f.desc_categoria_promocion,
        CAST(f.fc_monto_reintegro_lc AS BIGINT) AS fc_monto_reintegro_lc,
        CASE 
            WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc 
                 THEN f.cod_persona  
            ELSE NULL 
        END AS cliente_llego_a_tope,
        CASE 
            WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc 
                 THEN COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                               (f.ts_fecha_compra     - INTERVAL '3' HOUR )) 
            ELSE NULL 
        END AS fecha_tope_reintegro,
        f.desc_tipo_fuente,
        CASE WHEN desc_tipo_fuente NOT IN ('ORIGINAL','REPROCESS') THEN 'CAMPAÑAS'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%UELA%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%EXPO%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%MONCHIS%') THEN 'GV' 
            WHEN UPPER(desc_categoria_promocion) LIKE ('%CONTO%') THEN 'GV'
nbsp;           WHEN UPPER(desc_categoria_promocion) LIKE ('%PUKA%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%PAGOPAR%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%MUV%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%BARES%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%ALBIRROJA%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%PREVENTA%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%HENDYLA%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%ENTRETENIMIENTO%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%BAR NACIONAL%') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%G5%') THEN 'GV'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('STAY PY','STAY PY!') THEN 'GV'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%PETROPAR%') THEN 'PETROPAR'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%PROMO ACUM%') THEN 'CAMPAÑAS'
            WHEN UPPER(desc_categoria_promocion) LIKE ('%CINES%') THEN 'CAMPAÑAS'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%PETROP%') THEN 'PETROPAR'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%RETAIL%') OR  UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%S6%') THEN 'SUPERMERCADO'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%BIGG%') THEN 'BIGGIE'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%COMBUST%') THEN 'COMBUSTIBLE'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%DISTRITO%') THEN 'OTROS'
            WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%KOALA%') THEN 'OTROS'
            WHEN (UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%HOGAR%') AND  UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%OFICINA%'))THEN 'TIENDAS'
            WHEN (UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%COMBO ALBIRROJA%') or  UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%COMBO UENO ALBIRROJA%') or  UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%COMBO NAVIDEÑO UENO - ALBIRROJA%') ) THEN 'OTROS'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE ('%ALEMANIA CELL%') THEN 'TIENDAS'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('GASTRONOMIA','GASTRONOMÍA') THEN 'GASTRONOMIA' 
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('MESA SAN BERNARDINO','MESAS SAN BERNARDINO') THEN 'OTROS' 
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('SPA & PELUQUERÍAS','SPA & PELUQUERIAS','PELUQUERÍA & SPA','BIENESTAR') THEN 'OTROS'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE   ('%SUPERMERCAD%') THEN 'SUPERMERCADO'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE   ('%RETAIL%') THEN 'SUPERMERCADO'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) LIKE   ('%CADENA REAL%') THEN 'SUPERMERCADO'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('DEPORTE','DEPORTES') THEN 'OTROS' 
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('ANUALIDAD CLUB CERRO PORTEÑO','ANUALIDAD CLUBES','ANUALIDAD DE CERRO PORTEÑO') THEN 'OTROS'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('BARES & BOLICHES','BARES & BOLICHES DE G5') THEN 'BARES & BOLICHES'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('PATIO GASTRONÓMICO - MG','PATIO GASTRONÓMICO - MULTIPLAZA','PATIO GASTRONÓMICO TRUENO Y DEI V') THEN 'OTROS'
             WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('PEAJE','PEAJES') THEN 'OTROS'
    t      WHEN UPPER(LTRIM(RTRIM(desc_categoria_promocion))) IN   ('TIENDA','TIENDAS') THEN 'TIENDAS'
             ELSE 'BOLSAS'  END EMPRESA 
 FROM ueno_common.fact_ben_reintegro f
 WHERE 1=1
   AND COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),
                (f.ts_fecha_compra     - INTERVAL '3' HOUR ))  >= DATE '2025-06-01'
   AND DATE(partition_date) >= DATE '2025-06-01'
   AND flag_reversado = false
),
IDS_REINTEGRO AS (
    -- Tu CTE 'IDS_REINTEGRO' original va aquí (sin cambios)
    SELECT DISTINCT cod_transaccion,desc_categoria_promocion,EMPRESA
    FROM REINTEGRO_BASE
),
IDS_COMERCIO AS (
    -- Tu CTE 'IDS_COMERCIO' original va aquí (sin cambios)
    SELECT DISTINCT cod_comercio,EMPRESA
    FROM REINTEGRO_BASE WHERE 1=1
    AND desc_tipo_fuente  IN ('ORIGINAL','REPROCESS')
),

-- --------------------------------------------------------------------
-- INICIO DE LA MODIFICACIÓN
-- --------------------------------------------------------------------

-- NUEVO: 1. Pre-filtramos la tabla de transacciones una sola vez.
-- Esto es más eficiente que escanearla dos veces (una para el cálculo, otra para los datos).
BASE_TRANSACCIONES AS (
    SELECT 
        fec_operacion,
        DATE(SUBSTRING(fec_operacion,1,10)) AS periodo_dia,
        nro_comprobante,
        cod_comercio,
        nom_comercio,
        cod_autorizacion,
        imp_mon_movimiento,
        nro_cuenta,
        cta_externa,
        cod_ica_adquiriente,
        mcc
    FROM ueno_staging.ueno_tarjetas_ah_con_dia_det
    WHERE 
        -- Usamos los mismos filtros que tenías en tu 'FINAL'
        DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN DATE '2025-06-01' AND current_date  
        AND cod_ica_adquiriente IN ('34038', '1863','19696')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO')
),

-- NUEVO: 2. Calculamos las fechas de corte usando la base pre-filtrada.
-- Este CTE devolverá una sola fila con las dos fechas que necesitas.
CALCULO_FECHAS AS (
    WITH
    -- 2a. Contamos transacciones por día
    DAILY_COUNTS AS (
        SELECT
            periodo_dia,
            COUNT(*) AS num_transacciones
        FROM BASE_TRANSACCIONES
        GROUP BY 1
    ),
    
    -- 2b. Calculamos el promedio de un período estable (ej. de 3 a 30 días atrás)
    STABLE_AVG AS (
        SELECT
            AVG(num_transacciones) AS avg_diario
        FROM DAILY_COUNTS
        WHERE periodo_dia BETWEEN (current_date - INTERVAL '30' DAY) 
                            AND (current_date - INTERVAL '3' DAY) -- Asumimos 3 días de lag para un promedio estable
    ),
    
    -- 2c. Encontramos la última fecha reciente que SÍ parece completa
    LAST_COMPLETE_DAY AS (
        SELECT
            MAX(dc.periodo_dia) AS fecha_completa
        FROM DAILY_COUNTS dc
        CROSS JOIN STABLE_AVG sa
        WHERE
            -- Comparamos días recientes
            dc.periodo_dia > (current_date - INTERVAL '7' DAY) -- Revisamos la última semana
            AND dc.periodo_dia <= (current_date - INTERVAL '2' DAY) -- No puede ser ayer ni hoy
            -- Un día se considera "completo" si tiene al menos el 90% del promedio estable
            AND dc.num_transacciones >= (sa.avg_diario * 0.90) -- Umbral del 90% (puedes ajustar esto)
    )
    -- 2d. Seleccionamos la fecha completa y la fecha máxima (fecha_hasta)
    SELECT 
        -- Si la lógica de arriba no encuentra nada (ej. datos muy volátiles), 
        -- usamos un fallback seguro de 3 días (basado en tus 48hs de lag).
        COALESCE(
            (SELECT fecha_completa FROM LAST_COMPLETE_DAY), 
            (current_date - INTERVAL '3' DAY) 
        ) AS fecha_datos_completos,
        
        -- Esta es la fecha máxima de transacción en los datos
        (SELECT MAX(periodo_dia) FROM DAILY_COUNTS) AS fecha_hasta
),

-- MODIFICADO: 3. Tu CTE 'FINAL', ahora usando 'BASE_TRANSACCIONES'
FINAL AS (
SELECT
        a.periodo_dia AS periodo,
        CAST(DATE_TRUNC('month', a.periodo_dia) AS DATE) as periodo_mes,
        a.fec_operacion,
        a.nro_comprobante,
        a.cod_comercio AS commerce_code,
        a.nom_comercio AS commerce_name,
        a.cod_autorizacion,
        CAST(SPLIT(a.imp_mon_movimiento, ',')[1] AS INT) AS fc_monto_transaccion_lc,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END AS nro_cuenta,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'TD' ELSE 'TC' END AS tipo_tarjeta,
        a.cod_ica_adquiriente,
        a.mcc, 
        c.cod_persona,
        CASE WHEN r.cod_transaccion IS NOT NULL THEN 'Con Reintegro' ELSE 'Sin Reintegro' END AS flag_tuvo_reintegro ,
        CASE WHEN r.cod_transaccion IS NOT NULL THEN 1 ELSE 0 END AS flag_tuvo_reintegro_INT ,
        COALESCE(r.EMPRESA,d.EMPRESA,'Sin Reintegro') AS EMPRESA,
        CASE
            WHEN SUM(CASE WHEN r.cod_transaccion IS NOT NULL THEN 1 ELSE 0 END) OVER (PARTITION BY c.cod_persona) > 0 THEN 0
            ELSE 1
        END AS flag_nunca_tuvo_reintegro 
       
    FROM BASE_TRANSACCIONES a -- <-- Cambio clave: usamos la base pre-filtrada
    LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END = c.nro_cuenta 
        AND DATE(c.partition_date)=DATE (CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    
    LEFT JOIN IDS_REINTEGRO r ON a.nro_comprobante = r.cod_transaccion 
    LEFT JOIN IDS_COMERCIO d ON  TRY_CAST(a.cod_comercio AS BIGINT) = TRY_CAST(d.cod_comercio AS BIGINT )
    -- Ya no necesitamos los filtros de fecha/ica/movimiento aquí, porque se aplicaron en 'BASE_TRANSACCIONES'
)

-- --------------------------------------------------------------------
-- FIN DE LA MODIFICACIÓN
-- --------------------------------------------------------------------

-- MODIFICADO: 4. Select final
-- Hacemos un CROSS JOIN para añadir las dos columnas de fecha a cada fila de transacción.
SELECT
    f.*, -- Todas las columnas de tu CTE 'FINAL'
    cf.fecha_hasta,
    cf.fecha_datos_completos
FROM FINAL f
CROSS JOIN CALCULO_FECHAS cf -- cf solo tiene 1 fila, así que esto es muy eficiente.