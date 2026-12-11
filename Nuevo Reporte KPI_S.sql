/*	 KPI'S DE Reintegro	
	Reintegros que fallaron	*/
WITH REINTEGRO AS (
    SELECT 
        DATE(DATE_TRUNC('MONTH', COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR), (f.ts_fecha_compra - INTERVAL '3' HOUR)))) AS dt_fecha,
        REGEXP_REPLACE(id_auto, '[^0-9]', '') AS id_auto,
        cod_transaccion,
        desc_tipo_fuente,
        CAST(fc_monto_reintegro_lc AS DECIMAL(38,4)) AS monto_reintegro
    FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro" F 
    WHERE DATE(ts_fecha_reintegro) >= DATE_ADD('month', -6, DATE_TRUNC('month', CURRENT_DATE))
      AND flag_reversado = FALSE
)
SELECT 
    DATE_TRUNC('MONTH', dt_fecha) AS PERIODO,
    SUM(CASE WHEN desc_tipo_fuente = 'REPROCESS' THEN 1 ELSE 0 END) AS REINTEGRO_REPROCESO,
    SUM(CASE WHEN desc_tipo_fuente = 'ORIGINAL' THEN 1 ELSE 0 END) AS REINTEGRO_AUTOMATICO,
    -- Protección contra división por cero y manejo de decimales
    ROUND(CAST(
        SUM(CASE WHEN desc_tipo_fuente = 'REPROCESS' THEN 1 ELSE 0 END) * 1.0 / 
        NULLIF(SUM(CASE WHEN desc_tipo_fuente = 'ORIGINAL' THEN 1 ELSE 0 END), 0) 
    AS DOUBLE),4) AS RATIO_REPROCESS
FROM REINTEGRO 
GROUP BY 1
ORDER BY 1;
	
--FALTA AGREGAR ALGUNAS LOS COMPARATIVOS PRIMERA APROXIMACION	
	
-----------------------------------------------------------	
	/*	 KPI'S DE Reintegro	
	Ratio de Conversion Reintegro User con Reintegro / USER Activos	*/
	
WITH CALENDARIO_CIERRE AS (
    -- Buscamos el último día de cada mes para tener la foto real de activos
    SELECT 
        DATE_TRUNC('MONTH', DATE(partition_date)) AS periodo,
        MAX(partition_date) AS ultima_foto_mes
    FROM ueno_common.stk_ben_balance_cliente
    WHERE DATE(partition_date) >= DATE_ADD('month', -7, CURRENT_DATE)
    GROUP BY 1
),
ACTIVOS_MENSUAL AS (
    -- Universo de clientes activos al cierre de cada mes
    SELECT 
        DATE_TRUNC('MONTH', DATE(A.partition_date)) AS periodo,
        COUNT(DISTINCT A.cod_persona) AS total_activos
    FROM ueno_common.stk_ben_balance_cliente A
    INNER JOIN CALENDARIO_CIERRE C ON A.partition_date = C.ultima_foto_mes
    GROUP BY 1
),
REINTEGRADOS_MENSUAL AS (
    -- Clientes únicos que recibieron beneficios en el mes
    SELECT 
        DATE_TRUNC('MONTH', DATE(ts_fecha_reintegro - INTERVAL '3' HOUR)) AS periodo,
        COUNT(DISTINCT cod_persona) AS total_reintegrados
    FROM ueno_common.fact_ben_reintegro
    WHERE flag_reversado = FALSE
      AND DATE(ts_fecha_reintegro - INTERVAL '3' HOUR) >= DATE_ADD('month', -7, CURRENT_DATE)
    GROUP BY 1
)
SELECT 
    A.periodo,
    A.total_activos AS CLIENTES_ACTIVOS,
    COALESCE(R.total_reintegrados, 0) AS CLIENTES_CON_REINTEGRO,
    -- Cálculo del KPI: Take-up Rate
    ROUND(
        CAST(COALESCE(R.total_reintegrados, 0) AS DOUBLE) / 
        NULLIF(CAST(A.total_activos AS DOUBLE), 0) * 100, 
    2) AS PORC_CONVERSION
