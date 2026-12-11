-----Entregable---
---Tabla promotion-----

--- Promotion Proceesss-----

WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date
  FROM ueno_beneficios_promotions
),

-- Extraer calculates + nivel de fidelidad
calculates AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    json_extract_scalar(p, '$.description') AS description,
    json_extract_scalar(p, '$.promotion_type') AS promotion_type,
    CAST(json_extract_scalar(calc, '$.value') AS INT) AS nivel,
    CAST(json_extract_scalar(calc, '$.result.percentage') AS DECIMAL(5,2)) AS porcentaje,
    CAST(json_extract_scalar(calc, '$.result.limitPurchaseAmount') AS DECIMAL(20,2)) AS tope_compra,
    CAST(json_extract_scalar(calc, '$.result.limitAccumulatedAmount') AS DECIMAL(20,2)) AS monto_maximo,
    json_extract_scalar(p, '$.configuration.attachment.target') AS attachment_target,
    json_extract(p, '$.configuration.attachment.included_ids') AS included_ids_raw,
    json_extract_scalar(p, '$.idempotency_key') AS idempotency_key,
    json_extract_scalar(p, '$.loyalty_id') AS loyalty_id,
    json_extract_scalar(p, '$.is_active') AS is_active,
    json_extract_scalar(p, '$.deleted_at') AS deleted_at,
    json_extract_scalar(p, '$.updated_at') AS updated_at,
    partition_date,
  -- Vigencia
  json_extract_scalar(p, '$.configuration.valid.startDate') AS start_date,
  json_extract_scalar(p, '$.configuration.valid.endDate') AS end_date,

  -- Reglas (extracto como JSON)
  json_extract(p, '$.configuration.input') AS input_rules,
  json_extract(p, '$.configuration.outputs') AS outputs_rules,
  json_extract(p, '$.configuration.attachment') AS input_rules
  FROM parsed
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.outputs') AS ARRAY<JSON>)) AS t(output)
  CROSS JOIN UNNEST(CAST(json_extract(output, '$.calculates') AS ARRAY<JSON>)) AS t2(calc)
   --WHERE ultima_version = 1   
),

-- Explode los store_id o brand_id por fila
exploded_ids AS (
  SELECT
    promotion_id,
    promotion_name,
    description,
    promotion_type,
    nivel,
    porcentaje,
    tope_compra,
    monto_maximo,
    attachment_target,
    start_date,
    end_date,
    updated_at,
    CASE WHEN attachment_target = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END AS store_id,
    CASE WHEN attachment_target = 'STORE_BRAND' THEN json_extract_scalar(id, '$') ELSE NULL END AS brand_id,
    is_active,
    partition_date
  FROM calculates
  CROSS JOIN UNNEST(CAST(included_ids_raw AS ARRAY<JSON>)) AS t(id)
)--,


SELECT 15
  e.*
