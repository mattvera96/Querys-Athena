WITH cashbacks AS (
  SELECT
  company,
  application,
  action,
  -- Raíz
  json_extract_scalar(payload, '$.id') AS cashback_id,
  json_extract_scalar(payload, '$.type') AS cashback_type,
  json_extract_scalar(payload, '$.promotion_id') AS promotion_id,
  json_extract_scalar(payload, '$.customer_id') AS customer_id,
  json_extract_scalar(payload, '$.created_at') AS created_at,
  DATE(SUBSTRING(json_extract_scalar(payload, '$.created_at'),1,10)) as created_date,
  EXTRACT(MONTH FROM DATE(SUBSTRING(json_extract_scalar(payload, '$.created_at'),1,10)) ) AS created_month,
  json_extract_scalar(payload, '$.processedAt') AS processed_at,
  CAST(DATE_PARSE(json_extract_scalar(payload, '$.processedAt'), '%Y-%m-%dT%H:%i:%s.%fZ') AS DATE) AS processed_date,
  EXTRACT(MONTH FROM CAST(DATE_PARSE(json_extract_scalar(payload, '$.processedAt'), '%Y-%m-%dT%H:%i:%s.%fZ') AS DATE)) AS processed_month,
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
  CASE
    WHEN 
         json_extract_scalar(payload, '$.origin.data.reference.reference_code') IS NULL 
    THEN json_extract_scalar(payload, '$.origin.data.transaction_code') 
    ELSE json_extract_scalar(payload, '$.origin.data.reference.reference_code') 
  END  AS   nro_comprobante,
  json_extract_scalar(payload, '$.origin.data.store_code') AS store_code,
  json_extract_scalar(payload, '$.origin.data.reference.composite_id') AS composite_id,
  json_extract_scalar(payload, '$.origin.data.reference.store_name') AS transaction_store_name,
  CAST(json_extract_scalar(payload, '$.origin.data.amount.value') AS real) AS transaction_amount,
  json_extract_scalar(payload, '$.origin.data.amount.currency') AS transaction_currency,
  CAST(json_extract_scalar(payload, '$.origin.data.reference.friends_and_family') AS boolean) AS friends_and_family,
  partition_date,
  ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(payload, '$.id') 
      ORDER BY json_extract_scalar(payload, '$.processedAt') DESC
    ) AS rn
FROM ueno_staging.ueno_beneficios_cashbacks
),

promotion_duplicado AS (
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
  WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
 
),

promotions AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    json_extract_scalar(p, '$.description') AS description,
    json_extract_scalar(p, '$.promotion_type') AS promotion_type,
    json_extract_scalar(p, '$.loyalty_id') AS loyalty_id,
    json_extract_scalar(output, '$.type') AS output_type,
    json_extract_scalar(output, '$.priority') AS priority,
    json_extract_scalar(calc, '$.value') AS level_value,
    json_extract_scalar(calc, '$.criteria') AS calc_criteria,
    json_extract_scalar(calc, '$.name') AS calc_name,
    json_extract(calc, '$.and') AS calc_and,
    json_extract_scalar(calc, '$.result.percentage') AS cashback_percentage,
    json_extract_scalar(calc, '$.result.limitAccumulatedAmount') AS limit_accum,
    json_extract_scalar(calc, '$.result.limitPurchaseAmount') AS limit_purchase,
      -- Vigencia
    case when son_extract_scalar(p, '$.configuration.valid.startDate') AS start_date,
    json_extract_scalar(p, '$.configuration.valid.endDate') AS end_date,
    json_extract_scalar(range, '$.startDate') AS start_date,
    json_extract_scalar(range, '$.endDate') AS end_date,

  -- Reglas (extracto como JSON)
    json_extract(p, '$.configuration.input') AS input_rules,
    json_extract(p, '$.configuration.outputs') AS outputs_rules,
    json_extract(p, '$.configuration.attachment') AS attachment_config--,
   -- partition_date
  FROM promotion_duplicado
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.outputs') AS ARRAY<JSON>)) AS t(output)
  CROSS JOIN UNNEST(CAST(json_extract(output, '$.calculates') AS ARRAY<JSON>)) AS t2(calc)
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)
)

SELECT
  cb.cashback_id,
  cb.customer_id,
  cb.cashback_value,
  cb.cashback_percentage,
  cb.transaction_amount,
  cb.transaction_code,
  cb.transaction_type,
  cb.user_level,
  cb.created_date,
  cb.created_at,
  pr.promotion_id,
  pr.promotion_name,
  pr.description AS promotion_description,
  pr.promotion_type,
  pr.loyalty_id,
  pr.start_date,
  pr.end_date--,

  --st.store_code,
  --st.store_name,
 -- st.brand_id,
 -- st.brand_name,
  --st.active_store

FROM cashbacks cb
LEFT JOIN promotions pr
  ON cb.promotion_id = pr.promotion_id 
 Where cb.rn=1
  and pr.promotion_id='2qx65QyiXTV7VEPWibWC4HdvgAV'
  