

WITH 
ueno_hup_api_customers as ( --me quedo con 1 gv_id por cod_persona

  select 
      person_code as cod_persona, 
      max_by(trim(gv_id), createdat) as gv_id ,
      max_by((createdat), createdat) as createdat
  from "AwsDataCatalog"."ueno_staging"."ueno_hup_api_customers_nrt" 
  group by person_code

) 

, ge_cta_clientes_nrt as (
    /*todas las cuentas hasta ayer D-1*/
    select distinct
        nro_cuenta, 
        cod_persona,
        cod_modulo, 
        cod_modalidad, 
        relacion,
        cast(fec_modificacion as timestamp) fec_modificacion,
        partition_date 
    FROM "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"   
    WHERE partition_date=  ( select max(partition_date) from "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" ) 
    AND relacion = 'P'
    
) 
, ge_cta_clientes_nrt_rank as (
    select 
        * ,
        row_number () over (partition by nro_cuenta order by fec_modificacion DESC) ranking_ge
    from ge_cta_clientes_nrt
)
, ge_cta_clientes as (
    select 
        *
    from ge_cta_clientes_nrt_rank
    where ranking_ge = 1 -- Me quedo con ultima modificacion de cada cuenta
)

,ge_movimientos AS (
    SELECT * 
    FROM (
        SELECT fecha, hora, fec_insercion, cod_usuario, nro_secuencia, fec_valor, monto, nro_cuenta, 
        nro_documento, nro_documento2, reversado, cod_transaccion, 
        cod_tra_padre,cod_persona,--*, 
               ROW_NUMBER() OVER (PARTITION BY fecha, hora, cod_usuario, nro_secuencia
                                  ORDER BY fec_modificacion DESC) AS ranking -- Para quedarme con el ultimo registro por fec_modificacion por si es un reverso
        FROM "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_movimientos_v2_nrt"
        WHERE date(fec_valor) >= date('2025-10-25')  and date(fec_valor) <= date('2025-10-26')
    ) AS ranked
    WHERE ranking = 1
    AND cod_usuario LIKE 'SERVICEPA%'
    AND cod_tra_padre IN (8592, 8593)
    AND reversado = 'N'
    AND nro_secuencia = 1
    AND monto > 10000
)

,movimientos_totales AS (
    SELECT fecha, hora, fec_insercion, cod_usuario, nro_secuencia, fec_valor, monto, nro_cuenta, 
        nro_documento, nro_documento2, reversado, cod_transaccion, cod_persona,
        cod_tra_padre, 
         ROW_NUMBER() OVER (
            PARTITION BY nro_documento
            ORDER BY fec_insercion DESC, hora DESC, nro_secuencia DESC -- Ordenamos las transacciones para los duplicados
         ) AS ranking
    FROM ge_movimientos
    WHERE nro_secuencia = 1 -- Identificador de PS
)
,pago_servicios AS (
    SELECT *, 
            ge.cod_persona as cod_persona_ge
    FROM movimientos_totales a
    LEFT JOIN ge_cta_clientes ge on a.nro_cuenta = ge.nro_cuenta
    WHERE ranking = 1
),
upys_entregados as (
    select  cod_persona_ge,
                gv_id,
                 (COUNT(DISTINCT cod_transaccion)*50)*2 as upys_acreditados
        from pago_servicios s
        left join ueno_hup_api_customers m on s.cod_persona_ge=m.cod_persona
        GROUP BY 1,2
),
upys_debemos_entregados as (
  select  cod_persona_ge,
            gv_id,
            (COUNT(DISTINCT nro_documento)*50)*2 as upys_a_acreditar
    from pago_servicios s
    left join ueno_hup_api_customers m on s.cod_persona_ge=m.cod_persona
    GROUP BY 1,2
)

