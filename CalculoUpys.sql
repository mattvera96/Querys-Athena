WITH 
itti_loyalty_loyalty_event AS (
    SELECT *
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_type_id, business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
        FROM itti_staging.itti_loyalty_loyalty_event 
        WHERE business_unit_id = '1'
    )
),

configuration_event_type AS (
    SELECT *
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_type_id, business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
        FROM itti_staging.itti_loyalty_configuration_event_type 
        WHERE business_unit_id = '1'
    )

),

delete_events AS (
    SELECT DISTINCT event_id, member_id, points, movement_type, business_unit_id
    FROM itti_staging.itti_loyalty_loyalty_member_account
)

SELECT 
    ma.member_id, 
    --e.event_id,
    e.event_type_id, 
    et.event_type_name,
   -- CAST(ma.points AS bigint),
   -- CAST(ma.movement_type AS bigint)
    SUM(CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint)) AS total_points
  
FROM delete_events  ma --itti_staging.itti_loyalty_loyalty_member_account ma
JOIN itti_loyalty_loyalty_event e 
    ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
JOIN configuration_event_type et 
    ON e.event_type_id = et.event_type_id AND e.business_unit_id = et.business_unit_id
LEFT JOIN (
    SELECT DISTINCT PERSON_CODE AS cod_persona, GV_ID AS member_id
    FROM UENO_STAGING.ueno_hup_api_customers 
) b 
    ON LTRIM(RTRIM(ma.member_id)) = LTRIM(RTRIM(b.member_id))
WHERE cod_persona = '690695'   and ma.business_unit_id = '1'
--and
--e.event_type_id='22'
GROUP BY ma.member_id,e.event_type_id, et.event_type_name; 
----------------------------------------------------------- query 2---------------------------
WITH 
itti_loyalty_loyalty_event AS (
    SELECT *
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_type_id, business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
        FROM itti_staging.itti_loyalty_loyalty_event 
        WHERE business_unit_id = '1'
    )
),

configuration_event_type AS (
    SELECT *
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_type_id, business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
        FROM itti_staging.itti_loyalty_configuration_event_type 
        WHERE business_unit_id = '1'
    )

),

delete_events AS (
  SELECT *,ROW_NUMBER() OVER (PARTITION BY member_id, event_id,record_date,business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
FROM itti_staging.itti_loyalty_loyalty_member_account
)

SELECT 
    cod_persona,
    ma.member_id, 
    e.event_type_id, 
    et.event_type_name,
   CAST(ma.points AS bigint),
   CAST(ma.movement_type AS bigint),
  -- ma.min(record_date) as Primer_fecha_scoring,
   ma.record_date fecha,
   movement_reason

   -- SUM(CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint)) AS total_points
  
FROM delete_events  ma --itti_staging.itti_loyalty_loyalty_member_account ma
JOIN itti_loyalty_loyalty_event e 
    ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
JOIN configuration_event_type et 
    ON e.event_type_id = et.event_type_id AND e.business_unit_id = et.business_unit_id
LEFT JOIN (
    SELECT DISTINCT PERSON_CODE AS cod_persona, GV_ID AS member_id
    FROM UENO_STAGING.ueno_hup_api_customers 
) b 
    ON LTRIM(RTRIM(ma.member_id)) = LTRIM(RTRIM(b.member_id))
WHERE ma.business_unit_id = '1' -- cod_persona = '1606525'   and 
and ma.ULTIMO_MOVIMIENTO=1
--GROUP BY ma.member_id,e.event_type_id, et.event_type_name; 
