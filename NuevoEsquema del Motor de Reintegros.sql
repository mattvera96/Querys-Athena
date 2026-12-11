--------query nuevo esquema de reintegros promociones y stores .....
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
  CAST(json_extract_scalar(payload, '$.amount.value') AS bigint) AS cashback_value,

  -- metadata
  CAST(json_extract_scalar(payload, '$.metadata.cashback_percentage') AS int) AS cashback_percentage,
  CAST(json_extract_scalar(payload, '$.metadata.accumulated_pre_cashback') AS bigint) AS accumulated_pre_cashback,
  CAST(json_extract_scalar(payload, '$.metadata.accumulated_post_cashback') AS bigint) AS accumulated_post_cashback,
  CAST(json_extract_scalar(payload, '$.metadata.limit_accumulated_amount') AS bigint) AS limit_accumulated_amount,
  CAST(json_extract_scalar(payload, '$.metadata.limit_purchase_amount') AS bigint) AS limit_purchase_amount,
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
  CAST(json_extract_scalar(payload, '$.origin.data.amount.value') AS bigint) AS transaction_amount,
  json_extract_scalar(payload, '$.origin.data.amount.currency') AS transaction_currency,
  CAST(json_extract_scalar(payload, '$.origin.data.reference.friends_and_family') AS boolean) AS friends_and_family

FROM ueno_beneficios_cashbacks
limit 10

;

SELECT
  -- Datos básicos
  json_extract_scalar(payload, '$.id') AS promotion_id,
  json_extract_scalar(payload, '$.idempotency_key') AS idempotency_key,
  json_extract_scalar(payload, '$.name') AS promotion_name,
  json_extract_scalar(payload, '$.description') AS description,
  json_extract_scalar(payload, '$.promotion_type') AS promotion_type,
  json_extract_scalar(payload, '$.loyalty_id') AS loyalty_id,
  json_extract_scalar(payload, '$.is_active') AS is_active,
  json_extract_scalar(payload, '$.deleted_at') AS deleted_at,
  json_extract_scalar(payload, '$.updated_at') AS updated_at,

  -- Vigencia
  json_extract_scalar(payload, '$.configuration.valid.startDate') AS start_date,
  json_extract_scalar(payload, '$.configuration.valid.endDate') AS end_date,

  -- Reglas (extracto como JSON)
  json_extract(payload, '$.configuration.input') AS input_rules,
  json_extract(payload, '$.configuration.outputs') AS outputs_rules,
  json_extract(payload, '$.configuration.attachment') AS attachment_config

FROM ueno_beneficios_promotions
limit 10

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

  -- compositeIds
  json_extract_scalar(payload, '$.compositeIds.QR') AS composite_id_qr,
  json_extract_scalar(payload, '$.compositeIds.TD') AS composite_id_td,
  json_extract_scalar(payload, '$.compositeIds.TC') AS composite_id_tc

FROM ueno_beneficios_stores

limit 10
