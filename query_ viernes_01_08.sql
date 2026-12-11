WITH fecha_filtro AS (
    SELECT DISTINCT
        DATE_TRUNC('MONTH', dt_mes_ultimo_dia) AS mes_inicio,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', dt_mes_ultimo_dia), 'yyyy-MM') AS anio_mes
    FROM ueno_common.dim_calendario
    WHERE partition_date = (SELECT MAX(partition_date) FROM ueno_common.dim_calendario)

    UNION ALL

    SELECT 
        DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY),
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY), 'yyyy-MM')
),
cuentas_personas AS (
    SELECT nro_cuenta, cod_persona
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
    WHERE relacion = 'P'
      AND partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ge_cta_clientes)
      AND cod_persona = '9531113'
),
mov_base AS (
    SELECT 
        PARSE_DATETIME(cc.fecha, 'yyyy-MM-dd HH:mm:ss') AS fecha_ts,
        TRY_CAST(cc.monto AS BIGINT) AS monto,
        cc.cod_tra_padre,
        cc.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_cc_movimientos_his cc
    JOIN cuentas_personas cp ON cc.nro_cuenta = cp.nro_cuenta
    WHERE cc.cod_tra_padre IN ('380', '8590', '3388')
      AND cc.cod_transaccion IN ('602', '8590')
      AND (cc.cod_banco IS NULL OR cc.cod_banco = '107')

    UNION ALL

    SELECT 
        PARSE_DATETIME(ah.fecha, 'yyyy-MM-dd HH:mm:ss') AS fecha_ts,
        TRY_CAST(ah.monto AS BIGINT) AS monto,
        ah.cod_tra_padre,
        ah.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_ah_movimientos_his ah
    JOIN cuentas_personas cp ON ah.nro_cuenta = cp.nro_cuenta
    WHERE ah.cod_tra_padre IN ('380', '8590', '3388')
      AND ah.cod_transaccion IN ('602', '8590')
      AND (ah.cod_banco IS NULL OR ah.cod_banco = '107')
),
movimientos_filtrados AS (
    SELECT 
        DATE_TRUNC('MONTH', fecha_ts) AS mes_inicio,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', fecha_ts), 'yyyy-MM') AS anio_mes,
        cod_persona,
        monto,
        CASE 
            WHEN cod_tra_padre = '3388' AND cod_transaccion = '602' THEN 'UPAY'
            WHEN cod_tra_padre IN ('380', '8590') AND cod_transaccion IN ('602', '8590') THEN 'INFONET'
            ELSE 'OTROS'
        END AS procesadora
    FROM mov_base
    WHERE DATE_TRUNC('MONTH', fecha_ts) IN (
        SELECT DISTINCT mes_inicio FROM fecha_filtro
    )
),
clearing as (
SELECT 
    cod_persona,
    anio_mes,
    SUM(CASE WHEN procesadora = 'UPAY' THEN monto ELSE 0 END) AS monto_upay,
    SUM(CASE WHEN procesadora = 'INFONET' THEN monto ELSE 0 END) AS monto_infonet,
    SUM(monto) AS monto_total
FROM movimientos_filtrados
GROUP BY cod_persona, anio_mes
ORDER BY anio_mes, monto_total DESC)
;
 WITH FECHA_FILTRO AS (                 -- <<< mismo CTE, solo agrego mes_anio
    SELECT DISTINCT
        DT_MES_ULTIMO_DIA AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DT_MES_ULTIMO_DIA), 'yyyy-MM') AS mes_anio
    FROM UENO_COMMON.DIM_CALENDARIO
    WHERE PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_COMMON.DIM_CALENDARIO)

    UNION ALL
    SELECT
        CURRENT_DATE - INTERVAL '1' DAY AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY), 'yyyy-MM') AS mes_anio
), 
 
 CUENTAS_PERSONAS AS (
    SELECT NRO_CUENTA, COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES 
    WHERE RELACION = 'P'
      --AND COD_PERSONA = '9531113'
      AND PARTITION_DATE = (
          SELECT MAX(PARTITION_DATE) 
          FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES
      )
),

