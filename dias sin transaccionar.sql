SELECT
    CASE 
        WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa 
        ELSE a.nro_cuenta 
    END AS nro_cuenta,
    CASE 
        WHEN a.nro_cuenta <> a.cta_externa THEN 'DEBITO' 
        ELSE 'CREDITO' 
    END AS tipo_tarjeta,
    COUNT(DISTINCT nro_comprobante) AS total_transacciones,
    MIN(CAST(SUBSTRING(fec_operacion, 1, 10) AS DATE)) AS fecha_primera_transaccion,
    MAX(CAST(SUBSTRING(fec_operacion, 1, 10) AS DATE)) AS fecha_ultima_transaccion,
    date_diff('day', MAX(CAST(SUBSTRING(fec_operacion, 1, 10) AS DATE)), current_date) AS dias_sin_transacciones
FROM 
    ueno_staging.ueno_tarjetas_ah_con_dia_det AS a
WHERE 1=1
    AND CAST(SUBSTRING(fec_operacion, 1, 10) AS DATE) BETWEEN date_trunc('month', date_add('month', -1, DATE '2025-01-01')) AND DATE '2025-08-01'
    AND cod_ica_adquiriente IN ('1863', '34038')
    AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO')
    AND a.nro_cuenta = a.cta_externa
    AND a.partition_date >= CAST(date_add('day', -120, DATE '2025-08-05') AS VARCHAR)
GROUP BY
    1, 2
ORDER BY 
    dias_sin_transacciones DESC
