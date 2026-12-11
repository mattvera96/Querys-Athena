----pago de servicio----
WITH TX_TC AS (
   select cod_nro_transaccion,
       date(dt_fecha_pago) as FECHA,
       CAST(fc_monto_transaccion AS BIGINT) AS MONTO_PAGO,
       d.cod_persona
from ueno_common.fact_ps_pago  f
join ueno_common.dim_persona d 
  on d.cod_persona = f.cod_persona 
  and d.cod_tipo_persona = 'F'
  and flag_reversado = false
  and desc_movimiento <> 'SUSCRIP SONY ONE'
  --and d.cod_persona =690695
  AND  CAST(fc_monto_transaccion AS BIGINT)>20000
  AND date(dt_fecha_pago) BETWEEN date'2025-09-01' AND date'2025-12-30'
     -- AND cod_persona ='690695' 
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
        APPROX_PERCENTILE(tx_promedio_mensual, 0.20) OVER() AS Q1,
        APPROX_PERCENTILE(tx_promedio_mensual, 0.80) OVER() AS Q3
    FROM METRICAS_USUARIO
),

FILTRADO_OUTLIERS AS (
    SELECT 
        *,
        (Q3 + 1.5 * (Q3 - Q1)) AS limite_superior_outlier
    FROM ESTADISTICAS
),

RANKING_DINAMICO AS (
    SELECT 
        tx_promedio_mensual,
        NTILE(10) OVER (ORDER BY tx_promedio_mensual ASC) AS cluster_id
    FROM FILTRADO_OUTLIERS
    WHERE tx_promedio_mensual <= limite_superior_outlier
)

--- RESUMEN FINAL DE CLUSTERS ---
SELECT 
    cluster_id,
    '' AS etiqueta,
    COUNT(*) AS cantidad_usuarios,
    MIN(tx_promedio_mensual) AS min_tx_mes,
    MAX(tx_promedio_mensual) AS max_tx_mes,
    round(AVG(tx_promedio_mensual),2) AS promedio_tx_mes
FROM RANKING_DINAMICO
GROUP BY 1, 2
ORDER BY cluster_id ASC;  