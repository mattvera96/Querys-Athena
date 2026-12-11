
-------% DE REINTEGRO EN MENOS DE 10 MINUTOS---------------------------------------

SELECT 
    DATE(DATE_TRUNC('MONTH', COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR), (f.ts_fecha_compra - INTERVAL '3' HOUR)))) AS periodo_mes,
    COUNT(*) AS total_reintegros,
    SUM(CASE 
        WHEN date_diff('minute', f.ts_fecha_compra, f.ts_fecha_estado_confirmacion) < 10 THEN 1 
        ELSE 0 
    END) AS cantidad_menos_10min,
    CAST(SUM(CASE 
        WHEN date_diff('minute', f.ts_fecha_compra, f.ts_fecha_estado_confirmacion) < 10 THEN 1 
        ELSE 0 
    END) AS DOUBLE) / CAST(COUNT(*) AS DOUBLE) * 100 AS porcentaje_cumplimiento

FROM ueno_common.fact_ben_reintegro f
WHERE 1=1
   AND COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR ), (f.ts_fecha_compra - INTERVAL '3' HOUR )) >= DATE '2025-01-01'
   AND DATE(partition_date) >= DATE '2025-01-01'
   AND flag_reversado = false
   AND  desc_tipo_fuente='ORIGINAL'
GROUP BY 
    1 
ORDER BY 
    1;


----------------CANTIDAD DE REINTEGRO POR TIPO DE REINTEGRO (AUTOMATICO,MANUAL,REPROCESO)


SELECT 
    DATE(DATE_TRUNC('MONTH', COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR), (f.ts_fecha_compra - INTERVAL '3' HOUR)))) AS periodo_mes,
    desc_tipo_fuente,
    COUNT(*) AS total_reintegros
FROM ueno_common.fact_ben_reintegro f
WHERE 1=1
   AND COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR ), (f.ts_fecha_compra - INTERVAL '3' HOUR )) >= DATE '2025-01-01'
   AND DATE(partition_date) >= DATE '2025-01-01'
   AND flag_reversado = false
GROUP BY 
    1 ,2-- Agrupa por la primera columna (periodo_mes)
ORDER BY 
    1;

---------------COMPRADORES MES-------------------------------------------------------------------
   SELECT
        CAST(DATE_TRUNC('month', DATE(SUBSTRING(fec_operacion,1,10))) AS DATE) as periodo_mes,
        COUNT(DISTINCT c.cod_persona) AS cantidad_compradores 
    FROM ueno_staging.ueno_tarjetas_ah_con_dia_det a
   LEFT JOIN ueno_staging.ueno_bankitti_ge_cta_clientes c 
      ON CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END = c.nro_cuenta 
        AND DATE(c.partition_date)=DATE (CURRENT_DATE - INTERVAL '5' DAY) AND c.relacion = 'P'
    WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN DATE '2025-01-01' AND current_date 
      AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO')
    GROUP BY 1 
  
---------- Cantidad de usuarios Reintegrando------- 
   
SELECT 
    DATE(DATE_TRUNC('MONTH', COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR), (f.ts_fecha_compra - INTERVAL '3' HOUR)))) AS periodo_mes,
   COUNT(DISTINCT cod_persona) AS cantidad_compradores 

FROM ueno_common.fact_ben_reintegro f
WHERE 1=1
   AND COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR ), (f.ts_fecha_compra - INTERVAL '3' HOUR )) >= DATE '2025-01-01'
   AND DATE(partition_date) >= DATE '2025-01-01'
   AND flag_reversado = false
  -- AND  desc_tipo_fuente='ORIGINAL'
GROUP BY 
    1 
ORDER BY 
    1;

-----------------------------------------------------------------------------------------------

with ueno_hup_api_customers_tmp as (
    SELECT DISTINCT
        PERSON_CODE AS COD_PERSONA,
        trim(GV_ID) AS MEMBER_ID
    FROM "AwsDataCatalog"."ueno_staging"."ueno_hup_api_customers"
)
SELECT 
    SUBSTRING(A.partition_date, 1, 7) as dt_periodo,
    date(A.partition_date) as dt_fecha,
    '1' AS cod_kpi,
    'CLIENTE ACTIVO' AS desc_kpi,
    COUNT(DISTINCT B.COD_PERSONA) as kpi,
    'CLIENTE' as desc_unidad,
    A.partition_date
FROM "AwsDataCatalog"."itti_staging"."itti_loyalty_member_balance" A 
LEFT JOIN ueno_hup_api_customers_tmp B 
    ON A.member_id = B.member_id 
WHERE A.partition_date IN (
    -- Esta subquery busca la ÚLTIMA fecha disponible de CADA mes del 2025
    SELECT MAX(partition_date)
    FROM "AwsDataCatalog"."itti_staging"."itti_loyalty_member_balance"
    WHERE SUBSTRING(partition_date, 1, 4) = '2025'
    GROUP BY SUBSTRING(partition_date, 1, 7)
)
GROUP BY 
    SUBSTRING(A.partition_date, 1, 7),
    date(A.partition_date),
    A.partition_date