MOV_BASE AS (
    SELECT 
        CC.FECHA,
        TRY_CAST(CC.MONTO AS BIGINT) AS MONTO,
        CC.COD_TRA_PADRE,
        CC.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_CC_MOVIMIENTOS_HIS CC
    JOIN CUENTAS_PERSONAS CP ON CC.NRO_CUENTA = CP.NRO_CUENTA
    WHERE CC.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND CC.COD_TRANSACCION IN ('602', '8590')
      AND cast( substring(CC.FECHA 1,10) as date ) > TIMESTAMP '2025-02-01 00:00:00'
      AND (CC.COD_BANCO IS NULL OR CC.COD_BANCO = '107')

    UNION ALL

    SELECT 
        AH.FECHA,
        TRY_CAST(AH.MONTO AS BIGINT) AS MONTO,
        AH.COD_TRA_PADRE,
        AH.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_AH_MOVIMIENTOS_HIS AH
    JOIN CUENTAS_PERSONAS CP ON AH.NRO_CUENTA = CP.NRO_CUENTA
    WHERE AH.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND AH.COD_TRANSACCION IN ('602', '8590')
      AND PARSE_DATETIME(AH.FECHA, 'yyyy-MM-dd HH:mm:ss') > TIMESTAMP '2025-02-01 00:00:00'
      AND (AH.COD_BANCO IS NULL OR AH.COD_BANCO = '107')
),

movimientos AS (
    SELECT 
        DATE_FORMAT(PARSE_DATETIME(FECHA, 'yyyy-MM-dd HH:mm:ss'), '%Y-%m') AS anio_mes,
        COD_PERSONA,
        MONTO,
        CASE 
            WHEN COD_TRA_PADRE = '3388' AND COD_TRANSACCION = '602' THEN 'UPAY'
            WHEN COD_TRA_PADRE IN ('380', '8590') AND COD_TRANSACCION IN ('602', '8590') THEN 'INFONET'
            ELSE 'OTROS'
        END AS PROCESADORA
    FROM MOV_BASE
)

SELECT 
    ANIO_MES,
    COD_PERSONA,
    SUM(CASE WHEN PROCESADORA = 'UPAY' THEN MONTO ELSE 0 END) AS MONTO_UPAY,
    SUM(CASE WHEN PROCESADORA = 'INFONET' THEN MONTO ELSE 0 END) AS MONTO_INFONET,
    SUM(MONTO) AS MONTO_TOTAL
FROM MOVIMIENTOS
GROUP BY 
    ANIO_MES, 
    COD_PERSONA
ORDER BY 
    ANIO_MES,MONTO_TOTAL DESC;


WITH FECHA_FILTRO AS (
    SELECT DISTINCT
        DT_MES_ULTIMO_DIA AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DT_MES_ULTIMO_DIA), 'yyyy-MM') AS mes_anio,
        DATE_TRUNC('MONTH', DT_MES_ULTIMO_DIA) AS mes_inicio
    FROM UENO_COMMON.DIM_CALENDARIO
    WHERE PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_COMMON.DIM_CALENDARIO)

    UNION ALL
    SELECT
        CURRENT_DATE - INTERVAL '1' DAY AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY), 'yyyy-MM') AS mes_anio,
        DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY) AS mes_inicio
),

CUENTAS_PERSONAS AS (
    SELECT NRO_CUENTA, COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES 
    WHERE RELACION = 'P'
      AND PARTITION_DATE = (
          SELECT MAX(PARTITION_DATE) 
          FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES
      )
      AND COD_PERSONA = '9531113'
),