FROM exploded_ids e
WHERE nivel IS NOT NULL --and promotion_id= '2qxGZNQMgkX8opqHky5jnik4mIs'
--and updated_at='2025-03-12T19:40:24.857Z' and partition_date='2025-03-12'
order by promotion_id, store_id, nivel,partition_date desc
 ----- tabla pre--- procesada
 --------------------------------------------Store-----------------------
 
 SELECT  
      json_extract_scalar(payload, '$.id') AS store_id,
      json_extract_scalar(payload, '$.name') AS store_name,
      json_extract_scalar(payload, '$.storeCode') AS store_code,
      json_extract_scalar(payload, '$.brandId') AS brand_id,
      json_extract_scalar(payload, '$.brandName') AS brand_name,
      CAST(json_extract_scalar(payload, '$.active') AS boolean) AS active,
      json_extract_scalar(payload, '$.acquirerId') AS acquirer_id,
      json_extract_scalar(payload, '$.processorId') AS processor_id,
      json_extract_scalar(payload, '$.franchiseCode') AS franchise_code,
      json_extract_scalar(payload, '$.franchiseId') AS franchise_id,
      json_extract_scalar(payload, '$.switchCode') AS switch_code,
      json_extract_scalar(payload, '$.compositeIds.QR') AS composite_id_qr,
      json_extract_scalar(payload, '$.compositeIds.TD') AS composite_id_td,
      json_extract_scalar(payload, '$.compositeIds.TC') AS composite_id_tc,
      payload
  FROM ueno_staging.ueno_beneficios_stores
  -----------------------------------------------------
  SELECT
  -- Raíz
  json_extract_scalar(payload, '$.id') AS cashback_id,
  json_extract_scalar(payload, '$.type') AS cashback_type,
  json_extract_scalar(payload, '$.promotion_id') AS promotion_id,
  json_extract_scalar(payload, '$.customer_id') AS customer_id,
  json_extract_scalar(payload, '$.created_at') AS created_at,
  json_extract_scalar(payload, '$.processedAt') AS processed_at,
  json_extract_scalar(payload, '$.source_type') AS source_type,

  -- amount
  json_extract_scalar(payload, '$.amount.currency') AS cashback_currency,
  CAST(json_extract_scalar(payload, '$.amount.value') AS real) AS cashback_value,

  -- metadata
  CAST(json_extract_scalar(payload, '$.metadata.cashback_percentage') AS int) AS cashback_percentage,
  CAST(json_extract_scalar(payload, '$.metadata.accumulated_pre_cashback') AS real) AS accumulated_pre_cashback,
  CAST(json_extract_scalar(payload, '$.metadata.accumulated_post_cashback') AS real) AS accumulated_post_cashback,
  CAST(json_extract_scalar(payload, '$.metadata.limit_accumulated_amount') AS real) AS limit_accumulated_amount,
  CAST(json_extract_scalar(payload, '$.metadata.limit_purchase_amount') AS real) AS limit_purchase_amount,
  json_extract_scalar(payload, '$.metadata.promotionId') AS metadata_promotion_id,
  json_extract_scalar(payload, '$.metadata.promotion_name') AS metadata_promotion_name,
  json_extract_scalar(payload, '$.metadata.store_name') AS metadata_store_name,
  CAST(json_extract_scalar(payload, '$.metadata.user_level') AS int) AS user_level,

  -- origin > data
  json_extract_scalar(payload, '$.origin.type') AS origin_type,
  json_extract_scalar(payload, '$.origin.data.account_code') AS account_code,
  json_extract_scalar(payload, '$.origin.data.customer_code') AS customer_code,
  json_extract_scalar(payload, '$.origin.data.date') AS transaction_date,
  json_extract_scalar(payload, '$.origin.data.type') AS transaction_type,
  json_extract_scalar(payload, '$.origin.data.transaction_code') AS transaction_code,
  json_extract_scalar(payload, '$.origin.data.store_code') AS store_code,
  json_extract_scalar(payload, '$.origin.data.reference.composite_id') AS composite_id,
  json_extract_scalar(payload, '$.origin.data.reference.store_name') AS transaction_store_name,
  CAST(json_extract_scalar(payload, '$.origin.data.amount.value') AS real) AS transaction_amount,
  json_extract_scalar(payload, '$.origin.data.amount.currency') AS transaction_currency,
  CAST(json_extract_scalar(payload, '$.origin.data.reference.friends_and_family') AS boolean) AS friends_and_family

FROM ueno_beneficios_cashbacks where json_extract_scalar(payload, '$.metadata.promotionId')= '2qx65QyiXTV7VEPWibWC4HdvgAV'
 and  json_extract_scalar(payload, '$.id')='2sLf07FDvzjWCANkAOUqZdHYFMh'
--where 
limit 10


--revisar particiones ---- reunion -- con kev y marcela

 ---a mediados de marzo --- promociones por rango de vigencia--que es un array----
 -----
 
 --15/marzo/  tomo pór fecha de particion 
 ----2xjGVogaJQuNxxu7Zuf2nAOJsOe
 --faltaria sumar--global_config  valor actual null Julio promociones bolsa global
--- 
 WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,
    json_extract_scalar(payload, '$.id') AS promotion_id,
    TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
    ROW_NUMBER() OVER (
      PARTITION BY json_extract_scalar(payload, '$.id') 
      ORDER BY partition_date DESC, 
               TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
    ) AS ultima_version
  FROM ueno_beneficios_promotions
),

-- Extraer calculates + nivel de fidelidad
calculates AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    CAST(json_extract_scalar(calc, '$.value') AS INT) AS nivel,
    CAST(json_extract_scalar(calc, '$.result.percentage') AS DECIMAL(5,2)) AS porcentaje,
    CAST(json_extract_scalar(calc, '$.result.limitPurchaseAmount') AS DECIMAL(20,2)) AS tope_compra,
    CAST(json_extract_scalar(calc, '$.result.limitAccumulatedAmount') AS DECIMAL(20,2)) AS monto_maximo,
    json_extract_scalar(p, '$.configuration.attachment.target') AS attachment_target,
    json_extract(p, '$.configuration.attachment.included_ids') AS included_ids_raw
  FROM parsed
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.outputs') AS ARRAY<JSON>)) AS t(output)
  CROSS JOIN UNNEST(CAST(json_extract(output, '$.calculates') AS ARRAY<JSON>)) AS t2(calc)
   WHERE ultima_version = 1   
),

-- Explode los store_id o brand_id por fila
exploded_ids AS (
  SELECT
    promotion_id,
    promotion_name,
    nivel,
    porcentaje,
    tope_compra,
    monto_maximo,
    attachment_target,
    json_extract_scalar(id, '$') AS store_id,
    ROW_NUMBER() OVER (
      PARTITION BY promotion_id, nivel, json_extract_scalar(id, '$')
      ORDER BY promotion_id DESC
    ) AS eliminar_duplicados
  FROM calculates
  CROSS JOIN UNNEST(CAST(included_ids_raw AS ARRAY<JSON>)) AS t(id)
)


SELECT 
  e.*
FROM exploded_ids e
WHERE nivel IS NOT NULL and promotion_id='2xjGVogaJQuNxxu7Zuf2nAOJsOe'
