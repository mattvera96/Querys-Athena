WITH
NIVEL AS (
    -- Esta CTE no se está usando en el resultado final, pero la mantengo por si la necesitas.
    SELECT
        DATE(A.partition_date) AS DATE_DT,
        COD_PERSONA,
        CAST(LEVEL AS BIGINT) AS NIVEL
    FROM
        itti_staging.itti_loyalty_member_balance A
    LEFT JOIN (
        SELECT DISTINCT
            PERSON_CODE AS COD_PERSONA,
            GV_ID AS MEMBER_ID
        FROM
            UENO_STAGING.ueno_hup_api_customers
    ) B ON A.member_id = B.member_id
    WHERE
        DATE(partition_date) BETWEEN DATE '2025-08-01' AND DATE '2025-08-30'
),

COD_PERSONA AS (
    SELECT DISTINCT
        COD_PERSONA,
        NRO_CUENTA
    FROM
        ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE
        1 = 1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-08-14' -- Asumo que esta fecha es correcta para el mapeo.
        AND RELACION = 'P'
),

DOCUMENTO AS (
    SELECT DISTINCT
        cod_persona,
        nro_documento,
        nom_completo
    FROM
        ueno_staging.ueno_bankitti_ba_personas A
    WHERE
        1 = 1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-08-18' -- Asumo que esta fecha es correcta para el mapeo.
),

TRX_TC_TD AS (
    SELECT
        DATE(SUBSTRING(fec_operacion, 1, 10)) AS date_dt,
        nro_comprobante,
        cod_comercio AS commerce_code,
        nom_comercio AS commerce_name,
        cod_autorizacion,
        imp_mon_movimiento AS amount,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'debito' ELSE 'credito' END tipo_tarjeta,
        cod_ica_adquiriente,
        mcc
    FROM
        ueno_staging.ueno_tarjetas_ah_con_dia_det A
    WHERE
        -- CAMBIO 1: Rango de fechas ampliado para cubrir todos los posibles periodos
        DATE(SUBSTRING(fec_operacion, 1, 10)) BETWEEN DATE '2025-07-01' AND DATE '2025-09-30'
        AND cod_ica_adquiriente IN ('34038', '1863')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO')
        AND a.nro_cuenta = a.cta_externa
        AND upper(nom_comercio) like '%FARMACENTER%'
)-- ,

--CRUCE AS (
    SELECT
        date_dt,
        nro_comprobante,
        CAST(commerce_code AS BIGINT) commerce_code,
        commerce_name,
        cod_autorizacion,
        CAST(SPLIT(amount, ',') [ 1 ] AS INT) amount,
        A.nro_cuenta,
        C.cod_persona,
        nro_documento,
        nom_completo,
        tipo_tarjeta,
        cod_ica_adquiriente,
        CASE WHEN (ROW_NUMBER() OVER(PARTITION BY tipo_tarjeta, b.COD_PERSONA ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END PRIMERA_COMPRA,
        CASE DAY_OF_WEEK(date_dt)
            WHEN 1 THEN '1. Lunes' WHEN 2 THEN '2. Martes' WHEN 3 THEN '3. Miércoles'
            WHEN 4 THEN '4. Jueves' WHEN 5 THEN '5. Viernes' WHEN 6 THEN '6. Sábado'
            WHEN 7 THEN '7. Domingo'
        END AS dia_de_la_semana,

        ----------------------------------------------------
        -- CAMBIO 2: LÓGICA AUTOMÁTICA DE PERÍODOS AÑADIDA --
        ----------------------------------------------------
        CASE
    -- PERIODO PROMO: Desde el 16/08 hasta AYER
    WHEN date_dt BETWEEN DATE '2025-08-16' AND LEAST((CURRENT_DATE - INTERVAL '1' DAY), DATE '2025-09-30')
    THEN '1. Periodo Promo'
    
    -- PERIODO COMPARABLE: Mismos días transcurridos que la promo (contando hasta AYER)
    WHEN date_dt BETWEEN (DATE '2025-08-16' - (date_diff('day', DATE '2025-08-16', LEAST((CURRENT_DATE - INTERVAL '1' DAY), DATE '2025-09-30')) + 1) * INTERVAL '1' DAY) AND (DATE '2025-08-16' - INTERVAL '1' DAY)
    THEN '2. Periodo Comparable'
    
    ELSE NULL
END AS Periodo,
 CASE
            -- DÍA DEL PERIODO PROMO
            WHEN date_dt BETWEEN DATE '2025-08-16' AND LEAST((CURRENT_DATE - INTERVAL '1' DAY), DATE '2025-09-30')
            THEN CAST(date_diff('day', DATE '2025-08-16', date_dt) + 1 AS INT)

            -- DÍA DEL PERIODO COMPARABLE
            WHEN date_dt BETWEEN (DATE '2025-08-16' - (date_diff('day', DATE '2025-08-16', LEAST((CURRENT_DATE - INTERVAL '1' DAY), DATE '2025-09-30')) + 1) * INTERVAL '1' DAY) AND (DATE '2025-08-16' - INTERVAL '1' DAY)
            THEN CAST(date_diff('day', (DATE '2025-08-16' - (date_diff('day', DATE '2025-08-16', LEAST((CURRENT_DATE - INTERVAL '1' DAY), DATE '2025-09-30')) + 1) * INTERVAL '1' DAY), date_dt) + 1 AS INT)
            
            ELSE NULL
        END AS Dia_del_Periodo
    FROM
        TRX_TC_TD A
    LEFT JOIN
        COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
    LEFT JOIN
        DOCUMENTO C ON C.COD_PERSONA = B.COD_PERSONA