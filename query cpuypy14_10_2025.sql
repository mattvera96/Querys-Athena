with base as (
    SELECT 
          DISTINCT c.PERSON_CODE AS cod_persona,
           ma.member_id as member_id,
          min(case when date(expiration_date)>(current_date - interval '1' day) then date(substring(ma.record_date,1,10)) end)  as  fecha_min_upys_activos,
          Sum(CAST(ma.points AS BIGINT) * CAST(ma.movement_type AS BIGINT)) as upys,
          SUM(case when date(expiration_date)>(current_date - interval '1' day) then CAST(ma.points AS BIGINT) * CAST(ma.movement_type AS BIGINT) else 0 end) AS upys_activos
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
        JOIN itti_staging.itti_loyalty_loyalty_event e ON ma.event_id = e.event_id
        JOIN itti_staging.itti_loyalty_configuration_event_type et ON e.event_type_id = et.event_type_id
        JOIN UENO_STAGING.ueno_hup_api_customers c ON ma.member_id = c.GV_ID
    WHERE et.event_type_name = 'Compras en Farmacenter'
      AND ma.business_unit_id = '1'
      and date(ma.partition_date)>date'2025-07-01'
      and date(e.partition_date)>date'2025-07-01'
      AND CAST(ma.points AS BIGINT) * CAST(ma.movement_type AS BIGINT) > 0
    group by 1,2
),
query_reintegro as (
    SELECT 
        f.cod_persona
        ,SUM(CASE WHEN COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra   - INTERVAL '3' HOUR  ))>= fecha_min_upys_activos 
                        then CAST( f.fc_monto_reintegro_lc AS bigint) else 0 end ) as monto_reintegro_periodo_upys_activo                
    FROM ueno_common.fact_ben_reintegro F 
    JOIN base bc on f.cod_persona = bc.cod_persona
    WHERE COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra  - INTERVAL '3' HOUR  ))  >= DATE '2025-07-01' 
     and DATE(f.partition_date)>DATE '2025-07-01' 
        AND flag_reversado = false
    group by 1    
),
Upys_totales AS (
    select cod_persona ,
           cast(balance as bigint) as balance,
           cast(level as int) as level_balance,
           case when (cast(balance as bigint)-upys )<2999 then 1
                when (cast(balance as bigint)-upys )<5999 then 2
                when (cast(balance as bigint)-upys )<7999 then 3
                when (cast(balance as bigint)-upys )<9999 then 4
                when (cast(balance as bigint)-upys )>=10000 then 5
                end as level_farma_upys_totales,
           case when (cast(balance as bigint)-upys_activos )<2999 then 1
                when (cast(balance as bigint)-upys_activos )<5999 then 2
                when (cast(balance as bigint)-upys_activos )<7999 then 3
                when (cast(balance as bigint)-upys_activos )<9999 then 4
                when (cast(balance as bigint)-upys_activos )>=10000 then 5
                end as level_farma_upys_activos,        
           mb.member_id,
           upys,
           upys_activos
    from itti_staging.itti_loyalty_member_balance mb
    JOIN base bc on  mb.member_id = bc.member_id
    where partition_date = (select max(partition_date) from itti_staging.itti_loyalty_member_balance )
    and upys_activos>0
)

SELECT count(distinct r.cod_persona) as cant_personas,
       SUM(monto_reintegro_periodo_upys_activo) as reintegro_periodo_activo,
       SUM(balance) as upys_totales_memberbalance, 
       SUM(UPYS) AS upys_farmacenter_total,
       SUM(upys_activos) AS upys_farmacenter_activos,
       SUM(balance-upys) as upys_sin_farmacenter_total_activo_inactivo,
       SUM(monto_reintegro_periodo_upys_activo)/SUM(balance) AS costo_upys_totales,
       SUM(monto_reintegro_periodo_upys_activo)/SUM(balance-upys) AS costo_upys_sin_farma_upys_totales,
       SUM(monto_reintegro_periodo_upys_activo)/SUM(balance-upys_activos) AS costo_upys_sin_farma_upys_activos,
       CASE 
            WHEN level_farma_upys_activos < level_balance THEN 'SI SUBE'
            ELSE 'NO SUBE'
        END AS SEGMENTO
FROM query_reintegro r
JOIN Upys_totales u on r.cod_persona=u.cod_persona
group by 10



