SELECT *
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_type_id, business_unit_id ORDER BY partition_date DESC) AS ULTIMO_MOVIMIENTO
        FROM itti_staging.itti_loyalty_loyalty_event 
        WHERE business_unit_id = '1' and reported_date  between '2025-05-01' and '2025-05-31'
    )
    --WHERE ULTIMO_MOVIMIENTO = 1
    
    
        SELECT count(distinct event_id), partition_date  
        FROM itti_staging.itti_loyalty_loyalty_event 
        where  reported_date  between '2025-05-01' and '2025-05-31'
        group by partition_date
        
        
         SELECT event_id , count(event_id)
        FROM itti_staging.itti_loyalty_loyalty_event 
        where  reported_date  between '2025-05-01' and '2025-05-31'
        group by 1 
        having count(event_id)
        
        --WHERE business_unit_id = '1' and reported_date  between '2025-05-01' and '2025-05-31'

SELECT 
    ma.*
  
FROM itti_staging.itti_loyalty_loyalty_member_account ma

LEFT JOIN (
    SELECT DISTINCT PERSON_CODE AS cod_persona, GV_ID AS member_id
    FROM UENO_STAGING.ueno_hup_api_customers 
) b 
    ON LTRIM(RTRIM(ma.member_id)) = LTRIM(RTRIM(b.member_id))
WHERE cod_persona = '1606525'  --and event_type_id='22'
and event_id='e594a1ce-9a60-4653-8df1-a72ccf85d745'

 SELECT DISTINCT cod_persona,nro_documento,nom_completo
        FROM ueno_staging.ueno_bankitti_ba_personas A 
        WHERE 1=1 
               AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-04-30'
               AND nro_documento = '4758950'
               
               
SELECT 
    ma.*
  
FROM itti_staging.itti_loyalty_loyalty_member_account ma
WHERE --cod_persona = '1606525'  --and event_type_id=18
--and
event_id='8b7c279a-b9e1-4d62-8d68-fe0008b974f1'     AND business_unit_id = '1'

select ma.member_id, ma.event_type_id, sum(CAST(ma.points AS bigint)* CAST(ma.movement_type AS bigint)) 
from itti_staging.itti_loyalty_loyalty_member_account ma  
inner join itti_staging.itti_loyalty_loyalty_event  e 
on e.event_id = ma.event_id
where ma.member_id = '5b248e84-689b-4816-9031-e2377350b1e3'
group by ma.member_id,  ma.event_type_id
order by ma.event_type_id





select ma.member_id, ma.event_type_id, sum(CAST(ma.points AS bigint)* CAST(ma.movement_type AS bigint)) 
from itti_staging.itti_loyalty_loyalty_member_account ma  
inner join itti_staging."event" e 
on e.event_id = ma.event_id
where ma.member_id = '5b248e84-689b-4816-9031-e2377350b1e3'
group by ma.member_id,  ma.event_type_id
order by ma.event_type_id




  SELECT DISTINCT event_id, member_id, points, movement_type, business_unit_id
    FROM itti_staging.itti_loyalty_loyalty_member_account
	
	
	
	-- reunimos con Silvio y ver cuando va estar ingestrado la data en el data lake
	--- mandar correo  a Silvio con copia a todoso 
	
	
	--actualizar y conciliar el historico
	
	