with
COD_PERSONA AS (
        SELECT DISTINCT COD_PERSONA,NRO_CUENTA
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE 1=1
       AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-10-05'
       AND RELACION ='P'
       --and cod_persona = '709212'
),
DOCUMENTO AS (
    SELECT DISTINCT cod_persona,nro_documento,nom_completo
    FROM ueno_staging.ueno_bankitti_ba_personas A
    WHERE 1=1
       AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-10-05'
),
TRX_TC_TD AS (
    SELECT
        DATE(SUBSTRING(fec_operacion,1,10)) AS date_dt
        ,nro_comprobante
        ,cod_comercio as commerce_code
        ,nom_comercio as commerce_name
        ,'BIGGIE FARMA' AS COMERCIO
        ,cod_autorizacion
        ,imp_mon_movimiento AS amount
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'debito' ELSE 'credito' END tipo_tarjeta
        ,cod_ica_adquiriente
        ,CASE
        WHEN cod_ica_adquiriente = '34038' THEN 'UPAY'
        WHEN cod_ica_adquiriente = '1863' THEN 'INFONET'
        WHEN cod_ica_adquiriente = '19696' THEN 'BEPSA'
        ELSE 'OTROS'
        END AS PROCESADORA
        FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A
        WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN date_add('day', -31, current_date - interval '1' day) AND (current_date - interval '1' day)
        AND cod_ica_adquiriente IN ('1863','34038')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO')
        AND cast(imp_mon_movimiento as decimal(38,2)) >= 20000 --en moneda local
        and a.nro_cuenta <> a.cta_externa
),
CRUCE AS (
      SELECT date_dt
          ,nro_comprobante
          ,CAST( commerce_code AS bigint ) commerce_code
          ,commerce_name
          ,COMERCIO
          ,nro_documento
          ,PROCESADORA
          ,cod_autorizacion
          ,CAST(split(amount, ',')[1] AS INT) amount
          ,A.nro_cuenta
          ,C.cod_persona
          ,nom_completo
          ,tipo_tarjeta
          ,cod_ica_adquiriente
      FROM TRX_TC_TD A
      LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
      LEFT JOIN DOCUMENTO C ON C.COD_PERSONA = B.COD_PERSONA
      WHERE 1=1
)
SELECT
date_dt,
nro_documento,
cod_persona,
nro_comprobante,
commerce_name as COMERCIO,
commerce_code as codigo_comercio,
amount as MONTO_DE_COMPRA,
nro_documento,
tipo_tarjeta,
PROCESADORA,
cod_ica_adquiriente
FROM CRUCE
WHERE cod_persona = '10328924'