ORDER BY 1 DESC;


----------Usuatios con balance positivo en el mes
select count(distinct member_id),month(cast(partition_date as date )) as mes FROM "AwsDataCatalog"."itti_staging"."itti_loyalty_member_balance"  
where cast( balance as int) >0 
group by 2
-------CLIENTES Reintegrando PRIMERA VEZ-------


SELECT
DATE_FORMAT((ts_fecha_reintegro - INTERVAL '3' HOUR), '%Y-%m') AS PERIODO
,desc_categoria_promocion AS BOLSA
,COUNT(DISTINCT cod_persona) AS CLIENTES
    ,COUNT(*) TRX
    ,SUM(TRY_CAST(fc_monto_compra_lc AS bigint))  AS MONTO_COMPRA
    ,SUM(CAST(fc_monto_reintegro_lc AS bigint)) MONTO_REINTEGRO
FROM "AwsDataCatalog"."ueno_common"."fact_ben_reintegro"
WHERE 1=1
AND DATE(ts_fecha_reintegro - INTERVAL '3' HOUR) BETWEEN DATE '2025-01-01' AND DATE '2025-11-30'
AND id_promocion IN ('99991') -- REINTEGRO PRIMERA COMPRA
AND desc_medio_pago NOT IN ('TD', 'QR')
GROUP BY 1,2

--------Clientes Multirubro

WITH 
----TRANSACCIONAL DE TARJETA CREDITO Y DEBITO ----
TRX_TC_TD AS (
        SELECT 
              DATE(SUBSTRING(fec_operacion,1,10)) AS date_dt 
              ,substring(fec_operacion,1,7) as dt_periodo
              ,nro_comprobante
              ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
              ,MCC 
        FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det"  A 
        WHERE 1=1 
            AND cast( A.partition_date as date) >=  date('2025-01-01')            
            AND DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN DATE_TRUNC('month', date('2025-01-01')) AND  date('2025-11-30')
            AND cod_ica_adquiriente IN ('1863','34038') --( DINELCO 19696,BANCARD 1863, UPAY 34038 ) 
            AND a.des_movimiento  NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO') --701,801,901
),

CRUCE AS (
SELECT dt_periodo 
       ,MONTH(date_dt) MES
       ,B.cod_persona 
       ,COUNT(DISTINCT MCC) CATEGORIAS
       , max(date_dt) date_dt
FROM TRX_TC_TD A
LEFT JOIN "AwsDataCatalog"."ueno_common"."rel_persona_cuenta"  B ON A.NRO_CUENTA = cast(B.cod_nro_cuenta as varchar) AND cod_relacion = 'P'
GROUP BY 1,2,3
)

SELECT dt_periodo 
        , max(date_dt) as dt_fecha
        , '7' as cod_kpi
        , 'CLIENTE CON DIVERSIDAD' desc_kpi
        , 'CLIENTE' as desc_unidad
        , COUNT(DISTINCT COD_PERSONA) kpi 
        , '2025-11-27' as partition_date
FROM CRUCE A  
WHERE 1=1
      AND CATEGORIAS >= 4
GROUP BY 1,3,4,5,7


----------------churn-------------------------------
WITH TRX_TC_TD AS (
    -- 1. Limpieza de Transacciones (Igual que tu lógica original)
    SELECT 
        DATE(SUBSTRING(fec_operacion,1,10)) AS date_dt,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det"  A 
    WHERE 1=1 
      AND cast(A.partition_date as date) >= date('2025-01-01')
      -- Filtramos todo el rango de fechas de una vez
      AND DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN date('2024-11-01') AND date('2025-11-30')
      AND cod_ica_adquiriente IN ('1863','34038') 
      AND a.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO') 
),
USUARIOS_ACTIVOS_MES AS (
    -- 2. Obtenemos los usuarios únicos por mes (MAU)
    SELECT DISTINCT 
        DATE_TRUNC('month', A.date_dt) AS mes_actual,
        B.cod_persona 
    FROM TRX_TC_TD A
    INNER JOIN "AwsDataCatalog"."ueno_common"."rel_persona_cuenta" B 
        ON A.nro_cuenta = cast(B.cod_nro_cuenta as varchar) 
        AND B.cod_relacion = 'P'
),
CALCULO_CHURN AS (
    -- 3. Hacemos el cruce: Mes Anterior (Base) vs Mes Siguiente (Retención)
    -- Si alguien estaba en el Mes Anterior (T1) y NO está en el Siguiente (T2), es Churn.
    SELECT 
        -- El periodo reportado será el mes donde ocurre la fuga (Mes Siguiente)
        DATE_ADD('month', 1, T1.mes_actual) AS mes_reporte,
        COUNT(DISTINCT T1.cod_persona) AS clientes_base_mes_anterior,
        COUNT(DISTINCT CASE WHEN T2.cod_persona IS NULL THEN T1.cod_persona END) AS clientes_fuga
    FROM USUARIOS_ACTIVOS_MES T1
    LEFT JOIN USUARIOS_ACTIVOS_MES T2 
        ON T1.cod_persona = T2.cod_persona 
        AND T2.mes_actual = DATE_ADD('month', 1, T1.mes_actual) -- Join con el mes siguiente
    -- Excluimos el último mes del set como base, porque no tenemos datos del futuro para comparar
    WHERE DATE_ADD('month', 1, T1.mes_actual) <= date('2025-11-30') 
    GROUP BY 1
)
SELECT 
    SUBSTRING(CAST(mes_reporte AS VARCHAR), 1, 7) AS dt_periodo,
    mes_reporte AS dt_fecha, 
    '8' AS cod_kpi,
    'RATIO CHURN' AS desc_kpi,
    'RATIO' AS desc_unidad,
    -- Cálculo del ratio: Fugados / Base anterior
    CAST(clientes_fuga AS DECIMAL(38,10)) / NULLIF(CAST(clientes_base_mes_anterior AS DECIMAL(38,10)), 0)*100 AS kpi,
    '2025-11-27' AS partition_date