FROM ACTIVOS_MENSUAL A
LEFT JOIN REINTEGRADOS_MENSUAL R ON A.periodo = R.periodo
WHERE A.periodo >= DATE_ADD('month', -6, DATE_TRUNC('month', CURRENT_DATE))
ORDER BY A.periodo DESC;
-----------------------------------------------------------------------------------------------------------
/*	 KPI'S DE Reintegro	
	 Reintegro En Dolares	*/
WITH COTIZACION AS (
    SELECT
        dt_fecha AS fecha,
        cod_moneda,
        val_cotizacion AS val_conversion
    FROM "AwsDataCatalog"."ueno_common"."dim_cotizaciones_usd"
    WHERE cod_moneda = 'USD'
),
REINTEGROS_DOLARES AS (
    SELECT 
        DATE_TRUNC('MONTH', DATE(f.ts_fecha_reintegro - INTERVAL '3' HOUR)) AS periodo,
        f.cod_persona,
        f.fc_monto_reintegro_lc, -- Monto en moneda local
        c.val_conversion AS tipo_cambio,
        -- Calculamos el monto en USD usando la cotización del día del reintegro
        CAST(f.fc_monto_reintegro_lc AS DOUBLE) / NULLIF(CAST(c.val_conversion AS DOUBLE), 0) AS monto_usd
    FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro" f
    LEFT JOIN COTIZACION c ON DATE(f.ts_fecha_reintegro - INTERVAL '3' HOUR) = c.fecha
    WHERE f.flag_reversado = FALSE
)
SELECT 
    periodo,
    COUNT(DISTINCT cod_persona) AS total_reintegrados,
    SUM(fc_monto_reintegro_lc) AS total_reintegro_gs,
    SUM(monto_usd) AS total_reintegro_usd,
    -- Ticket promedio de reintegro en USD
    SUM(monto_usd) / NULLIF(COUNT(DISTINCT cod_persona), 0) AS ticket_prom_reintegro_usd
FROM REINTEGROS_DOLARES
WHERE periodo >= DATE_ADD('month', -6, DATE_TRUNC('month', CURRENT_DATE))
GROUP BY 1
ORDER BY 1 DESC;

-----------------------------------------------------------------------------------------------
/*	 KPI'S DE Reintegro	
	 Reintegro En Dolares por Promocion	*/
