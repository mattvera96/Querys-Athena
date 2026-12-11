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
),

stores AS (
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
      json_extract_scalar(payload, '$.compositeIds.TC') AS composite_id_tc
  FROM ueno_beneficios_stores
  where CAST(json_extract_scalar(payload, '$.active') AS boolean) = true 
)

SELECT 
  e.*, 
  s.store_name, 
  s.brand_name, 
  s.brand_id, 
  s.store_code
FROM exploded_ids e
inner  JOIN stores s ON e.store_id = s.store_id
WHERE nivel IS NOT NULL
 AND eliminar_duplicados = 1
   --and e.promotion_id = '2kFin6KvdiHADfzUx22vTh9zxB3'
--and e.store_id='2m2Yp63A3XeyijIefTDoEqGcSW6'
  --and e.promotion_id = '2qx65QyiXTV7VEPWibWC4HdvgAV'
--and e.store_id='2s2gxgrfySW77cAQSJR6X84ZxpA'