FROM CALCULO_CHURN
ORDER BY 1 ASC;


--------CLIENTES MULTI EMPRESA GV --------C
WITH 
COD_PERSONA AS (
    SELECT DISTINCT COD_PERSONA, NRO_CUENTA 
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE 1=1 
      AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-10-31'  
      AND RELACION ='P'
),

TRX_TC_TD AS (
     SELECT
        DATE(SUBSTRING(fec_operacion,1,10)) AS date_dt
        ,CASE 
            WHEN upper(nom_comercio) LIKE '%MONCHIS%' THEN 'MONCHIS'
            WHEN upper(nom_comercio) LIKE '%MUV%' THEN 'MUV'
            WHEN upper(nom_comercio) LIKE '%PUKA%' THEN 'PUKA'
            WHEN upper(nom_comercio) LIKE '%UELA%' THEN 'UELA'
            WHEN upper(nom_comercio) LIKE '%CONTO%' THEN 'CONTO'
            WHEN upper(nom_comercio) LIKE '%TUTI%' THEN 'TUTI'
            WHEN upper(nom_comercio) LIKE '%HENDYLA%' THEN 'HENDYLA'
            WHEN upper(nom_comercio) LIKE '%TICKETEA%' THEN 'TICKETEA'
            WHEN upper(nom_comercio) LIKE '%BAR NACIONAL%' THEN 'BAR NACIONAL'
            ELSE 'OTRO' 
         END AS grupo_comercio
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
     FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A
     WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN DATE '2025-01-01' AND DATE '2025-10-31' 
       AND cod_ica_adquiriente IN ('1863','34038')
       AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO')
       AND cod_movimiento != '801'
       AND (
            upper(nom_comercio) LIKE '%MONCHIS%' 
            OR upper(nom_comercio) LIKE '%MUV%' 
            OR upper(nom_comercio) LIKE '%PUKA%' 
            OR upper(nom_comercio) LIKE '%UELA%' 
            OR upper(nom_comercio) LIKE '%CONTO%' 
            OR upper(nom_comercio) LIKE '%TUTI%' 
            OR upper(nom_comercio) LIKE '%HENDYLA%' 
            OR upper(nom_comercio) LIKE '%TICKETEA%' 
            OR upper(nom_comercio) LIKE '%BAR NACIONAL%'
       )
),

CRUCE AS (
    SELECT 
        SUBSTRING(CAST(TRX_TC_TD.date_dt AS VARCHAR), 1, 7) AS periodo, 
        TRX_TC_TD.grupo_comercio,
        COD_PERSONA.cod_persona
    FROM TRX_TC_TD
    INNER JOIN COD_PERSONA ON TRX_TC_TD.nro_cuenta = COD_PERSONA.nro_cuenta
),

CLIENTES_CUMPLIDORES AS (
    SELECT 
        periodo,
        cod_persona
    FROM CRUCE
    GROUP BY 1, 2
    HAVING COUNT(DISTINCT grupo_comercio) >= 3
)
SELECT 
    periodo,
    COUNT(DISTINCT cod_persona) AS cantidad_clientes
FROM CLIENTES_CUMPLIDORES
where periodo IN ('2025-10', '2025-09', '2025-01')
GROUP BY periodo
ORDER BY periodo DESC





















--select * from ueno_common.fact_ben_reintegro where  cod_persona = '690695' and flag_reversado = false  order by ts_fecha_compra desc