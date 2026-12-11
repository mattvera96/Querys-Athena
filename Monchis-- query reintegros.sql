------ Query Reintefro para Press



select 
          DATE_FORMAT(DATE_TRUNC('month', origin_date), '%Y-%m') AS PERIODO,
          COUNT(distinct R.idempotency_key) cant_transacc,
          SUM(AMOUNT_COMPRA) as monto_compra,
          SUM(REINTEGRO) as monto_reintegro ,
          COUNT(distinct cod_persona)--,
         -- COUNT(DISTINCT CASE WHEN SUM(REINTEGRO) = max(tope_reintegro) THEN cod_persona ELSE NULL END) AS personas_al_tope_reintegro
    --  */
       
       from
                ( SELECT *,
                   json_extract_scalar(payload, '$.amount.currency') AS TIPO_MONEDA,
                   CAST(SPLIT(json_extract_scalar(payload, '$.amount.value'),'.')[1] AS INT) AS REINTEGRO, 
                   json_extract_scalar(payload, '$.metadata.limit_purchase_amount') as tope_compra,
                   json_extract_scalar(payload, '$.metadata.cashback_percentage') as porcentaje,
                   ((cast(json_extract_scalar(payload, '$.metadata.limit_purchase_amount') as bigint) * (cast( json_extract_scalar(payload, '$.metadata.cashback_percentage') as bigint)))/100) as tope_reintegro,
                   DATE(SUBSTRING(json_extract_scalar(payload, '$.created_at'),1,10)) AS DATE_DT, 
                   json_extract_scalar(payload, '$.customer_id') AS COD_PERSONA, 
                   json_extract_scalar(payload, '$.id') AS ID,
                   json_extract_scalar(payload, '$.metadata.promotionId') AS PROMOTION_ID,
                   json_extract_scalar(payload, '$.metadata.promotion_name') AS BOLSA, 
                   json_extract_scalar(payload, '$.metadata.store_name') AS COMERCIO,
                   json_extract_scalar(payload, '$.metadata.store_code') AS cod_COMERCIO,
                   CAST(json_extract_scalar(payload, '$.metadata.user_level') AS INTEGER) AS NIVEL,
                   json_extract_scalar(payload, '$.origin.data.account_code') AS COD_CUENTA,
                   json_extract_scalar(payload, '$.origin.data.amount.currency') AS TIPO_MONEDA_COMPRA,
                   CAST(SPLIT(json_extract_scalar(payload, '$.origin.data.amount.value'),'.')[1] AS INT)AS AMOUNT_COMPRA,
                   json_extract_scalar(payload, '$.origin.data.customer_code') AS origin_customer_code,
                   DATE(SUBSTRING( json_extract_scalar(payload, '$.origin.data.date'),1,10))  AS origin_date,
                   json_extract_scalar(payload, '$.origin.data.store_code') AS origin_store_code,
                   json_extract_scalar(payload, '$.origin.data.transaction_code') AS origin_transaction_code,
                   json_extract_scalar(payload, '$.origin.data.type') AS TIPO_PRODUCTO,
                   json_extract_scalar(payload, '$.origin.data.reference.branch_code') AS reference_branch_code,
                   json_extract_scalar(payload, '$.origin.data.reference.composite_id') AS reference_composite_id,
                   json_extract_scalar(payload, '$.origin.data.reference.friends_and_family') AS reference_friends_and_family,
                   CASE WHEN 
                   json_extract_scalar(payload, '$.origin.data.reference.reference_code') IS NULL 
                   THEN json_extract_scalar(payload, '$.origin.data.transaction_code') 
                   ELSE json_extract_scalar(payload, '$.origin.data.reference.reference_code') END  AS Nro_comprobante,
                   json_extract_scalar(payload, '$.origin.data.reference.type') AS reference_type,
                   DATE(SUBSTRING(json_extract_scalar(payload, '$.processedAt'),1,10))  AS processed_at,
                   json_extract_scalar(payload, '$.promotion_id') AS promotion_id_duplicate,
                   json_extract_scalar(payload, '$.source_type') AS TIPO_REINTEGRO,
                   json_extract_scalar(payload, '$.type') AS TIPO_TRANSACCION,
                   ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(payload, '$.id') ORDER BY partition_date DESC )  as ultima_version
                FROM  
                    ueno_staging.ueno_beneficios_cashbacks
                ) R

