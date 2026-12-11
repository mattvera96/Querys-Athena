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
       and cod_persona='690695'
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
    and cod_persona='690695'
      AND ESTADO_COD <> 'C'
    GROUP BY 1,2
)
SELECT * 
FROM CTA_PASIVAS PA 
LEFT JOIN CTA_PASIVAS_PROMEDIO PAP ON PA.COD_PERSONA = PAP.COD_PERSONA AND PA.mes_anio = PAP.mes_anio
--WHERE PA.mes_anio='2024-07'


-----
                      
  
    
    

    
    
    
   WITH cuentas_personas AS (
    SELECT nro_cuenta, cod_persona
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
    WHERE relacion = 'P' and COD_PERSONA='9531113'
      AND partition_date = (SELECT MAX(partition_date) FROM ueno_staging.ueno_bankitti_ge_cta_clientes)
),

mov_base AS (
    SELECT 
        'CC' AS origen,
        cc.fecha,
        cc.cod_usuario,
        cc.usu_insercion,
        cc.nro_cuenta,
        TRY_CAST(cc.monto AS bigint) AS monto,
        cc.nro_documento AS trx,
        cc.concepto,
        cc.cod_tra_padre,
        cc.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_cc_movimientos_his cc
    JOIN cuentas_personas cp ON cc.nro_cuenta = cp.nro_cuenta
    WHERE cc.cod_tra_padre IN ('380', '8590', '3388')
      AND cc.cod_transaccion IN ('602', '8590')
      AND parse_datetime(cc.fecha, 'yyyy-MM-dd HH:mm:ss') > TIMESTAMP '2025-02-01 00:00:00'
      AND (cc.cod_banco IS NULL OR cc.cod_banco = '107')
      AND cp.cod_persona NOT IN ('8282560','8282614','462354','9583103')

    UNION ALL

    SELECT 
        'AH' AS origen,
        ah.fecha,
        ah.cod_usuario,
        ah.usu_insercion,
        ah.nro_cuenta,
        TRY_CAST(ah.monto AS bigint) AS monto,
        ah.nro_documento4 AS trx,
        ah.concepto,
        ah.cod_tra_padre,
        ah.cod_transaccion,
        cp.cod_persona
    FROM ueno_staging.ueno_bankitti_ah_movimientos_his ah
    JOIN cuentas_personas cp ON ah.nro_cuenta = cp.nro_cuenta
    WHERE ah.cod_tra_padre IN ('380', '8590', '3388')
      AND ah.cod_transaccion IN ('602', '8590')
      AND parse_datetime(ah.fecha, 'yyyy-MM-dd HH:mm:ss') > TIMESTAMP '2025-02-01 00:00:00'
      AND (ah.cod_banco IS NULL OR ah.cod_banco = '107')
      AND cp.cod_persona NOT IN ('8282560','8282614','462354','9583103')
),

movimientos AS (
    SELECT 
        DATE_FORMAT(PARSE_DATETIME(fecha, 'yyyy-MM-dd HH:mm:ss'), '%Y.%m') AS anio_mes,
        cod_persona,
        TRY_CAST(monto AS bigint) AS monto,
        CASE 
            WHEN cod_tra_padre = '3388' AND cod_transaccion = '602' THEN 'Upay'
            WHEN cod_tra_padre IN ('380', '8590') AND cod_transaccion IN ('602', '8590') THEN 'Infonet'
            ELSE 'Otros'
        END AS procesadora
    FROM mov_base
)

SELECT 
    anio_mes,
    cod_persona,
    procesadora,
    SUM(monto) AS total_monto
FROM movimientos
GROUP BY anio_mes, cod_persona, procesadora
ORDER BY anio_mes DESC, cod_persona, procesadora;
 
    
    
    
    
    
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
        COMERCIO_BRAND_COD,
        ARRAY_JOIN(ARRAY_AGG(DISTINCT COMERCIO_BRAND_DESC), ', ') AS BRAND_DESC
        
    FROM ADHOC_STAGING.ITTI_LOYALTY_COMERCIOS_BACKOFFICE_GSHEET
    WHERE DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
    GROUP BY COMERCIO_RUC,comercio_brand_cod
),
PERSONAS AS (
    SELECT
        DISTINCT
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
BRAND_PROMOCION (
    SELECT DISTINCT
        DATE_FORMAT(p.ts_fecha_inicio, '%Y-%m') AS anio_mes,
        s.id_marca
    FROM ueno_common.stk_ben_promocion p
    INNER JOIN ueno_common.stk_ben_comercio s
        ON p.id_promocion = s.id_promocion
    WHERE DATE_FORMAT(p.ts_fecha_inicio, '%Y-%m') = DATE_FORMAT(p.ts_fecha_fin, '%Y-%m')
          AND DATE(p.PARTITION_DATE) IN (SELECT FECHA FROM FECHA_FILTRO)
 )
select * from Base
join BRAND_PROMOCION




select * from ueno_common.stk_ben_comercio


select distinct id_comercio,desc_nombre_marca ,desc_nombre_comercio
 from ueno_common.stk_ben_comercio store
inner join (select id_promocion from ueno_common.stk_ben_promocion where month(ts_fecha_inicio)= month(current_date) and month(ts_fecha_fin)=month(current_date) and partition_date='2025-07-29' )prom_vig on store.id_promocion= prom_vig.id_promocion
WHERE partition_date='2025-07-29'  


 SELECT DISTINCT
        COMERCIO_RUC,
        ARRAY_JOIN(ARRAY_AGG(DISTINCT COMERCIO_BRAND_DESC), ', ') AS BRAND_DESC
    FROM ADHOC_STAGING.ITTI_LOYALTY_COMERCIOS_BACKOFFICE_GSHEET
    WHERE DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
    GROUP BY COMERCIO_RUC
    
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
      and COD_PERSONA='690695'
    GROUP BY 1,2
),



    SELECT 
        *
    FROM UENO_COMMON.STK_CARTERA_PASIVA
    WHERE DATE(PARTITION_DATE) >=date'2025-07-01'
      AND ESTADO_COD <> 'C'
      and COD_PERSONA='690695'
      and marca='AHORRO'
      
      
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
      and COD_PERSONA='690695'
    GROUP BY 1,2
