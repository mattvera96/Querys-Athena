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
    WHERE ma.member_id = 'b7b52e20-fd17-4689-8a45-a741361e74b7'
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
and s.fecha = date'2025-07-14'
ORDER BY s.fecha, saldo_vigente DESC;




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
    WHERE --ma.member_id = 'b7b52e20-fd17-4689-8a45-a741361e74b7' AND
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