WITH PROMOTION AS (
    SELECT 
        id_promocion,
        CASE 
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPETROPAR') THEN 'PETROPAR'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE') THEN 'BIGGIE EXPRESS'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(SUPERMERCADO|RETAIL|CADENA REAL)|(\bS6\b)') THEN 'SUPERMERCADOS'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALBIRROJA') THEN 'ALBIRROJA'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BARES|EVENTOS G5)') THEN 'BARES Y BOLICHES'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCLUB CERRO') THEN 'CLUB CERRO PORTEÑO'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCOMBUSTIBLE|COMBUSTIBLES') THEN 'COMBUSTIBLES'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bGASTRONOM[IÍ]A') THEN 'GASTRONOMIA'
            WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(SUPERMERCADO|RETAIL|CADENA REAL)|(\bS6\b)') THEN 'SUPERMERCADOS'
            WHEN UPPER(desc_nombre_promocion) LIKE ('%SUPERMER%') OR  UPPER(desc_nombre_promocion) LIKE ('%RETAIL%') OR  UPPER(desc_nombre_promocion) LIKE ('%S6%') OR  UPPER(desc_nombre_promocion) LIKE ('%CADENA REAL%') THEN 'SUPERMERCADOS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALEMANIA CELL') THEN 'ALEMANIA CELL'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%BARES%') OR  UPPER(desc_nombre_promocion) LIKE ('%EVENTOS G5%') THEN 'BARES Y BOLICHES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BIENESTAR|PELUQUERIA)') THEN 'BIENESTAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(DEPORTE|TRANSCHACO PADEL)') THEN 'DEPORTES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bDISTRITO') THEN 'DISTRITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(ENTRETENIMIENTO|ENTRADAS\s*-\s*PRE VENTA)') THEN 'ENTRETENIMIENTO'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%ENTRADAS - PRE VENTA') THEN 'ENTRETENIMIENTO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bFARMACIAS') THEN 'FARMACIAS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bGASTRONOM[IÍ]A') THEN 'GASTRONOMIA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bINTER(COLEGIAL|ESCOLAR)') THEN 'INTERCOLEGIAL'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%INTERCOLEGIAL%') OR  UPPER(desc_nombre_promocion) LIKE ('%INTERESCOLAR%') THEN 'INTERCOLEGIAL'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKOALA') THEN 'KOALA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'SUE(Ñ|N)OLAR') THEN 'SUEÑOLAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bHOTEL') THEN 'HOTELES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSAN BERNADINO') THEN 'SAN BERNADINO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPATIO GASTRON[OÓ]MICO') THEN 'PATIO GASTRONOMICO'  
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSTAY PY') THEN 'STAY PY'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'OFICINA & HOGAR|HOGAR Y OFICINA') THEN 'OFICINA & HOGAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bUELA\b') THEN 'UELA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPALMEAR') THEN 'FERIA PALMEAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV DÉBITO') THEN 'MUV DEBITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV') THEN 'MUV CREDITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKALUA') THEN 'KALUA'--SHAKIRA
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSHAKIRA') THEN 'SHAKIRA'--.
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPADEL') THEN 'DEPORTES'--
            ELSE UPPER(desc_nombre_promocion) 
        END AS BOLSA
    FROM "AwsDataCatalog"."ueno_common"."dim_ben_promocion"
    GROUP BY 1, 2 -- Agrupamos para tener IDs únicos por bolsa
),
COTIZACION AS (
    SELECT dt_fecha AS fecha, val_cotizacion AS val_conversion
    FROM "AwsDataCatalog"."ueno_common"."dim_cotizaciones_usd"
    WHERE cod_moneda = 'USD'
),
REINTEGROS_MAESTRA AS (
    SELECT 
        DATE_TRUNC('MONTH', DATE(f.ts_fecha_reintegro - INTERVAL '3' HOUR)) AS periodo,
        f.id_promocion,
        f.cod_persona,
        f.fc_monto_reintegro_lc,
        -- Conversión a USD usando la cotización del día
        CAST(f.fc_monto_reintegro_lc AS DOUBLE) / NULLIF(CAST(c.val_conversion AS DOUBLE), 0) AS monto_usd
    FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro" f
    LEFT JOIN COTIZACION c ON DATE(f.ts_fecha_reintegro - INTERVAL '3' HOUR) = c.fecha
    WHERE f.flag_reversado = FALSE
)
SELECT 
    R.periodo,
    P.BOLSA,
    COUNT(DISTINCT R.cod_persona) AS CLIENTES_UNICOS,
    COUNT(*) AS CANTIDAD_TRANSACCIONES,
    SUM(R.fc_monto_reintegro_lc) AS TOTAL_REINTEGRO_GS,
    SUM(R.monto_usd) AS TOTAL_REINTEGRO_USD,
    -- Ticket promedio de ahorro por cliente en USD
    SUM(R.monto_usd) / NULLIF(COUNT(DISTINCT R.cod_persona), 0) AS AHORRO_PROM_USD_X_CLIENTE
FROM REINTEGROS_MAESTRA R
INNER JOIN PROMOTION P ON R.id_promocion = P.id_promocion
WHERE R.periodo >= DATE_ADD('month', 0, DATE_TRUNC('month', CURRENT_DATE))
GROUP BY 1, 2
ORDER BY 1 DESC, TOTAL_REINTEGRO_USD DESC;
--------------------------------------------------------------------------------------------------------------
/*	 KPI'S DE Reintegro	
	 Reintegro En Dolares por Promocion	*/
WITH REINTEGROS_POR_COMERCIO AS (
    SELECT 
        f.id_comercio,
        SUM(CAST(f.fc_monto_reintegro_lc AS DECIMAL(38,2))) AS total_reintegro_gs,
        COUNT(DISTINCT f.cod_persona) AS cantidad_clientes
    FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro" f
    WHERE f.flag_reversado = FALSE
      -- Filtramos por el último mes completo o el actual para que el ranking tenga sentido
      AND f.ts_fecha_reintegro >= DATE_TRUNC('month', CURRENT_DATE) 
    GROUP BY 1
),
RANKING_COMERCIOS AS (
    SELECT 
        C.nombre_comercio,
        C.nombre_marca,
        R.total_reintegro_gs,
        R.cantidad_clientes,
        -- Generamos los dos rankings
        ROW_NUMBER() OVER (ORDER BY R.total_reintegro_gs DESC) as rank_alto,
        ROW_NUMBER() OVER (ORDER BY R.total_reintegro_gs ASC) as rank_bajo
    FROM REINTEGROS_POR_COMERCIO R
    INNER JOIN "ueno_common"."dim_ben_comercio" C ON R.id_comercio = C.id_comercio
)
SELECT 
    CASE 
        WHEN rank_alto <= 5 THEN 'TOP 5 (MAYOR REINTEGRO)'
        WHEN rank_bajo <= 5 THEN 'BOTTOM 5 (MENOR REINTEGRO)'
    END AS tipo_ranking,
    nombre_comercio,
    nombre_marca,
    total_reintegro_gs,
    cantidad_clientes