MOV_BASE AS (
    SELECT 
        PARSE_DATETIME(CC.FECHA, 'yyyy-MM-dd HH:mm:ss') AS FECHA_TS,
        TRY_CAST(CC.MONTO AS BIGINT) AS MONTO,
        CC.COD_TRA_PADRE,
        CC.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_CC_MOVIMIENTOS_HIS CC
    JOIN CUENTAS_PERSONAS CP ON CC.NRO_CUENTA = CP.NRO_CUENTA
    WHERE CC.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND CC.COD_TRANSACCION IN ('602', '8590')
      AND (CC.COD_BANCO IS NULL OR CC.COD_BANCO = '107')

    UNION ALL

    SELECT 
        PARSE_DATETIME(AH.FECHA, 'yyyy-MM-dd HH:mm:ss') AS FECHA_TS,
        TRY_CAST(AH.MONTO AS BIGINT) AS MONTO,
        AH.COD_TRA_PADRE,
        AH.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_AH_MOVIMIENTOS_HIS AH
    JOIN CUENTAS_PERSONAS CP ON AH.NRO_CUENTA = CP.NRO_CUENTA
    WHERE AH.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND AH.COD_TRANSACCION IN ('602', '8590')
      AND (AH.COD_BANCO IS NULL OR AH.COD_BANCO = '107')
),

MOVIMIENTOS AS (
    SELECT 
        DATE_TRUNC('MONTH', FECHA_TS) AS mes_inicio,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', FECHA_TS), 'yyyy-MM') AS anio_mes,
        COD_PERSONA,
        MONTO,
        CASE 
            WHEN COD_TRA_PADRE = '3388' AND COD_TRANSACCION = '602' THEN 'UPAY'
            WHEN COD_TRA_PADRE IN ('380', '8590') AND COD_TRANSACCION IN ('602', '8590') THEN 'INFONET'
            ELSE 'OTROS'
        END AS PROCESADORA
    FROM MOV_BASE
    WHERE DATE_TRUNC('MONTH', FECHA_TS) IN (SELECT mes_inicio FROM FECHA_FILTRO)
)

SELECT 
    ANIO_MES,
    COD_PERSONA,
    SUM(CASE WHEN PROCESADORA = 'UPAY' THEN MONTO ELSE 0 END) AS MONTO_UPAY,
    SUM(CASE WHEN PROCESADORA = 'INFONET' THEN MONTO ELSE 0 END) AS MONTO_INFONET,
    SUM(MONTO) AS MONTO_TOTAL
FROM MOVIMIENTOS
GROUP BY 
    ANIO_MES, 
    COD_PERSONA
ORDER BY 
    ANIO_MES,
    MONTO_TOTAL DESC;

WITH fecha_filtro AS (
    SELECT DISTINCT
        DT_MES_ULTIMO_DIA AS fecha,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DT_MES_ULTIMO_DIA), 'yyyy-MM') AS mes_anio
    FROM ueno_common.dim_calendario
    WHERE partition_date = (SELECT MAX(partition_date) FROM ueno_common.dim_calendario)

    UNION ALL

    SELECT 
        CURRENT_DATE - INTERVAL '2' DAY AS fecha,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY), 'yyyy-MM') AS mes_anio
),

cuentas_personas AS (
    SELECT nro_cuenta, cod_persona
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
    WHERE relacion = 'P'
      AND partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ge_cta_clientes)
      AND cod_persona = '9531113'
),

