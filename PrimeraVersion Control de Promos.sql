WITH TRX_TC AS (
    SELECT 
        *,
        -- Cerebro de la automatización: Etiquetamos cada fila según la fecha actual.
        CASE
            -- 1. PERIODO PROMO: Desde el inicio de la promo hasta HOY.
            WHEN DATE(SUBSTRING(fecha_total, 1, 10)) BETWEEN DATE '2025-08-16' AND LEAST(CURRENT_DATE, DATE '2025-09-30')
            THEN '1. Periodo Promo'

            -- 2. PERIODO COMPARABLE: Mismos días transcurridos, pero justo antes de la promo.
            -- La fecha de inicio se calcula restando los días que ya pasaron de la promo.
            WHEN DATE(SUBSTRING(fecha_total, 1, 10)) 
                BETWEEN (DATE '2025-08-16' - (date_diff('day', DATE '2025-08-16', LEAST(CURRENT_DATE, DATE '2025-09-30')) + 1) * INTERVAL '1' DAY)
                AND (DATE '2025-08-16' - INTERVAL '1' DAY)
            THEN '2. Periodo Comparable'
            
            ELSE NULL -- Las otras fechas no se usan
        END AS Periodo
    FROM (
        SELECT 
            ID,
            format_datetime((parse_datetime(json_extract_scalar(data, '$.date'), 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z') - INTERVAL '3' HOUR),'yyyy-MM-dd HH:mm:ss') AS fecha_total,
            json_extract_scalar(data, '$.transaction_type') AS transaction_type,
            json_extract_scalar(data, '$.account_code') AS account_code,
            json_extract_scalar(data, '$.customer_id') AS customer_id,
            CAST(CAST(json_extract_scalar(data, '$.amount.value') AS DOUBLE) AS BIGINT) AS monto_compra
        FROM 
            -- OJO: Asegúrate que el nombre de la tabla y schema sea correcto para Athena.
            ueno_staging.ueno_beneficios_operations_nrt
        WHERE 
            json_extract_scalar(data, '$.store_data.name') LIKE '%FARMACENTER%'
    )
    WHERE 
        transaction_type = 'TC'
        -- En Athena/Presto, DAY_OF_WEEK: 6 = Sábado, 7 = Domingo. Tu lógica es correcta para fines de semana.
        AND DAY_OF_WEEK(DATE(SUBSTRING(fecha_total, 1, 10))) IN (6, 7)
)
SELECT 
    Periodo,
    COUNT(DISTINCT ID) AS TRX,
    SUM(monto_compra) AS VENTA,
    COUNT(DISTINCT account_code) AS CLIENTES_UNICOS,
    COALESCE(SUM(monto_compra) / NULLIF(COUNT(DISTINCT ID), 0), 0) AS TKT_PROM,
    COALESCE(SUM(monto_compra) / NULLIF(COUNT(DISTINCT account_code), 0), 0) AS GASTO_POR_CLIENTE,
    COALESCE(CAST(COUNT(DISTINCT ID) AS DOUBLE) / NULLIF(COUNT(DISTINCT account_code), 0), 0) AS TRX_POR_CLIENTE
FROM 
    TRX_TC
WHERE
    Periodo IS NOT NULL
GROUP BY 
    Periodo
ORDER BY
    Periodo;