--WHERE Nro_comprobante IN ('3743515304')
WHERE --PROMOTION_ID LIKE ('99991') AND  
origin_date BETWEEN DATE'2024-08-01' AND DATE'2025-06-30' --TC_albirroja =  '1' '9768877' --AND cod_persona = '681653'
and upper (bolsa) like '%MONCHIS%'
and ultima_version = 1

group by 1
order by 1



-----query 2 transacciones

WITH
NIVEL AS (  (
SELECT DATE(A.partition_date)DATE_DT,COD_PERSONA,cast(LEVEL as bigint) AS NIVEL
FROM itti_staging.itti_loyalty_member_balance A 
LEFT JOIN (
            SELECT DISTINCT PERSON_CODE AS COD_PERSONA,GV_ID AS MEMBER_ID
            FROM UENO_STAGING.ueno_hup_api_customers 
) B 
ON A.member_id=B.member_id --AND  DATE(A.partition_date) =  DATE(B.partition_date)
WHERE date(partition_date) BETWEEN DATE '2024-08-01' AND DATE '2025-06-30'  
     )
),


---------------------------------------------------------------------------TRANSACCIONAL DE COMPRAS ------------------------------------------------------------------------------------
COD_PERSONA AS ( 
        SELECT DISTINCT COD_PERSONA,NRO_CUENTA 
        FROM ueno_staging.ueno_bankitti_ge_cta_clientes
        WHERE 1=1 
              AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-06-24'
              AND RELACION ='P'
),
DOCUMENTO AS (
        SELECT DISTINCT cod_persona,nro_documento,nom_completo
        FROM ueno_staging.ueno_bankitti_ba_personas A 
        WHERE 1=1 
               AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-06-24'
               --AND nro_documento = '324032'
),

TRX_TC_TD AS (
        SELECT 
               DATE(SUBSTRING(fec_operacion,1,10))  AS date_dt
               ,nro_comprobante
               ,cod_comercio as commerce_code
               ,nom_comercio as commerce_name
               ,'SOLOMUN & PISO 21' AS COMERCIO
               ,cod_autorizacion
               ,imp_mon_movimiento AS amount
               ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
                ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'debito' ELSE 'credito' END tipo_tarjeta 
               ,cod_ica_adquiriente
               ,mcc
        FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A 
        WHERE date(SUBSTRING(fec_operacion,1,10))  BETWEEN DATE '2024-08-01' AND DATE '2025-06-30'  
              AND cod_ica_adquiriente IN ('34038','1863') 
              AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO') --,'DEV. CONSUMO CONTADO'
              AND a.nro_cuenta = a.cta_externa 
              --AND a.mcc='4121' -- MUV
              --AND a.mcc='5399' -- Monchis
              AND CAST(cod_comercio AS bigint) IN (253974,000000000000060,000000000253974,6767727,900000009000135,6767974,6782924,6762322) 
              --  AND CAST(cod_comercio AS bigint) IN (900000009000137,6757017,7305667,82002)
),
CRUCE AS (
            SELECT date_dt
                   ,nro_comprobante
                   ,CAST( commerce_code AS bigint ) commerce_code
                   ,commerce_name
                   ,COMERCIO
                   ,cod_autorizacion
                   ,CAST(split(amount, ',')[1] AS INT) amount 
                   ,A.nro_cuenta
                   ,C.cod_persona
                   ,nro_documento
                   ,nom_completo
                   ,tipo_tarjeta
                   ,cod_ica_adquiriente
                   ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY tipo_tarjeta,b.COD_PERSONA ORDER BY date_dt ASC)) = 1 THEN 1 ELSE 0 END  PRIMERA_COMPRA
            FROM TRX_TC_TD A
            LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
            LEFT JOIN DOCUMENTO C ON C.COD_PERSONA = B.COD_PERSONA
            WHERE 1=1 
            ORDER BY COD_PERSONA ASC ,DATE_DT ASC
)

