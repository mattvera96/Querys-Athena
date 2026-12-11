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
 