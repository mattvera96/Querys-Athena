---- query de fecha 1----

WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date
  FROM ueno_beneficios_promotions
  where partition_date <='2025-04-15'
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
)

SELECT 
  e.*
FROM exploded_ids e
WHERE nivel IS NOT NULL  
--and updated_at='2025-03-12T19:40:24.857Z' and partition_date='2025-03-12'
order by promotion_id, store_id, nivel,partition_date desc

union all 

-- 

WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date
  FROM ueno_beneficios_promotions
  where partition_date>'2025-04-15'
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
  json_extract_scalar(range, '$.startDate') AS start_date,
  json_extract_scalar(range, '$.endDate') AS end_date,

  -- Reglas (extracto como JSON)
  json_extract(p, '$.configuration.input') AS input_rules,
  json_extract(p, '$.configuration.outputs') AS outputs_rules,
  json_extract(p, '$.configuration.attachment') AS input_rules
  FROM parsed
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.outputs') AS ARRAY<JSON>)) AS t(output)
  CROSS JOIN UNNEST(CAST(json_extract(output, '$.calculates') AS ARRAY<JSON>)) AS t2(calc)
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)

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
    start_date_2,
    end_date_2,
    partition_date
  FROM calculates
  CROSS JOIN UNNEST(CAST(included_ids_raw AS ARRAY<JSON>)) AS t(id)
)--,


SELECT 
  e.*
FROM exploded_ids e
WHERE nivel IS NOT NULL 
--and updated_at='2025-03-12T19:40:24.857Z' and partition_date='2025-03-12'
order by promotion_id, store_id, nivel,partition_date desc


WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date
  FROM ueno_beneficios_promotions
  where partition_date<'2025-04-15'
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
)

SELECT 
  e.*
FROM exploded_ids e
WHERE nivel IS NOT NULL  
--and updated_at='2025-03-12T19:40:24.857Z' and partition_date='2025-03-12'
order by promotion_id, store_id, nivel,partition_date desc