-------PRIMER PASO EXTRAER LA PROMOCION--------------------
WITH promotion_duplicado AS (
    SELECT
        json_parse(payload) AS p,
        json_extract_scalar(payload, '$.id') AS promotion_id,
        json_extract_scalar(payload, '$.name') AS promotion_name,
        TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
        partition_date,
        ROW_NUMBER() OVER (
            PARTITION BY json_extract_scalar(payload, '$.id')
            ORDER BY partition_date DESC,
                     TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
        ) AS ultima_version
    FROM ueno_staging.ueno_beneficios_promotions
    WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
),

promotion_with_dates AS (
    SELECT
        pd.promotion_id,
        pd.promotion_name,
        pd.partition_date,
        from_iso8601_timestamp(MIN(json_extract_scalar(range, '$.startDate'))) AS start_date,
        MAX(json_extract_scalar(range, '$.endDate')) AS end_date
    FROM promotion_duplicado pd
    CROSS JOIN UNNEST(CAST(json_extract(pd.p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t(range)
    WHERE pd.ultima_version = 1
    GROUP BY pd.promotion_id, pd.promotion_name, pd.partition_date
)

SELECT
    promotion_id,
    promotion_name,
    start_date,
    end_date,
    EXTRACT(MONTH FROM start_date) AS mes_promo
FROM promotion_with_dates
WHERE EXTRACT(MONTH FROM start_date) = 6; --- Modificar el mes 


----id=	2xmee6cn3iNiwEiO8NQDxzIvj4J




------------------------------------------------*/SEGUNDO PASO LOS LOCALES FILTRADOS POR LA PROMO/*---------------------------------------------------------------------------------------------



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
  and
  json_extract_scalar(payload, '$.id')='2xmee6cn3iNiwEiO8NQDxzIvj4J' ---------ACA TRAER EL ID DE PROMOCION 
),
 dedup_stores AS (
    select 
        json_extract_scalar(payload, '$.id') as store_id,
        json_extract_scalar(payload, '$.name') AS store_name,
        json_extract_scalar(payload, '$.brandId') AS brand_id,
        json_extract_scalar(payload, '$.processorId') AS processorId,
        cast(json_extract_scalar(payload, '$.active') as boolean) AS flag_activo
        , ROW_NUMBER() OVER (
            PARTITION BY json_extract_scalar(payload, '$.id') 
            ORDER BY partition_date DESC
        ) AS r_num
    FROM 
        ueno_staging.ueno_beneficios_stores
),
promotion_store AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    store_name,
  CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END AS store_id,
    partition_date,
    p as data
   --ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(p, '$.id'),json_extract_scalar(id, '$'),json_extract_scalar(id, '$')  ORDER BY partition_date DESC ) AS r_num
  FROM promotion_duplicado
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.attachment.included_ids') AS ARRAY<JSON>)) AS t(id)
  left join dedup_stores b on json_extract_scalar(id, '$')=b.store_id and r_num = 1
  where ultima_version=1 
  and date(partition_date) between date('2025-06-01') and date('2025-06-30')
   and CAST(json_extract_scalar(p, '$.is_active') AS boolean) = true -- and DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'), 1, 10)) between date('2025-06-01') and date('2025-06-30') 
   and   CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END is not null
   ),
 promotion_brand_store as (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    store_name,
    b.store_id,
    partition_date,
    
    p as data
   --ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(p, '$.id'),json_extract_scalar(id, '$'),json_extract_scalar(id, '$')  ORDER BY partition_date DESC ) AS r_num
  FROM promotion_duplicado 
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.attachment.included_ids') AS ARRAY<JSON>)) AS t(id)
  left join dedup_stores b on json_extract_scalar(id, '$')=b.brand_id and r_num = 1
  where ultima_version=1 
  and date(partition_date) between date('2025-06-01') and date('2025-06-30')
   and CAST(json_extract_scalar(p, '$.is_active') AS boolean) = true -- and DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'), 1, 10)) between date('2025-06-01') and date('2025-06-30') 
   and   CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE_BRAND' THEN json_extract_scalar(id, '$') ELSE NULL END is not null
 
 ) -- ,
 
 select * from promotion_store
 union all 
 select * from promotion_brand_store