FROM RANKING_COMERCIOS
WHERE rank_alto <= 5 OR rank_bajo <= 5
ORDER BY total_reintegro_gs DESC;
-----------------------------------------------------------------

WITH REINTEGROS_MAESTRA AS (
    -- Pre-agrupamos reintegros para evitar duplicar el conteo de transacciones
    SELECT 
        DATE_TRUNC('month', DATE(COALESCE(ts_fecha_reintegro, ts_fecha_compra) - INTERVAL '3' HOUR)) AS periodo_mes,
        cod_transaccion,
        -- Usamos el substring exacto de tu query de referencia para el match de ID_AUTO
        SUBSTRING(id_auto, 4, 10) AS id_auto_match,
        desc_medio_pago
    FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro"
    WHERE flag_reversado = FALSE
      AND DATE(COALESCE(ts_fecha_reintegro, ts_fecha_compra) - INTERVAL '3' HOUR) >= DATE_ADD('month', -6, DATE_TRUNC('month', CURRENT_DATE))
    GROUP BY 1, 2, 3, 4
),
UNIVERSO_TRANSACCIONES AS (
    -- Aquí unificamos TC y TD como hace tu query de referencia
    SELECT 
        CAST(DATE_TRUNC('month', DATE(SUBSTRING(fec_operacion,1,10))) AS DATE) as periodo_mes,
        nro_comprobante,
        id_auto,
        -- Identificación de tipo de tarjeta según la lógica de referencia
        CASE WHEN nro_cuenta <> cta_externa THEN 'TD' ELSE 'TC' END AS tipo_tarjeta
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det"
    WHERE DATE(SUBSTRING(fec_operacion,1,10)) >= DATE_ADD('month', -6, DATE_TRUNC('month', CURRENT_DATE))
      AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO')
      AND nro_cuenta = cta_externa
      --AND procesado = 'S'
)
,CRUCE_FINAL AS (
    SELECT 
        T.periodo_mes,
        T.tipo_tarjeta,
        CASE 
            WHEN R_COMP.cod_transaccion IS NOT NULL THEN 1
            WHEN R_AUTO.id_auto_match IS NOT NULL THEN 1
            ELSE 0 
        END AS flag_reintegro
    FROM UNIVERSO_TRANSACCIONES T
    -- Match 1: Por comprobante
    LEFT JOIN REINTEGROS_MAESTRA R_COMP 
        ON T.nro_comprobante = R_COMP.cod_transaccion 
        --AND T.periodo_mes = R_COMP.periodo_mes
    -- Match 2: Por ID_AUTO (usando el formato de la query de referencia)
    LEFT JOIN REINTEGROS_MAESTRA R_AUTO 
        ON T.id_auto = R_AUTO.id_auto_match 
        --AND T.periodo_mes = R_AUTO.periodo_mes
)
SELECT 
    SUBSTRING(CAST(periodo_mes AS VARCHAR), 1, 7) AS dt_periodo,
    '12' AS cod_kpi,
    'RATIO PENETRACION REINTEGROS (TC)' AS desc_kpi,
    -- Ratio Total
    CAST(SUM(flag_reintegro) AS DOUBLE) / NULLIF(COUNT(*), 0) AS RATIO_TRX_REINTEGRO
FROM CRUCE_FINAL
GROUP BY 1, periodo_mes
ORDER BY periodo_mes DESC;

