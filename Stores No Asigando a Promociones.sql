---Stores no Agregados a promocoines 




with  promotion_duplicado AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date,
    json_extract_scalar(payload, '$.id') AS promotion_id,
    TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
    ROW_NUMBER() OVER (
      PARTITION BY json_extract_scalar(payload, '$.id') 
      ORDER BY partition_date DESC, 
               TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
    ) AS ultima_version
  FROM ueno_staging.ueno_beneficios_promotions
  WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
  --and json_extract_scalar(payload, '$.id') ='2xh3UwnrGNH4dJXksvdX79glOdx'
 
),

promotions AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    json_extract_scalar(p, '$.description') AS description,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END AS store_id,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE_BRAND' THEN json_extract_scalar(id, '$') ELSE NULL END AS brand_id,
      -- Vigencia
    json_extract_scalar(range, '$.startDate') AS start_date,
    json_extract_scalar(range, '$.endDate') AS end_date,
    partition_date,
    ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(p, '$.id'),json_extract_scalar(id, '$'),json_extract_scalar(id, '$')  ORDER BY partition_date DESC ) AS r_num
  FROM promotion_duplicado
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.attachment.included_ids') AS ARRAY<JSON>)) AS t(id)
  where ultima_version=1 
  and
  CAST(json_extract_scalar(p, '$.is_active') AS boolean) and DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'), 1, 10))>=date('2025-06-01')
    and json_extract_scalar(p, '$.id') ='2xjAbzBcit0KpUzhgbJJFsoTEC8' -- biggie
 ),
stores as (

SELECT   
  json_extract_scalar(payload, '$.id') AS store_id,
  json_extract_scalar(payload, '$.name') AS store_name,
  json_extract_scalar(payload, '$.storeCode') AS store_code,
  json_extract_scalar(payload, '$.brandId') AS brand_id,
  json_extract_scalar(payload, '$.brandName') AS brand_name,
  CAST(json_extract_scalar(payload, '$.active') AS boolean) AS active,
  json_extract_scalar(payload, '$.acquirerId') AS acquirer_id,
  json_extract_scalar(payload, '$.processorId') AS processor_id

FROM (
  SELECT 
    *,
        json_extract_scalar(payload, '$.processorId') AS processorId,
        cast(json_extract_scalar(payload, '$.active') as boolean) AS flag_activo
        , ROW_NUMBER() OVER (
            PARTITION BY json_extract_scalar(payload, '$.id') 
            ORDER BY partition_date DESC
        ) AS r_num
  FROM ueno_staging.ueno_beneficios_stores
) t
WHERE r_num = 1 
and CAST(json_extract_scalar(payload, '$.active') AS boolean) = true
--and json_extract_scalar(payload, '$.brandId') not in ('2hmUOhTplVLevwF9x86ng9XEMLK','2vYJmPFSXFTPNdDd0ubGG6MyRdt','2oQzYEDjPgQDvRAkasrYLiFfpmB') --- solo uso para filtrar brands que entran en la promo
),
brand_in_promotion  as (
select  distinct s.brand_id 
from promotions p
inner join stores s
on s.store_id = p.store_id 
)

    select s.*,p.promotion_id,promotion_name
    from 
    stores s
    left join promotions p
     on s.store_id = p.store_id 
     where promotion_id is null 
     and s.brand_id in (select brand_id from brand_in_promotion )
     
-------------------------------------------------------------------------


with  promotion_duplicado AS (
  SELECT 
    json_parse(payload) AS p,
    partition_date,
    json_extract_scalar(payload, '$.id') AS promotion_id,
    TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
    ROW_NUMBER() OVER (
      PARTITION BY json_extract_scalar(payload, '$.id') 
      ORDER BY partition_date DESC, 
               TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
    ) AS ultima_version
  FROM ueno_staging.ueno_beneficios_promotions
  WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
  --and json_extract_scalar(payload, '$.id') ='2xh3UwnrGNH4dJXksvdX79glOdx'
 
),

promotions AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    json_extract_scalar(p, '$.description') AS description,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END AS store_id,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE_BRAND' THEN json_extract_scalar(id, '$') ELSE NULL END AS brand_id,
      -- Vigencia
    json_extract_scalar(range, '$.startDate') AS start_date,
    json_extract_scalar(range, '$.endDate') AS end_date,
    partition_date,
    ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(p, '$.id'),json_extract_scalar(id, '$'),json_extract_scalar(id, '$')  ORDER BY partition_date DESC ) AS r_num
  FROM promotion_duplicado
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.attachment.included_ids') AS ARRAY<JSON>)) AS t(id)
  where ultima_version=1 
  and
  CAST(json_extract_scalar(p, '$.is_active') AS boolean) and DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'), 1, 10))>=date('2025-06-01')
    and json_extract_scalar(p, '$.id') ='2xjAbzBcit0KpUzhgbJJFsoTEC8' -- biggie
 ),
stores as (

SELECT   
  json_extract_scalar(payload, '$.id') AS store_id,
  json_extract_scalar(payload, '$.name') AS store_name,
  json_extract_scalar(payload, '$.storeCode') AS store_code,
  json_extract_scalar(payload, '$.brandId') AS brand_id,
  json_extract_scalar(payload, '$.brandName') AS brand_name,
  CAST(json_extract_scalar(payload, '$.active') AS boolean) AS active,
  json_extract_scalar(payload, '$.acquirerId') AS acquirer_id,
  json_extract_scalar(payload, '$.processorId') AS processor_id

FROM (
  SELECT 
    *,
        json_extract_scalar(payload, '$.processorId') AS processorId,
        cast(json_extract_scalar(payload, '$.active') as boolean) AS flag_activo
        , ROW_NUMBER() OVER (
            PARTITION BY json_extract_scalar(payload, '$.id') 
            ORDER BY partition_date DESC
        ) AS r_num
  FROM ueno_staging.ueno_beneficios_stores
) t
WHERE r_num = 1 
and CAST(json_extract_scalar(payload, '$.active') AS boolean) = true
--and json_extract_scalar(payload, '$.brandId') not in ('2hmUOhTplVLevwF9x86ng9XEMLK','2vYJmPFSXFTPNdDd0ubGG6MyRdt','2oQzYEDjPgQDvRAkasrYLiFfpmB') --- solo uso para filtrar brands que entran en la promo
),
brand_in_promotion  as (
select  distinct s.brand_id 
from promotions p
inner join stores s
on s.store_id = p.store_id 
)

    select s.*,p.promotion_id,promotion_name
    from 
    stores s
    left join promotions p
     on s.store_id = p.store_id 
     where promotion_id is null 
     and s.brand_id in (select brand_id from brand_in_promotion )
     	 
	 
	 