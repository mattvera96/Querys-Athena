
---- esta primer query trae todo el mes desde la fecha de acreditacion de los upys ------------
WITH movimientos AS (
    SELECT
        ma.member_id,
        DATE(SUBSTRING(e.record_date, 1, 10)) AS fecha,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    WHERE ma.business_unit_id = '1'
      AND e.event_type_id  IN ('6','14','15')  -- acreditaciones de préstamo
      AND DATE(SUBSTRING(ma.record_date, 1, 10)) BETWEEN DATE '2025-06-01' AND DATE '2025-06-30'
      AND DATE(SUBSTRING(e.record_date, 1, 10)) BETWEEN DATE '2025-06-01' AND DATE '2025-06-30' 
      AND CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) > 0
),
personas AS (
    SELECT DISTINCT ma.member_id, c.PERSON_CODE AS cod_persona
    FROM movimientos ma
    LEFT JOIN UENO_STAGING.ueno_hup_api_customers c ON ma.member_id = c.GV_ID
),
fecha_acreditacion AS (
    SELECT
        m.member_id,
        p.cod_persona,
        MIN(m.fecha) AS primera_fecha_acreditacion,
        SUM(m.puntos) AS total_puntos_mes
    FROM movimientos m
    JOIN personas p ON m.member_id = p.member_id
    GROUP BY m.member_id, p.cod_persona
),
niveles AS (
    SELECT 
        DATE(A.partition_date) AS fecha_verificacion,
        COD_PERSONA,
        CAST(LEVEL AS BIGINT) AS nivel_actual,
        CAST(BALANCE AS BIGINT) AS puntos
    FROM itti_staging.itti_loyalty_member_balance A
    LEFT JOIN (
        SELECT DISTINCT PERSON_CODE AS COD_PERSONA, GV_ID AS MEMBER_ID
        FROM UENO_STAGING.ueno_hup_api_customers
    ) AS B ON A.member_id = B.member_id
    WHERE DATE(partition_date) > DATE '2025-06-01'
),
niveles_con_lag AS (
    SELECT
        fecha_verificacion,
        COD_PERSONA,
        nivel_actual,
        puntos,
        LAG(nivel_actual) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS nivel_last_day,
        LAG(fecha_verificacion) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS fecha_last_day,
        LAG(puntos) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS puntos_last_day,
        CASE 
            WHEN nivel_actual > LAG(nivel_actual) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) THEN 'SI'
            ELSE 'NO'
        END AS subio_de_nivel
    FROM niveles
)
SELECT 
    f.cod_persona,
    f.member_id,
    f.primera_fecha_acreditacion,
    f.total_puntos_mes,
    n.fecha_verificacion,
    n.nivel_actual,
    n.nivel_last_day,
    n.subio_de_nivel
FROM fecha_acreditacion f
JOIN niveles_con_lag n ON f.cod_persona = n.cod_persona
WHERE n.fecha_verificacion >= f.primera_fecha_acreditacion
--and subio_de_nivel='SI'
ORDER BY f.cod_persona, f.primera_fecha_acreditacion, n.fecha_verificacion;
---------- este solo trae el primer crecimiento de nivel del usuario por -------