WITH NIVEL_CIERRE_MES AS (
    -- Obtenemos el nivel del cliente al último día de cada mes
    SELECT 
        
        DATE_TRUNC('month', DATE(partition_date)) AS periodo_mes,
        COD_PERSONA,
        CAST(cod_nivel AS bigint) AS NIVEL,
        ROW_NUMBER() OVER(
            PARTITION BY COD_PERSONA, DATE_TRUNC('month', DATE(partition_date)) 
            ORDER BY DATE(partition_date) DESC
        ) as rn
    FROM ueno_common.stk_ben_balance_cliente
    WHERE DATE(partition_date) BETWEEN DATE '2025-10-01' AND DATE '2026-02-28'
   -- and cod_persona =690695
),
KPI_AGREGADO_MES AS (
    SELECT 
        DATE_TRUNC('month', dt_fecha) AS periodo_mes,
        cod_persona,
        MAX(flag_ca_vigente)  AS tiene_ca,
        MAX(flag_cda_vigente) AS tiene_cda,
        MAX(flag_tc_vigente)  AS tiene_tc,
        MAX(flag_pre_vigente) AS tiene_prestamo,
        MAX(flag_ap_activo)   AS tiene_ahorro_prog,
        MAX(flag_tc_uso)      AS uso_tc
    FROM "ueno_common"."stk_kpi_cliente"
    WHERE dt_fecha BETWEEN DATE '2025-10-01' AND DATE '2026-02-28'
   -- and cod_persona =690695
    GROUP BY 1, 2
)
SELECT 
    K.periodo_mes,
    N.NIVEL,
    COUNT(DISTINCT K.cod_persona) AS total_clientes_nivel,
    
    -- Análisis de CDA
    SUM(K.tiene_cda) AS cant_cda,
    ROUND(CAST(SUM(K.tiene_cda) AS DOUBLE) / COUNT(*), 4)  AS pct_cda,
    
    -- Análisis de Tarjeta de Crédito
    SUM(K.tiene_tc) AS cant_tc,
    ROUND(CAST(SUM(K.tiene_tc) AS DOUBLE) / COUNT(*), 4)  AS pct_tc,
    
    -- Análisis de Préstamos
    SUM(K.tiene_prestamo) AS cant_pre,
    ROUND(CAST(SUM(K.tiene_prestamo) AS DOUBLE) / COUNT(*), 4)  AS pct_pre,
    
    -- Análisis de Ahorro Programado
    SUM(K.tiene_ahorro_prog) AS cant_ap,
    ROUND(CAST(SUM(K.tiene_ahorro_prog) AS DOUBLE) / COUNT(*), 4) AS pct_ap
FROM KPI_AGREGADO_MES K
INNER JOIN NIVEL_CIERRE_MES N 
    ON K.cod_persona = N.cod_persona 
    AND K.periodo_mes = N.periodo_mes
WHERE N.rn = 1 -- Solo el nivel al cierre del mes
GROUP BY 1, 2
ORDER BY 1 DESC, 2 ASC;

-------------------------------------------------------------------------------

WITH NIVEL_CIERRE_MES AS (
    -- Determinamos el nivel del cliente al último día de cada mes
    SELECT 
        DATE_TRUNC('month', DATE(partition_date)) AS periodo_mes,
        COD_PERSONA,
        CAST(cod_nivel AS bigint) AS NIVEL,
        ROW_NUMBER() OVER(
            PARTITION BY COD_PERSONA, DATE_TRUNC('month', DATE(partition_date)) 
            ORDER BY DATE(partition_date) DESC
        ) as rn
    FROM ueno_common.stk_ben_balance_cliente
    -- Ajustamos el rango según tu necesidad de análisis
    WHERE DATE(partition_date) BETWEEN DATE '2025-10-01' AND DATE '2026-02-28'
)
SELECT 
    periodo_mes,
    NIVEL,
    COUNT(DISTINCT COD_PERSONA) AS cantidad_clientes,
    -- Calculamos el % de participación de cada nivel sobre el total del mes
    ROUND(
        CAST(COUNT(DISTINCT COD_PERSONA) AS DOUBLE) / 
        SUM(COUNT(DISTINCT COD_PERSONA)) OVER(PARTITION BY periodo_mes), 
    4) AS porcentaje_participacion
FROM NIVEL_CIERRE_MES
WHERE rn = 1 -- Filtro para quedarnos solo con la foto de fin de mes
GROUP BY 1, 2
ORDER BY 1 DESC, 2 ASC