mov_base AS (
    SELECT 
        PARSE_DATETIME(cc.fecha, 'yyyy-MM-dd HH:mm:ss') AS fecha_ts,
        TRY_CAST(cc.monto AS BIGINT) AS monto,
        cc.cod_tra_padre,
        cc.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_cc_movimientos_his cc
    JOIN cuentas_personas cp ON cc.nro_cuenta = cp.nro_cuenta
    WHERE cc.cod_tra_padre IN ('380', '8590', '3388')
      AND cc.cod_transaccion IN ('602', '8590')
      AND (cc.cod_banco IS NULL OR cc.cod_banco = '107')

    UNION ALL

    SELECT 
        PARSE_DATETIME(ah.fecha, 'yyyy-MM-dd HH:mm:ss') AS fecha_ts,
        TRY_CAST(ah.monto AS BIGINT) AS monto,
        ah.cod_tra_padre,
        ah.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_ah_movimientos_his ah
    JOIN cuentas_personas cp ON ah.nro_cuenta = cp.nro_cuenta
    WHERE ah.cod_tra_padre IN ('380', '8590', '3388')
      AND ah.cod_transaccion IN ('602', '8590')
      AND (ah.cod_banco IS NULL OR ah.cod_banco = '107')
),

movimientos_filtrados AS (
    SELECT 
        DATE_TRUNC('MONTH', fecha_ts) AS mes_inicio,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', fecha_ts), 'yyyy-MM') AS mes_anio,
        cod_persona,
        monto,
        CASE 
            WHEN cod_tra_padre = '3388' AND cod_transaccion = '602' THEN 'UPAY'
            WHEN cod_tra_padre IN ('380', '8590') AND cod_transaccion IN ('602', '8590') THEN 'INFONET'
            ELSE 'OTROS'
        END AS procesadora
    FROM mov_base
    WHERE DATE_TRUNC('MONTH', fecha_ts) IN (
        SELECT DATE_TRUNC('MONTH', fecha) FROM fecha_filtro
    )
),

clearing AS (
    SELECT 
        cod_persona,
        mes_anio,
        SUM(CASE WHEN procesadora = 'UPAY' THEN monto ELSE 0 END) AS monto_upay,
        SUM(CASE WHEN procesadora = 'INFONET' THEN monto ELSE 0 END) AS monto_infonet,
        SUM(monto) AS monto_total
    FROM movimientos_filtrados
    GROUP BY cod_persona, mes_anio
)

SELECT * FROM clearing
ORDER BY mes_anio, monto_total DESC;


WITH FECHA_FILTRO AS (                 -- <<< mismo CTE, solo agrego mes_anio
    SELECT DISTINCT
        DT_MES_ULTIMO_DIA AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DT_MES_ULTIMO_DIA), 'yyyy-MM') AS mes_anio
    FROM UENO_COMMON.DIM_CALENDARIO
    WHERE PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_COMMON.DIM_CALENDARIO)

    UNION ALL
    SELECT
        CURRENT_DATE - INTERVAL '2' DAY AS FECHA,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE - INTERVAL '2' DAY), 'yyyy-MM') AS mes_anio
),

COMERCIOS AS (
    SELECT DISTINCT
        COMERCIO_RUC,
        ARRAY_JOIN(ARRAY_AGG(DISTINCT COMERCIO_BRAND_DESC), ', ') AS BRAND_DESC
    FROM ADHOC_STAGING.ITTI_LOYALTY_COMERCIOS_BACKOFFICE_GSHEET
    WHERE DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
    GROUP BY COMERCIO_RUC
),

PERSONAS AS (
    SELECT DISTINCT
        NRO_DOCUMENTO,
        COD_PERSONA,
        NOMBRE_COMPLETO,
        DESC_TIPO_PERSONA
    FROM UENO_COMMON.DIM_PERSONA
),

ALIADOS AS (
    SELECT DISTINCT 
        C.COMERCIO_RUC,
        C.BRAND_DESC,
        CAST(P.COD_PERSONA AS VARCHAR) AS COD_PERSONA,
        P.NOMBRE_COMPLETO,
        P.DESC_TIPO_PERSONA
    FROM COMERCIOS C
    LEFT JOIN PERSONAS P
        ON C.COMERCIO_RUC = P.NRO_DOCUMENTO
    ORDER BY C.BRAND_DESC
),

BASE AS (                              -- <<< genera todas las combinaciones mes × persona
    SELECT 
        distinct
        F.mes_anio,
        A.COD_PERSONA,
        A.BRAND_DESC,
        A.NOMBRE_COMPLETO
    FROM FECHA_FILTRO F
    CROSS JOIN ALIADOS A
),

