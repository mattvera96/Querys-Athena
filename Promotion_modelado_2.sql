WITH parsed AS (
  SELECT json_parse(payload) AS p,
         ROW_NUMBER() OVER (PARTITION BY idempotency_key ORDER BY partition_date DESC) as ultima_version
  FROM ueno_beneficios_promotions
  where  --json_extract_scalar(payload, '$.id')= 'b247740a-697e-4d2b-b6f1-7fa7a04732d3' 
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
  where ultima_version=1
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
    ROW_NUMBER() OVER (PARTITION BY promotion_id,promotion_name,nivel,json_extract_scalar(id, '$') ORDER BY promotion_id DESC) eliminar_duplicados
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
      json_extract_scalar(payload, '$.compositeIds.TC') AS composite_id_tc,
       CAST(json_extract_scalar(payload, '$.is_active') AS boolean) 
FROM ueno_beneficios_stores
)


SELECT e.*,s.store_name,brand_name,brand_id,store_code
FROM exploded_ids e
left join stores s  on e.store_id=s.store_id
WHERE nivel IS NOT NULL
--and eliminar_duplicados=1
--------------------------------------
WITH parsed AS (
  SELECT 
    json_parse(payload) AS p,partition_date--,
  FROM ueno_staging.ueno_beneficios_promotions -- where idempotency_key='b247740a-697e-4d2b-b6f1-7fa7a04732d3'
 
),

calculates AS (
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
  json_extract_scalar(p, '$.configuration.valid.startDate') AS start_date,
  json_extract_scalar(p, '$.configuration.valid.endDate') AS end_date,

  -- Reglas (extracto como JSON)
  json_extract(p, '$.configuration.input') AS input_rules,
  json_extract(p, '$.configuration.outputs') AS outputs_rules,
  json_extract(p, '$.configuration.attachment') AS attachment_config,
  partition_date
  FROM parsed
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.outputs') AS ARRAY<JSON>)) AS t(output)
  CROSS JOIN UNNEST(CAST(json_extract(output, '$.calculates') AS ARRAY<JSON>)) AS t2(calc)
  where  CAST(json_extract_scalar(p, '$.is_active') AS boolean) = true
)

SELECT * FROM calculates  where promotion_id='2kFin6KvdiHADfzUx22vTh9zxB3' --;
order by partition_date desc;










SELECT  --count(distinct  json_extract_scalar(payload, '$.id')) as store_id,
        --count(distinct   json_extract_scalar(payload, '$.brandId')) as marcas
--/*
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
--*/
FROM ueno_beneficios_stores
where  CAST(json_extract_scalar(payload, '$.active') AS boolean) = true 

--limit 10


  SELECT
    count(distinct json_extract_scalar(payload, '$.id')) as cant_promotion_id--,
   -- json_extract_scalar(payload, '$.name') AS promotion_name,
    --json_extract_scalar(payload, '$.description') AS description,
   -- json_extract_scalar(payload, '$.promotion_type') AS promotion_type,
    --json_extract_scalar(payload, '$.loyalty_id') AS loyalty_id,
   -- json_extract_scalar(payload, '$.valid.startDate') AS start_date,
   -- json_extract_scalar(payload, '$.valid.endDate') AS end_date
  FROM ueno_beneficios_promotions where CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
   and CAST(json_extract_scalar(payload, '$.acquirerId') AS int) in (34038,186)
  
  
 SELECT  count(distinct  json_extract_scalar(payload, '$.id')) as store_id,
         count(distinct   json_extract_scalar(payload, '$.brandId')) as brands
 FROM ueno_staging.ueno_beneficios_stores where  CAST(json_extract_scalar(payload, '$.active') AS boolean) = true 
 
SELECT
    count(distinct json_extract_scalar(payload, '$.id')) as cant_promotion_id--,
 
  FROM ueno_staging.ueno_beneficios_promotions where CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true 
 
 
  
  
  SELECT
      json_extract_scalar(payload, '$.id') AS cashback_id,
      partition_date,
      payload
  FROM ueno_staging.ueno_beneficios_cashbacks where --CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true and
  json_extract_scalar(payload, '$.id') ='2s1StOvusYVSyVvYB6Ax5VBsHW2'
  
  
  
  --CREATE_AT