select  
        -- *
    -- /*
        DATE_FORMAT(DATE_TRUNC('month', date_dt), '%Y-%m') AS PERIODO,
        SUM(amount) as VENTA ,
        count(distinct cod_persona) as CLIENTES,
        count(distinct nro_comprobante) as TRX,
        SUM(PRIMERA_COMPRA) AS PRIMERA_COMPRA,
        SUM(amount)/count(distinct nro_comprobante) TKT_PROM,
        SUM(amount)/count(distinct cod_persona) EXPENDING,
        count(distinct nro_comprobante)/count(distinct cod_persona) as TRX_CLIENTE--,

        
    --   */
    
from  cruce 
group by 1
ORDER BY 1

    

------------------------------------------------------------------------------------MONCHIS 6762322
  SELECT 
                distinct mcc
        FROM ueno_staging.ueno_bankitti_ah_con_dia_det A 
        WHERE date(SUBSTRING(fec_operacion,1,10))  BETWEEN DATE '2024-08-01' AND DATE '2025-04-30'  
              AND cod_ica_adquiriente IN ('34038','1863') 
              AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO') --,'DEV. CONSUMO CONTADO'
              AND a.nro_cuenta = a.cta_externa 
              AND a.mcc in ('4121','5964')-- MUV
              --AND a.mcc in ('5399',5814) -- Monchis
              --AND CAST(cod_comercio AS bigint) IN (253974,000000000253974,000000000000060,000000000253974,6767727,900000009000135,6767974,6782924,6762322) 
               AND CAST(cod_comercio AS bigint) IN (900000009000137,6757017,7305667,82002)--6757017,82002,900000009000137
			   
			   
WITH cashback_detalle AS (
  SELECT 
    DATE_TRUNC('month', DATE(SUBSTRING(json_extract_scalar(payload, '$.origin.data.date'),1,10))) AS periodo,
    json_extract_scalar(payload, '$.customer_id') AS cod_persona,
    CAST(SPLIT(json_extract_scalar(payload, '$.amount.value'),'.')[1] AS INT) AS reintegro,
    ((CAST(json_extract_scalar(payload, '$.metadata.limit_purchase_amount') AS bigint) * 
      CAST(json_extract_scalar(payload, '$.metadata.cashback_percentage') AS bigint)) / 100) AS tope_reintegro,
    ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(payload, '$.id') ORDER BY partition_date DESC ) AS ultima_version
  FROM ueno_staging.ueno_beneficios_cashbacks
  WHERE UPPER(json_extract_scalar(payload, '$.metadata.promotion_name')) LIKE '%MONCHIS%'
)

, resumen_persona_periodo AS (
  SELECT 
    periodo,
    cod_persona,
    SUM(reintegro) AS total_reintegro,
    MAX(tope_reintegro) AS tope_reintegro
  FROM cashback_detalle
  WHERE ultima_version = 1
  GROUP BY periodo, cod_persona
)

SELECT 
  DATE_FORMAT(periodo, '%Y-%m') AS PERIODO,
  COUNT(DISTINCT cod_persona) AS total_personas,
  COUNT(DISTINCT CASE WHEN total_reintegro >= tope_reintegro THEN cod_persona END) AS personas_al_tope_reintegro
FROM resumen_persona_periodo
GROUP BY 1
ORDER BY 1;



 SELECT 
               max(DATE(SUBSTRING(fec_operacion,1,10)))  AS date_dt
              
        FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A 
        WHERE date(SUBSTRING(fec_operacion,1,10))  BETWEEN DATE '2024-08-01' AND DATE '2025-06-30'  
              AND cod_ica_adquiriente IN ('34038','1863') 
              AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO') --,'DEV. CONSUMO CONTADO'
              AND a.nro_cuenta = a.cta_externa 
              AND CAST(cod_comercio AS bigint) IN (253974,000000000000060,000000000253974,6767727,900000009000135,6767974,6782924,6762322) 			   