CTA_PASIVAS AS (                        -- <<< snapshot del último día del mes
    SELECT 
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CAST(PARTITION_DATE AS DATE)), 'yyyy-MM') AS mes_anio,
        COD_PERSONA,
        MAX(CASE WHEN MARCA = 'CUENTA CORRIENTE' THEN 'SI' ELSE 'NO' END) AS POSEE_CTA_CTE,
        SUM(CASE WHEN MARCA = 'CUENTA CORRIENTE' THEN CAST(SALDO_GS AS BIGINT) ELSE 0 END) AS SALDO_CTA_CTE,
        MAX(CASE WHEN MARCA = 'AHORRO' THEN 'SI' ELSE 'NO' END) AS POSEE_AH_VISTA,
        SUM(CASE WHEN MARCA = 'AHORRO' THEN CAST(SALDO_GS AS BIGINT) ELSE 0 END) AS SALDO_AH_VISTA,
        MAX(CASE WHEN MARCA = 'CDA' THEN 'SI' ELSE 'NO' END) AS POSEE_CDA,
        SUM(CASE WHEN MARCA = 'CDA' THEN CAST(SALDO_GS AS BIGINT) ELSE 0 END) AS SALDO_CDA
    FROM UENO_COMMON.STK_CARTERA_PASIVA
    WHERE DATE(PARTITION_DATE) IN (SELECT FECHA FROM FECHA_FILTRO)
      AND ESTADO_COD <> 'C'
    GROUP BY 1,2
),
CTA_PASIVAS_PROMEDIO AS (
    SELECT 
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CAST(PARTITION_DATE AS DATE)), 'yyyy-MM') AS mes_anio,
        COD_PERSONA,
        AVG(CASE WHEN MARCA = 'CUENTA CORRIENTE' THEN CAST(SALDO_GS AS BIGINT) ELSE NULL END) AS PROM_SALDO_CTA_CTE,
        AVG(CASE WHEN MARCA = 'AHORRO' THEN CAST(SALDO_GS AS BIGINT) ELSE NULL END) AS PROM_SALDO_AH_VISTA,
        AVG(CASE WHEN MARCA = 'CDA' THEN CAST(SALDO_GS AS BIGINT) ELSE NULL END) AS PROM_SALDO_CDA
    FROM UENO_COMMON.STK_CARTERA_PASIVA
    WHERE FORMAT_DATETIME(DATE_TRUNC('MONTH', CAST(PARTITION_DATE AS DATE)), 'yyyy-MM') IN (SELECT mes_anio FROM FECHA_FILTRO)
      AND ESTADO_COD <> 'C'
    GROUP BY 1,2
),

SOBREGIROS AS (                         -- <<< ahora también es mensual
    SELECT
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DATE(PARTITION_DATE)), 'yyyy-MM') AS mes_anio,
        COD_PERSONA,
        'SI' AS POSEE_LINEA_DE_SOBREGIRO
    FROM UENO_STAGING.UENO_BANKITTI_CC_LIN_SOBREGIROS
    WHERE DATE(PARTITION_DATE) IN (SELECT FECHA FROM FECHA_FILTRO)
      AND FEC_VENCIMIENTO >= (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_CC_LIN_SOBREGIROS)
    GROUP BY 1,2
),

PRESTAMOS AS (
    SELECT
        FORMAT_DATETIME(DATE_TRUNC('MONTH', CAST(PARTITION_DATE AS DATE)), 'yyyy-MM') AS mes_anio,
        COD_PERSONA,
        SUM(CAST(SALDO_GS AS BIGINT)) AS SALDO_PRESTAMOS
    FROM UENO_COMMON.STK_CARTERA_ACTIVA
    WHERE DATE(PARTITION_DATE) IN (SELECT FECHA FROM FECHA_FILTRO)
      AND MODULO_COD = 6 --verificar si filtra o no
    GROUP BY 1,2
),

