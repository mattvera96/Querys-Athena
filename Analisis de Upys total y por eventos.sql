---- trae la suma total de movimiento en upys ----desde la fecha minima

WITH movimientos AS (
    SELECT
        DATE(SUBSTRING(ma.record_date, 1, 10)) AS fecha,  -- Fecha real del movimiento
        ma.event_id,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    WHERE ma.member_id = 'd91eae5b-6fd9-4b11-bf53-3cdb25355d58'
      AND ma.business_unit_id = '1'
     -- AND e.event_type_id = '4'
    GROUP BY DATE(SUBSTRING(ma.record_date, 1, 10)), ma.event_id, ma.points, ma.movement_type
),
fecha_min AS (
    SELECT MIN(fecha) AS min_fecha FROM movimientos
),
dias AS (
    SELECT date_seq AS fecha
    FROM fecha_min, UNNEST(SEQUENCE(min_fecha, CURRENT_DATE, INTERVAL '1' DAY)) AS t(date_seq)
),
saldo_por_dia AS (
    SELECT
        d.fecha,
        COALESCE(SUM(m.puntos), 0) AS puntos_del_dia
    FROM dias d
    LEFT JOIN movimientos m ON m.fecha = d.fecha
    GROUP BY d.fecha
),
acumulado AS (
    SELECT
        fecha,
        SUM(puntos_del_dia) OVER (ORDER BY fecha ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS saldo_vigente
    FROM saldo_por_dia
)
SELECT *
FROM acumulado
where saldo_vigente<>0
and fecha = date'2025-06-27'
ORDER BY fecha desc ;
----------------------------------------------------------------------------------------------------------
----- desde aca ya abrimos por eventos --------------------------------------------
WITH movimientos AS (
    SELECT
        DATE(SUBSTRING(ma.record_date, 1, 10)) AS fecha_movimiento,
        e.event_type_id,
        et.event_type_name,
        CAST(SUBSTRING(ma.expiration_date, 1, 10) AS DATE) AS expiration_date,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    JOIN itti_staging.itti_loyalty_configuration_event_type et
        ON e.event_type_id = et.event_type_id AND e.business_unit_id = et.business_unit_id
    WHERE ma.member_id = '2ac7f14d-00af-4128-9cf6-b764db6db885'
      AND ma.business_unit_id = '1'
),
fecha_min AS (
    SELECT MIN(fecha_movimiento) AS min_fecha FROM movimientos
),
dias AS (
    SELECT date_seq AS fecha
    FROM fecha_min,
         UNNEST(SEQUENCE(min_fecha, CURRENT_DATE, INTERVAL '1' DAY)) AS t(date_seq)
),
saldo_por_dia_evento AS (
    SELECT
        d.fecha,
        m.event_type_id,
        MAX(m.event_type_name) AS event_type_name,  -- Garantiza un solo nombre por ID
        COALESCE(SUM(m.puntos), 0) AS puntos
    FROM dias d
    LEFT JOIN movimientos m
        ON m.fecha_movimiento <= d.fecha
       AND (m.expiration_date IS NULL OR m.expiration_date > d.fecha)
    WHERE m.event_type_id IS NOT NULL  -- Elimina filas sin evento
    GROUP BY d.fecha, m.event_type_id
),
total_por_dia AS (
    SELECT
        fecha,
        SUM(puntos) AS total_dia
    FROM saldo_por_dia_evento
    GROUP BY fecha
)
SELECT
    s.fecha,
    s.event_type_id,
    s.event_type_name,
    s.puntos AS saldo_vigente,
    t.total_dia AS total_general_dia
FROM saldo_por_dia_evento s
JOIN total_por_dia t ON s.fecha = t.fecha
WHERE t.total_dia <> 0
and s.fecha = date'2025-07-05'
ORDER BY s.fecha, saldo_vigente DESC;

--------------------Aca hacemos un dedup---------------------
WITH movimientos_raw AS (
    SELECT
        DATE(SUBSTRING(ma.record_date, 1, 10)) AS fecha_movimiento,
        e.event_type_id,
        et.event_type_name,
        CAST(SUBSTRING(ma.expiration_date, 1, 10) AS DATE) AS expiration_date,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos,
        ma.event_id,
        ROW_NUMBER() OVER (
            PARTITION BY ma.event_id, ma.movement_type
            ORDER BY ma.last_update DESC
        ) AS rn
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    JOIN itti_staging.itti_loyalty_configuration_event_type et
        ON e.event_type_id = et.event_type_id AND e.business_unit_id = et.business_unit_id
    WHERE ma.member_id = '2ac7f14d-00af-4128-9cf6-b764db6db885' AND
       ma.business_unit_id = '1'
),
movimientos AS (
    -- Filtramos duplicados: solo la fila más reciente por event_id + movement_type
    SELECT *
    FROM movimientos_raw
    WHERE rn = 1
),
fecha_min AS (
    SELECT MIN(fecha_movimiento) AS min_fecha FROM movimientos
),
dias AS (
    SELECT date_seq AS fecha
    FROM fecha_min,
         UNNEST(SEQUENCE(min_fecha, CURRENT_DATE, INTERVAL '1' DAY)) AS t(date_seq)
),
saldo_por_dia_evento AS (
    SELECT
        d.fecha,
        m.event_type_id,
        MAX(m.event_type_name) AS event_type_name,
        COALESCE(SUM(m.puntos), 0) AS puntos
    FROM dias d
    LEFT JOIN movimientos m
        ON m.fecha_movimiento <= d.fecha
       AND (m.expiration_date IS NULL OR m.expiration_date > d.fecha)
    GROUP BY d.fecha, m.event_type_id
),
total_por_dia AS (
    SELECT fecha, SUM(puntos) AS total_dia
    FROM saldo_por_dia_evento
    GROUP BY fecha
)
SELECT
    s.fecha,
    s.event_type_id,
    s.event_type_name,
    s.puntos AS saldo_vigente,
    t.total_dia AS total_general_dia
FROM saldo_por_dia_evento s
JOIN total_por_dia t ON s.fecha = t.fecha
WHERE t.total_dia <> 0
ORDER BY s.fecha DESC, saldo_vigente DESC;


-------querys de ayuda----
WITH movimientos AS (
    SELECT
        ma.member_id,
        DATE(SUBSTRING(e.record_date, 1, 10)) AS fecha,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    WHERE ma.business_unit_id = '1'
      AND e.event_type_id in('14','15','6')   -- acreditaciones de préstamo
     -- AND DATE(SUBSTRING(ma.record_date, 1, 10)) BETWEEN DATE '2025-07-01' AND DATE '2025-07-31'
      --AND CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) > 0 
      and ma.member_id='d91eae5b-6fd9-4b11-bf53-3cdb25355d58'    -- solo acreditaciones (positivas)
),
personas_unicas AS (
    SELECT DISTINCT member_id
    FROM movimientos
)
SELECT *
FROM personas_unicas;



    SELECT
       e.*
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    WHERE ma.business_unit_id = '1'
      AND e.event_type_id in('14','15','6')   -- acreditaciones de préstamo
     -- AND DATE(SUBSTRING(ma.record_date, 1, 10)) BETWEEN DATE '2025-07-01' AND DATE '2025-07-31'
      --AND CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) > 0 
      and ma.member_id='2716538f-da4a-4791-a548-5977c2ef9a4d'   