select a.* ,
(case when b.upys_a_acreditar>500 then 500 else upys_a_acreditar end)as upys_a_acreditar,
(case when b.upys_a_acreditar>500 then 500 else upys_a_acreditar end)-upys_acreditados as Upys_faltantes
from upys_entregados a
left join upys_debemos_entregados b
on a.cod_persona_ge=b.cod_persona_ge and a.gv_id=b.gv_id
  
    




select * from ueno_common.stk_ca_saldo_snapshot_diario 
where partition_date >= '2025-10-30' and cod_persona=690695



------------------------------------------

/*


WITH 
ueno_hup_api_customers as ( --me quedo con 1 gv_id por cod_persona

  select 
      person_code as cod_persona, 
      max_by(trim(gv_id), createdat) as gv_id ,
      max_by((createdat), createdat) as createdat
  from "AwsDataCatalog"."ueno_staging"."ueno_hup_api_customers_nrt" 
  group by person_code

) 

, ge_cta_clientes_nrt as (
    /*todas las cuentas hasta ayer D-1*/
    select distinct
        nro_cuenta, 
        cod_persona,
        cod_modulo, 
        cod_modalidad, 
        relacion,
        cast(fec_modificacion as timestamp) fec_modificacion,
        partition_date 
    FROM "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes"   
    WHERE partition_date=  ( select max(partition_date) from "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_cta_clientes" ) 
    AND relacion = 'P'
    
) 
, ge_cta_clientes_nrt_rank as (
    select 
        * ,
        row_number () over (partition by nro_cuenta order by fec_modificacion DESC) ranking_ge
    from ge_cta_clientes_nrt
)
, ge_cta_clientes as (
    select 
        *
    from ge_cta_clientes_nrt_rank
    where ranking_ge = 1 -- Me quedo con ultima modificacion de cada cuenta
)

,ge_movimientos AS (
    SELECT * 
    FROM (
        SELECT *, 
               ROW_NUMBER() OVER (PARTITION BY fecha, hora, cod_usuario, nro_secuencia
                                  ORDER BY fec_modificacion DESC) AS ranking -- Para quedarme con el ultimo registro por fec_modificacion por si es un reverso
        FROM "AwsDataCatalog"."ueno_staging"."ueno_bankitti_ge_movimientos_v2_nrt" A
        WHERE date(fec_valor) >= date('2025-10-25')  and date(fec_valor) <= date('2025-10-26')
    ) AS ranked
    WHERE ranking = 1
    --AND cod_usuario LIKE 'SERVICEPA%'
    --AND cod_tra_padre IN (8592, 8593)
    --AND reversado = 'N'
    --AND nro_secuencia = 1
    AND monto > 10000
)

,movimientos_totales AS (
    SELECT *, 
         ROW_NUMBER() OVER (
            PARTITION BY nro_documento
            ORDER BY fec_insercion DESC, hora DESC, nro_secuencia DESC -- Ordenamos las transacciones para los duplicados
         ) AS rankingr
    FROM ge_movimientos
    WHERE nro_secuencia = 1 -- Identificador de PS
)
,pago_servicios AS (
    SELECT *, 
            ge.cod_persona as cod_persona_ge
    FROM movimientos_totales a
    LEFT JOIN ge_cta_clientes ge on a.nro_cuenta = ge.nro_cuenta
    WHERE a.rankingr = 1
)
    select  *
    from pago_servicios s
    left join ueno_hup_api_customers m on s.cod_persona_ge=m.cod_persona
     where cod_persona_ge in('612227')--,'721733','2121880','8170846','1040910','494534','558067','1433909')---'5084550'

/*
 SELECT DISTINCT cod_persona,
        nro_documento,
        nom_completo
    FROM ueno_staging.ueno_bankitti_ba_personas A
    WHERE 1 = 1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-10-11'
        and nro_documento in('5084550','233806','2349541','2388157','3969025','3539856','4796879','1486683')

in('612227','721733','2121880','8170846','1040910','494534','558067','1433909')
*/    

   











*/