PGS AS (                                -- <<< sumatoria mensual; compara mes contra mes
    SELECT
        FORMAT_DATETIME(DATE_TRUNC('MONTH', DATE_PARSE(A.FECHA, '%Y-%m-%d %H:%i:%s')), 'yyyy-MM') AS mes_anio,
        CAST(C.COD_PERSONA AS VARCHAR) AS COD_PERSONA,
        SUM(CAST(SPLIT(MONTO, '.')[1] AS BIGINT)) AS MONTO_PGS,
        COUNT(*) AS CANT_PGS
    FROM UENO_STAGING.UENO_BANKITTI_AH_MOVIMIENTOS_HIS A
    LEFT JOIN UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES B
        ON A.NRO_CUENTA = B.NRO_CUENTA
        AND B.PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES)
        AND B.RELACION = 'P'
    LEFT JOIN UENO_COMMON.DIM_PERSONA C
        ON CAST(B.COD_PERSONA AS BIGINT) = C.COD_PERSONA
    WHERE DATE_TRUNC('MONTH', DATE_PARSE(A.FECHA, '%Y-%m-%d %H:%i:%s'))
          IN (SELECT DATE_TRUNC('MONTH', FECHA) FROM FECHA_FILTRO)
      AND A.COD_TRA_PADRE = '304'
      AND A.COD_TRANSACCION = '503'
    GROUP BY 1,2
),
---------aca arranca clearing--------
cuentas_personas AS (
    SELECT NRO_CUENTA, COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES 
    WHERE RELACION = 'P'
      AND PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES)
      --AND COD_PERSONA = '9531113'
),

mov_base AS (
    SELECT 
        PARSE_DATETIME(CC.FECHA, 'yyyy-MM-dd HH:mm:ss') AS FECHA_TS,
        TRY_CAST(CC.MONTO AS BIGINT) AS MONTO,
        CC.COD_TRA_PADRE,
        CC.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_CC_MOVIMIENTOS_HIS CC
    JOIN CUENTAS_PERSONAS CP ON CC.NRO_CUENTA = CP.NRO_CUENTA
    WHERE CC.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND CC.COD_TRANSACCION IN ('602', '8590')
      AND (CC.COD_BANCO IS NULL OR CC.COD_BANCO = '107')

    UNION ALL

    SELECT 
        PARSE_DATETIME(AH.FECHA, 'yyyy-MM-dd HH:mm:ss') AS FECHA_TS,
        TRY_CAST(AH.MONTO AS BIGINT) AS MONTO,
        AH.COD_TRA_PADRE,
        AH.COD_TRANSACCION,
        CP.COD_PERSONA
    FROM UENO_STAGING.UENO_BANKITTI_AH_MOVIMIENTOS_HIS AH
    JOIN CUENTAS_PERSONAS CP ON AH.NRO_CUENTA = CP.NRO_CUENTA
    WHERE AH.COD_TRA_PADRE IN ('380', '8590', '3388')
      AND AH.COD_TRANSACCION IN ('602', '8590')
      AND (AH.COD_BANCO IS NULL OR AH.COD_BANCO = '107')
),