WITH movimientos AS (
    SELECT
        ma.member_id,
        DATE(SUBSTRING(ma.record_date, 1, 10)) AS fecha,
        CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) AS puntos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
    JOIN itti_staging.itti_loyalty_loyalty_event e
        ON ma.event_id = e.event_id AND ma.business_unit_id = e.business_unit_id
    WHERE ma.business_unit_id = '1'
      AND e.event_type_id IN ('6','14','15')  -- acreditaciones de préstamo
      AND DATE(SUBSTRING(ma.record_date, 1, 10)) BETWEEN DATE '2025-06-01' AND DATE '2025-06-30'
      AND CAST(ma.points AS bigint) * CAST(ma.movement_type AS bigint) > 0
),
personas AS (
    SELECT DISTINCT ma.member_id, c.PERSON_CODE AS cod_persona
    FROM movimientos ma
    LEFT JOIN UENO_STAGING.ueno_hup_api_customers c ON ma.member_id = c.GV_ID
),
fecha_acreditacion AS (
    SELECT
        m.member_id,
        p.cod_persona,
        MIN(m.fecha) AS primera_fecha_acreditacion,
        SUM(m.puntos) AS total_puntos_mes
    FROM movimientos m
    JOIN personas p ON m.member_id = p.member_id
    GROUP BY m.member_id, p.cod_persona
),
niveles AS (
    SELECT 
        DATE(A.partition_date) AS fecha_verificacion,
        COD_PERSONA,
        CAST(LEVEL AS BIGINT) AS nivel_actual,
        CAST(BALANCE AS BIGINT) AS puntos
    FROM itti_staging.itti_loyalty_member_balance A
    LEFT JOIN (
        SELECT DISTINCT PERSON_CODE AS COD_PERSONA, GV_ID AS MEMBER_ID
        FROM UENO_STAGING.ueno_hup_api_customers
    ) AS B ON A.member_id = B.member_id
    WHERE DATE(partition_date) > DATE '2025-06-01'
),
niveles_con_lag AS (
    SELECT
        fecha_verificacion,
        COD_PERSONA,
        nivel_actual,
        puntos,
        LAG(nivel_actual) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS nivel_last_day,
        LAG(fecha_verificacion) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS fecha_last_day,
        LAG(puntos) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) AS puntos_last_day,
        CASE 
            WHEN nivel_actual > LAG(nivel_actual) OVER (PARTITION BY COD_PERSONA ORDER BY fecha_verificacion) THEN 'SI'
            ELSE 'NO'
        END AS subio_de_nivel
    FROM niveles
),
cambios AS (
    SELECT 
        f.cod_persona,
        f.member_id,
        f.primera_fecha_acreditacion,
        f.total_puntos_mes,
        n.fecha_verificacion,
        n.nivel_actual,
        n.nivel_last_day,
        n.subio_de_nivel,
        ROW_NUMBER() OVER (PARTITION BY f.member_id ORDER BY n.fecha_verificacion ASC) AS rn
    FROM fecha_acreditacion f
    JOIN niveles_con_lag n ON f.cod_persona = n.cod_persona
    WHERE n.fecha_verificacion >= f.primera_fecha_acreditacion
      AND n.subio_de_nivel = 'SI'
)
SELECT 
    cod_persona,
    member_id,
    primera_fecha_acreditacion,
    total_puntos_mes,
    fecha_verificacion AS fecha_cambio_nivel,
    nivel_last_day AS nivel_anterior,
    nivel_actual AS nivel_nuevo
FROM cambios
WHERE rn = 1
ORDER BY cod_persona;



/*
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


*/

/*
WITH niveles AS (
    SELECT 
        DATE(A.partition_date) AS FECHA_VERIFICACION,
        COD_PERSONA,
        CAST(LEVEL AS BIGINT) AS NIVEL_ACTUAL,
         CAST(BALANCE AS BIGINT) AS PUNTOS
    FROM itti_staging.itti_loyalty_member_balance A 
    LEFT JOIN (
        SELECT DISTINCT PERSON_CODE AS COD_PERSONA, GV_ID AS MEMBER_ID
        FROM UENO_STAGING.ueno_hup_api_customers
    ) AS B ON A.member_id = B.member_id
    WHERE DATE(partition_date) > DATE '2025-05-15'
)
SELECT
    FECHA_VERIFICACION,
    COD_PERSONA,
    NIVEL_ACTUAL AS NIVEL,
    PUNTOS,
    LAG(NIVEL_ACTUAL) OVER (PARTITION BY COD_PERSONA ORDER BY FECHA_VERIFICACION) AS NIVEL_LAST_DAY,
    LAG(FECHA_VERIFICACION) OVER (PARTITION BY COD_PERSONA ORDER BY FECHA_VERIFICACION) AS FECHA_LAST_DAY,
    LAG(PUNTOS) OVER (PARTITION BY COD_PERSONA ORDER BY FECHA_VERIFICACION) AS PUNTOS_LAST_DAY,
     CASE 
        WHEN NIVEL_ACTUAL > LAG(NIVEL_ACTUAL) OVER (PARTITION BY COD_PERSONA ORDER BY FECHA_VERIFICACION) THEN 'SI'
        ELSE 'NO'
    END AS SUBIO_DE_NIVEL
FROM niveles
where COD_PERSONA='166461'
ORDER BY COD_PERSONA, FECHA_VERIFICACION;





*/
