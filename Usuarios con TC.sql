select * from ueno_staging.ueno_bankitti_ta_tarjetas t
where cod_persona='690695'
and cast(partition_date as date) = date '2025-06-06'
 AND t.vigente= 'S'
    AND t.cod_estado in ('6','14')




WITH tarjetas_ordenadas AS (
  SELECT *,
         ROW_NUMBER() OVER (PARTITION BY cod_persona ORDER BY cast(partition_date as date) DESC) as rn
  FROM ueno_staging.ueno_bankitti_ta_tarjetas
  WHERE cod_persona = '690695'
    AND vigente = 'S'
    AND cod_estado IN ('6', '14')
)
SELECT *
FROM tarjetas_ordenadas
WHERE rn = 1;




SELECT DISTINCT cod_persona,nro_documento,nom_completo
        FROM ueno_staging.ueno_bankitti_ba_personas A 
        WHERE 1=1 and nro_documento='4758950'
        
        
        
  SELECT  *-- count(distinct cod_persona)  --987347
FROM ueno_staging.ueno_bankitti_ta_tarjetas
WHERE vigente = 'S'
  AND cod_estado IN ('6')
  AND partition_date = (
    SELECT MAX(partition_date)
    FROM ueno_staging.rel_tarjeta, 
    WHERE vigente = 'S'
      AND cod_estado IN ('6')
  )        
  
  
  
         select --count(distinct em.cod_persona)  /*
                em.cod_persona ,
                   CASE WHEN desc_modalidad = 'MASTERCARD CREDIT BLACK - GLOBAL' THEN 'MASTERCARD BLACK' 
                     WHEN cod_color = '19052024' THEN 'Albirroja'
                  ELSE 'NORMAL' END TIPO
                  ,desc_modalidad
                 --  */   
                from ueno_staging.ueno_bankitti_ta_imp_dat_embozados em
                join "ueno_common"."stk_tar_tarjeta" t on cast(em.cod_persona as int)=t.cod_persona
                and t.partition_date = (select MAX(partition_date) from ueno_staging.ueno_bankitti_ta_imp_dat_embozados)          
               -- and desc_tarjeta='TC'
                and cast(flag_tarjeta_activa as varchar) = 'true'
               AND EM.COD_PERSONA = '690695'
               
               
               --567646
               
               
               
               
               
               SELECT DATE(A.partition_date)DATE_DT,cast(COD_PERSONA as bigint)cod_persona,cast(LEVEL as bigint) AS NIVEL
FROM itti_staging.itti_loyalty_member_balance A 
LEFT JOIN (
            SELECT DISTINCT PERSON_CODE AS COD_PERSONA,GV_ID AS MEMBER_ID
            FROM UENO_STAGING.ueno_hup_api_customers 
) B 
ON trim(A.member_id)=trim(B.member_id) --AND  DATE(A.partition_date) =  DATE(B.partition_date)
WHERE date(partition_date) = DATE '2025-04-24'  


NIVEL AS   (
SELECT DATE(A.partition_date)DATE_DT,cast(COD_PERSONA as bigint)cod_persona,cast(LEVEL as bigint) AS NIVEL,
A.MEMBER_ID
FROM itti_staging.itti_loyalty_member_balance A 
LEFT JOIN (
            SELECT DISTINCT PERSON_CODE AS COD_PERSONA,GV_ID AS MEMBER_ID
            FROM UENO_STAGING.ueno_hup_api_customers 
) B 
ON trim(A.member_id)=Trim(B.member_id) --AND  DATE(A.partition_date) =  DATE(B.partition_date)
WHERE date(partition_date) = DATE '2025-06-08' 
     ),
     
TARJETAS AS (select --count(distinct em.cod_persona)  /*
                em.cod_persona ,
                   CASE WHEN desc_modalidad = 'MASTERCARD CREDIT BLACK - GLOBAL' THEN 'MASTERCARD BLACK' 
                     WHEN cod_color = '19052024' THEN 'Albirroja'
                  ELSE 'NORMAL' END TIPO
                  ,desc_modalidad
                 --  */   
                from ueno_staging.ueno_bankitti_ta_imp_dat_embozados em
                join "ueno_common"."stk_tar_tarjeta" t on cast(em.cod_persona as int)=t.cod_persona
                and t.partition_date = (select MAX(partition_date) from ueno_staging.ueno_bankitti_ta_imp_dat_embozados)          
               -- and desc_tarjeta='TC'
                and cast(flag_tarjeta_activa as varchar) = 'true')
 
     sELECT TC.COD_PERSONA, NIVEL.NIVEL, NIVEL.MEMBER_ID FROM TARJETAS TC
     LEFT JOIN NIVEL ON NIVEL.COD_PERSONA = TC.COD_PERSONA
     LIMIT 10