movimientos_filtrados AS (
    SELECT 
        DATE_TRUNC('MONTH', FECHA_TS) AS MES_INICIO,
        FORMAT_DATETIME(DATE_TRUNC('MONTH', FECHA_TS), 'yyyy-MM') AS MES_ANIO,
        COD_PERSONA,
        MONTO,
        CASE 
            WHEN COD_TRA_PADRE = '3388' AND COD_TRANSACCION = '602' THEN 'UPAY'
            WHEN COD_TRA_PADRE IN ('380', '8590') AND COD_TRANSACCION IN ('602', '8590') THEN 'INFONET'
            ELSE 'OTROS'
        END AS PROCESADORA
    FROM MOV_BASE
    WHERE DATE_TRUNC('MONTH', FECHA_TS) IN (
        SELECT DATE_TRUNC('MONTH', FECHA) FROM FECHA_FILTRO
    )
),
CLEARING AS (
    SELECT 
        COD_PERSONA,
        MES_ANIO,
        SUM(CASE WHEN PROCESADORA = 'UPAY' THEN MONTO ELSE 0 END) AS MONTO_UPAY,
        SUM(CASE WHEN PROCESADORA = 'INFONET' THEN MONTO ELSE 0 END) AS MONTO_INFONET,
        SUM(MONTO) AS MONTO_TOTAL
    FROM MOVIMIENTOS_FILTRADOS
    GROUP BY COD_PERSONA, MES_ANIO
),
----------FIN clearing-------
FIRMANTES AS (                           -- <<< no es histórico, se deja así
    SELECT
        A.COD_PERSONA AS COD_EMPRESA,
        COUNT(DISTINCT B.COD_PERSONA) AS CANT_FIRMANTES
    FROM (
        SELECT NRO_CUENTA, COD_PERSONA
        FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES
        WHERE RELACION = 'P'
          AND PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES)
          AND COD_MODULO IN ('4','3') AND COD_MODALIDAD IN ('334','41','31')
    ) A
    LEFT JOIN (
        SELECT NRO_CUENTA, COD_PERSONA
        FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES
        WHERE RELACION IN ('Y','O','R')
          AND PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES)
          AND COD_MODULO IN ('4','3') AND COD_MODALIDAD IN ('334','41','31')
    ) B ON A.NRO_CUENTA = B.NRO_CUENTA
    GROUP BY A.COD_PERSONA
)

SELECT
    B.mes_anio,
    B.COD_PERSONA,
    B.BRAND_DESC,
    B.NOMBRE_COMPLETO,

    -- Flags
    COALESCE(CASE WHEN PA.POSEE_CTA_CTE = 'SI' THEN 1 ELSE 0 END, 0) AS FLAG_CTA_CTE,
    COALESCE(CASE WHEN PA.POSEE_AH_VISTA = 'SI' THEN 1 ELSE 0 END, 0) AS FLAG_AH_VISTA,
    COALESCE(CASE WHEN PA.POSEE_CDA = 'SI' THEN 1 ELSE 0 END, 0) AS FLAG_CDA,
    COALESCE(CASE WHEN SB.POSEE_LINEA_DE_SOBREGIRO = 'SI' THEN 1 ELSE 0 END, 0) AS FLAG_SOBREGIRO,
    COALESCE(CASE WHEN PR.SALDO_PRESTAMOS > 0 THEN 1 ELSE 0 END, 0) AS FLAG_PRESTAMO,
    COALESCE(CASE WHEN PG.MONTO_PGS > 0 THEN 1 ELSE 0 END, 0) AS FLAG_PGS,
    COALESCE(CASE WHEN CLX.MONTO_TOTAL > 0 THEN 1 ELSE 0 END, 0) AS FLAG_CLEARING,
    COALESCE(CASE WHEN F.CANT_FIRMANTES > 0 THEN 1 ELSE 0 END, 0) AS FLAG_FIRMANTES,

    -- Total productos
    (COALESCE(CASE WHEN PA.POSEE_CTA_CTE = 'SI' THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN PA.POSEE_AH_VISTA = 'SI' THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN PA.POSEE_CDA = 'SI' THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN SB.POSEE_LINEA_DE_SOBREGIRO = 'SI' THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN PR.SALDO_PRESTAMOS > 0 THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN PG.MONTO_PGS > 0 THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN CLX.MONTO_TOTAL > 0 THEN 1 ELSE 0 END, 0) +
     COALESCE(CASE WHEN F.CANT_FIRMANTES > 0 THEN 1 ELSE 0 END, 0)
    ) AS TOTAL_PRODUCTOS,

    -- Valores
    COALESCE(PA.SALDO_CTA_CTE, 0) AS SALDO_CTA_CTE,
    COALESCE(PA.SALDO_AH_VISTA, 0) AS SALDO_AH_VISTA,
    COALESCE(PA.SALDO_CDA, 0) AS SALDO_CDA,
    COALESCE(PR.SALDO_PRESTAMOS, 0) AS SALDO_PRESTAMOS,
    COALESCE(PG.MONTO_PGS, 0) AS MONTO_PGS,
    COALESCE(CLX.MONTO_TOTAL, 0) AS MONTO_CLEARING,
    COALESCE(F.CANT_FIRMANTES, 0) AS CANT_FIRMANTES,
    COALESCE(PAP.PROM_SALDO_CTA_CTE, 0) AS SALDO_PROM_CTA_CTE,
    COALESCE(PAP.PROM_SALDO_AH_VISTA, 0) AS SALDO_PROM_AH_VISTA,
    COALESCE(PAP.PROM_SALDO_CDA, 0) AS SALDO_PROM_CDA

