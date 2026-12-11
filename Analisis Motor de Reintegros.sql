--ueno_beneficios_cashbacks 
--ueno_beneficios_promotions 
---ueno_beneficios_stores

----------ueno_beneficios_cashbacks ---------
--- verificacion de duplicados------

select idempotency_key ,
        COUNT(*)  
from ueno_staging.ueno_beneficios_cashbacks --limit 10
GROUP BY 1
HAVING(COUNT(*)>1)

------
select * from ueno_staging.ueno_beneficios_cashbacks limit 10 
where idempotency_key='2xCM17ayiOQuQg9gRq1zV65P8zR' ---- hay campos duplicados son exactamente ingresos_anuales
-------------Fecha minima y maxima0 
select max(date),min(date)  from ueno_staging.ueno_beneficios_cashbacks -- maxx = 2025-05-21T17:59:41.242Z min= 2024-09-16T18:39:25.183Z
-----------cantidad de registros-----
select count(distinct idempotency_key) from ueno_staging.ueno_beneficios_cashbacks---17882513


-------ueno_beneficios_promotions----
select * from ueno_staging.ueno_beneficios_promotions limit 10
--- verificacion de duplicados------

select idempotency_key ,
        COUNT(*)  
from ueno_staging.ueno_beneficios_promotions --limit 10
GROUP BY 1
HAVING(COUNT(*)>1)

------
select * from ueno_staging.ueno_beneficios_promotions 
where idempotency_key='2xBFBZMSy2HhhIhWb86mLNEn57R' ---- hay un registro duplicado y son exactamente iguales
-------------Fecha minima y maxima0 
select max(date),min(date)  from ueno_staging.ueno_beneficios_promotions -- maxx = 2025-05-20T14:59:02.390Z min= 2024-09-25T16:14:40.411Z
-----------cantidad de registros-----
select count(distinct idempotency_key) from ueno_staging.ueno_beneficios_promotions---1919

-----------------------------------------------

-------ueno_beneficios_stores----
select * from ueno_staging.ueno_beneficios_stores limit 10
--- verificacion de duplicados------ No hay

select idempotency_key ,
        COUNT(*)  
from ueno_staging.ueno_beneficios_stores --limit 10
GROUP BY 1
HAVING(COUNT(*)>1)

------
-------------Fecha minima y maxima0 
select max(date),min(date)  from ueno_staging.ueno_beneficios_stores -- maxx = 2025-05-20T16:11:12.002Z min=2024-09-27T01:20:55.089Z
-----------cantidad de registros-----
select count(distinct idempotency_key) from ueno_staging.ueno_beneficios_stores---6452

--query extraccion---

SELECT
  json_extract_scalar(payload, '$.id') AS cashback_id,
  json_extract_scalar(payload, '$.customer_id') AS customer_id,
  json_extract_scalar(payload, '$.origin.data.transaction_code') AS transaction_code,
  CAST(json_extract_scalar(payload, '$.amount.value') AS bigint) AS cashback_amount,
  CAST(json_extract_scalar(payload, '$.origin.data.amount.value') AS bigint) AS transaction_amount,
  CAST(json_extract_scalar(payload, '$.metadata.cashback_percentage') AS int) AS cashback_percentage,
  CAST(json_extract_scalar(payload, '$.metadata.user_level') AS int) AS user_level,
  json_extract_scalar(payload, '$.promotion_id') AS promotion_id,
  json_extract_scalar(payload, '$.origin.data.store_code') AS store_code,
  json_extract_scalar(payload, '$.origin.data.type') AS transaction_type,
  json_extract_scalar(payload, '$.created_at') AS cashback_date,
  json_extract_scalar(payload, '$.source_type') AS source_type,
  json_extract_scalar(payload, '$.processedAt') AS processed_at
FROM ueno_beneficios_cashbacks
limit 10 
;
SELECT
  json_extract_scalar(payload, '$.id') AS promotion_id,
  json_extract_scalar(payload, '$.name') AS promotion_name,
  json_extract_scalar(payload, '$.description') AS description,
  json_extract_scalar(payload, '$.loyalty_id') AS loyalty_id,
  json_extract_scalar(payload, '$.valid.startDate') AS start_date,
  json_extract_scalar(payload, '$.valid.endDate') AS end_date,
  json_extract_scalar(payload, '$.promotion_type') AS promotion_type,
  json_extract(payload, '$.configuration') AS rules_json,
  json_extract_scalar(payload, '$.created_at') AS created_at,
  json_extract_scalar(payload, '$.updated_at') AS updated_at
FROM ueno_beneficios_promotions
limit 10

SELECT
  json_extract_scalar(payload, '$.id') AS store_id,
  json_extract_scalar(payload, '$.name') AS store_name,
  json_extract_scalar(payload, '$.storeCode') AS store_code,
  json_extract_scalar(payload, '$.brandId') AS brand_id,
  json_extract_scalar(payload, '$.brandName') AS brand_name,
  CAST(json_extract_scalar(payload, '$.active') AS boolean) AS active,
  json_extract_scalar(payload, '$.compositeIds.TD') AS composite_id_td,
  json_extract_scalar(payload, '$.franchiseId') AS franchise_id,
  json_extract_scalar(payload, '$.switchCode') AS switch_code
FROM ueno_beneficios_stores
limit 10





/*
debo modelar  varias dimensiones y una fact_table tipo formaro estrella---

----fact_table_cashbacks
| Campo                 | Descripción                                         |
| --------------------- | --------------------------------------------------- |
| `cashback_id`         | ID del evento de cashback (`payload.id`)            |
| `customer_id`         | ID del cliente que recibió el cashback              |
| `transaction_code`    | Código de la transacción original                   |
| `cashback_amount`     | Monto del cashback otorgado                         |
| `transaction_amount`  | Monto de la compra                                  |
| `cashback_percentage` | Porcentaje aplicado                                 |
| `user_level`          | Nivel del cliente en el programa de fidelidad       |
| `promotion_id`        | FK hacia la dimensión de promociones                |
| `store_id`            | FK hacia la dimensión de tiendas                    |
| `transaction_type`    | Tipo de operación (`TD`, `TC`, etc.)                |
| `cashback_date`       | Fecha en que se otorgó el cashback                  |
| `source_type`         | Si es original o recalculado (campo: `source_type`) |
| `processed_at`        | Timestamp de procesamiento aun nose como funciona---                         |




---- a desarrollar----

dimensiones

dim_promotions

dim_stores



*/





