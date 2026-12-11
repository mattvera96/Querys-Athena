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
  FROM ueno_beneficios_promotions
  WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
  --and json_extract_scalar(payload, '$.id') ='2xh3UwnrGNH4dJXksvdX79glOdx'
 
)--,

--promotions AS (
  SELECT
    json_extract_scalar(p, '$.id') AS promotion_id,
    json_extract_scalar(p, '$.name') AS promotion_name,
    json_extract_scalar(p, '$.description') AS description,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE' THEN json_extract_scalar(id, '$') ELSE NULL END AS store_id,
    CASE WHEN json_extract_scalar(p, '$.configuration.attachment.target') = 'STORE_BRAND' THEN json_extract_scalar(id, '$') ELSE NULL END AS brand_id,
    json_extract_scalar(p, '$.configuration.valid.startDate') AS start_date_2,
    json_extract_scalar(p, '$.configuration.valid.endDate') AS end_date_2,
    DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'),1,10)) as promotion_date,
    EXTRACT(MONTH FROM  DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'),1,10)) ) AS promotion_month,
    json_extract_scalar(range, '$.startDate') AS start_date,
    json_extract_scalar(range, '$.endDate') AS end_date,
    partition_date,
    ROW_NUMBER() OVER (PARTITION BY json_extract_scalar(p, '$.id'),json_extract_scalar(id, '$'),json_extract_scalar(id, '$')  ORDER BY partition_date DESC ) AS r_num
  FROM promotion_duplicado
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)
  CROSS JOIN UNNEST(CAST(json_extract(p, '$.configuration.attachment.included_ids') AS ARRAY<JSON>)) AS t(id)
  where ultima_version=1 
 -- and
  --CAST(json_extract_scalar(p, '$.is_active') AS boolean) and DATE(SUBSTRING(json_extract_scalar(range, '$.startDate'), 1, 10)) between date('2025-05-01') and date('2025-05-31')