FROM BASE B
LEFT JOIN CTA_PASIVAS PA ON B.COD_PERSONA = PA.COD_PERSONA AND B.mes_anio = PA.mes_anio
LEFT JOIN CTA_PASIVAS_PROMEDIO PAP ON B.COD_PERSONA = PAP.COD_PERSONA AND B.mes_anio = PAP.mes_anio
LEFT JOIN SOBREGIROS SB ON B.COD_PERSONA = SB.COD_PERSONA AND B.mes_anio = SB.mes_anio
LEFT JOIN PRESTAMOS PR  ON B.COD_PERSONA = PR.COD_PERSONA AND B.mes_anio = PR.mes_anio
LEFT JOIN PGS PG        ON B.COD_PERSONA = PG.COD_PERSONA AND B.mes_anio = PG.mes_anio
LEFT JOIN CLEARING CLX  ON B.COD_PERSONA = CLX.COD_PERSONA AND B.mes_anio = CLX.mes_anio
LEFT JOIN FIRMANTES F   ON B.COD_PERSONA = F.COD_EMPRESA
where B.mes_anio>'2024-08'  and B.mes_anio<= FORMAT_DATETIME(DATE_TRUNC('MONTH', CURRENT_DATE), 'yyyy-MM') 
and b.COD_PERSONA is not null 
ORDER BY B.mes_anio ,SALDO_PROM_AH_VISTA desc


------- vw_ueno_cobro_salario
select * from vw_ueno_cobro_salario --- si me viene eel flag
where cod_persona = 690695 --- caigo en el rango correcto

select count(*),cod_persona from vw_ueno_cobro_salario--- sin duplciados
group by 2 
having(count(*)>1)

-------------vw_ueno_reintegro----------
select * from vw_ueno_reintegro
where cod_persona =690695 --- monto reintegro aprox

select count(*),cod_persona from vw_ueno_reintegro --- NO duplicado
group by 2 
having(count(*)>1)
---------------------------------------------
select * from vw_ueno_cda_activo
where cod_persona =690695

select count(*),cod_persona from vw_ueno_cda_activo --- NO duplicado
group by 2 
having(count(*)>1)
-----------------

select * from vw_ueno_pago_servicio
where cod_persona =690695


select count(*),cod_persona from vw_ueno_pago_servicio
group by 2 
having(count(*)>1)

--------------------------------------------- No 
select * from vw_ueno_tar_tc --no tiene daatos
where cod_persona =690695

select count(*),cod_persona from vw_ueno_tar_tc
group by 2 
having(count(*)>1)
-----------------------------------------
select * from vw_ueno_prestamo -- bien 
where cod_persona = 690695

select count(*),cod_persona from vw_ueno_prestamo
group by 2 
having(count(*)>1)
------------------------------------- No duplicados