with cotizacion AS (
        SELECT dt_fecha AS fecha,
            cod_moneda,
            val_cotizacion AS val_conversion
        FROM "awsdatacatalog"."ueno_common"."dim_cotizaciones_usd"
        WHERE cod_moneda = 'USD'
    ),
    ah_movimientos_his AS (
        SELECT *
        FROM (
                SELECT *,
                    row_number() over (
                        partition by fecha,
                        hora,
                        cod_usuario,
                        nro_secuencia
                        order by partition_date desc
                    ) as ranking
                FROM (
                        SELECT fec_valor,
                            hora,
                            cod_usuario,
                            nro_secuencia,
                            reversado,
                            fecha,
                            partition_date
                        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_ah_movimientos_his"  
                        WHERE cod_modalidad NOT IN ('33', '36')
                            AND partition_date >= '2025-08-01'
                    )
            )
        WHERE ranking = 1
    ) --dt_fecha_valor_transaccion + hora_transaccion + cod_usuario + cod_nro_secuencia es lo que se usa para crear el ID de la tabla fact_ca_movimiento
,
    movimientos_reversados_ca AS (
        SELECT CAST(CAST(fec_valor as TIMESTAMP) AS DATE) AS dt_fecha_valor_transaccion,
            hora AS hora_transaccion,
            cod_usuario,
            nro_secuencia AS cod_nro_secuencia,
            1 AS flag_movimiento_reversado
        FROM ah_movimientos_his
        WHERE reversado = 'S' -- Puede ser 'S' o 'N' y aparece asi en ambas filas (anulada y anulacion)
    ),
    movimientos_ca AS (
        SELECT f.cod_persona,
            f.cod_nro_cuenta,
            'CA' AS tipo_cuenta,
            cast(f.ts_fecha_movimiento as date) dt_fecha_movimiento,
            f.desc_transaccion_padre,
            f.desc_tipo_transaccion,
            f.cod_moneda,
            count(distinct f.id) as cantidad_transacciones,
            sum(fc_monto) as fc_monto,
            sum(fc_monto_lc) as fc_monto_lc,
            -- sum(IF(f.cod_moneda = 'USD', f.fc_monto_lc, f.fc_monto)) AS fc_monto_lc, 
            sum((f.fc_monto_lc / val_conversion)) AS fc_monto_usd
        from "awsdatacatalog"."ueno_common"."fact_ca_movimiento" f
            LEFT JOIN cotizacion g ON DATE(CAST(fecha AS TIMESTAMP)) = DATE(f.ts_fecha_movimiento)
            LEFT JOIN movimientos_reversados_ca a ON f.dt_fecha_valor_transaccion = a.dt_fecha_valor_transaccion
            AND f.hora_transaccion = a.hora_transaccion
            AND f.cod_usuario = a.cod_usuario
            AND f.cod_nro_secuencia = a.cod_nro_secuencia --agregamos ventana de 5 dias para adelante y 5 para atras para optimizar la query y no perder las trf donde no coincide la particion con la fecha de la trasnferencia
        WHERE true
            AND DATE(f.dt_fecha_transaccion) BETWEEN DATE '2025-10-01' AND DATE '2026-01-31'
            AND f.flag_reversado = false
            AND a.flag_movimiento_reversado IS NULL
            AND f.cod_tipo_transaccion = 'C'
            AND F.cod_transaccion_movimiento NOT IN ('9789', '702', '8951', '9724')
            AND F.cod_transaccion_padre NOT IN ('388') --ENTRE CUENTAS ueno
            and F.cod_modulo_padre not in ('3', '7')
            AND UPPER(desc_concepto) <> 'CDB'
        group by 1,
            2,
            3,
            4,
            5,
            6,
            7
    ),
    cc_movimientos_his AS (
        SELECT *
        FROM (
                SELECT *,
                    row_number() over (
                        partition by fecha,
                        hora,
                        cod_usuario,
                        nro_secuencia
                        order by partition_date desc
                    ) as ranking
                FROM (
                        SELECT fec_valor,
                            hora,
                            cod_usuario,
                            nro_secuencia,
                            reversado,
                            fecha,
                            partition_date
                        FROM "awsdatacatalog"."ueno_staging"."ueno_bankitti_cc_movimientos_his"
                        WHERE cod_modalidad IN ('41') --limit 100
                            AND partition_date >= '2025-08-01'
                    )
            )
        WHERE ranking = 1
    ) --dt_fecha_valor_transaccion + hora_transaccion + cod_usuario + cod_nro_secuencia es lo que se usa para crear el ID de la tabla fact_ca_movimiento
,
    movimientos_reversados_cc AS (
        SELECT CAST(CAST(fec_valor as TIMESTAMP) AS DATE) AS dt_fecha_valor_transaccion,
            hora AS hora_transaccion,
            cod_usuario,
            nro_secuencia AS cod_nro_secuencia,
            1 AS flag_movimiento_reversado
        FROM cc_movimientos_his
        WHERE reversado = 'S' -- Puede ser 'S' o 'N' y aparece asi en ambas filas (anulada y anulacion)
    ),
    movimientos_cc AS (
        SELECT f.cod_persona,
            f.cod_nro_cuenta,
            'CC' AS tipo_cuenta,
            date(f.ts_fecha_movimiento) as dt_fecha_movimiento,
            f.desc_transaccion_padre,
            f.desc_tipo_transaccion,
            f.cod_moneda,
            COUNT(
                DISTINCT CONCAT(
                    COALESCE(CAST(f.dt_fecha_transaccion AS VARCHAR), ''),
                    COALESCE(CAST(f.hora_transaccion AS VARCHAR), ''),
                    COALESCE(CAST(f.cod_usuario AS VARCHAR), ''),
                    COALESCE(CAST(f.cod_nro_secuencia AS VARCHAR), '')
                )
            ) as cantidad_transacciones,
            -- sum(IF(f.cod_moneda = 'USD', f.fc_monto_lc, f.fc_monto)) AS fc_monto_lc, 
            sum(fc_monto) as fc_monto,
            sum(fc_monto_lc) as fc_monto_lc,
            sum((f.fc_monto_lc / val_conversion)) AS fc_monto_usd
        FROM "awsdatacatalog"."ueno_common"."fact_cc_movimiento" f
            LEFT JOIN cotizacion g ON DATE(CAST(fecha AS TIMESTAMP)) = DATE(f.ts_fecha_movimiento)
            LEFT JOIN movimientos_reversados_cc a ON f.dt_fecha_valor_transaccion = a.dt_fecha_valor_transaccion
            AND f.hora_transaccion = a.hora_transaccion
            AND f.cod_usuario = a.cod_usuario
            AND f.cod_nro_secuencia = a.cod_nro_secuencia
        WHERE true
            AND DATE(f.dt_fecha_transaccion) BETWEEN DATE '2025-10-01' AND DATE '2026-01-31'
            AND f.flag_reversado = false
            AND a.flag_movimiento_reversado IS NULL
            AND f.cod_tipo_transaccion = 'C'
            AND F.cod_transaccion_movimiento NOT IN ('9789', '702', '8951', '9724')
            AND F.cod_transaccion_padre NOT IN ('388') --ENTRE CUENTAS ueno
            and F.cod_modulo_padre not in ('3', '7')
            AND UPPER(desc_concepto) <> 'CDB'
        group by 1,
            2,
            3,
            4,
            5,
            6,
            7
    ),
    base_completa AS (
        SELECT *
        FROM movimientos_ca
        UNION ALL
        SELECT *
        FROM movimientos_cc
    ),
    base_prestamo as (select distinct cod_persona from base_completa where upper(desc_transaccion_padre) like '%PRESTAMOS%'),
    final as (
        select 
            cod_persona,
            DATE(dt_fecha_movimiento) as FECHA,
            fc_monto,
            desc_transaccion_padre
        from base_completa b --where cod_persona  IN (9516190)
        order by b.cod_persona desc,
            b.dt_fecha_movimiento desc
    ),
    METRICAS_USUARIO AS (
        SELECT f.cod_persona,
            CAST(
                CAST(SUM(case when upper(desc_transaccion_padre) not like '%PRESTAMOS%'  then fc_monto else 0 end ) AS DOUBLE) / COUNT(DISTINCT date_format(FECHA, '%Y-%m'))
             AS BIGINT) AS monto_promedio_mensual--,
        
        FROM final f
        inner join base_prestamo bp  on  f.cod_persona = bp.cod_persona
       -- where f.cod_persona =8727312
        GROUP BY 1
        --select * from ueno_common.dim_persona where nro_documento ='3437127'
        ),
    BASE_ACTIVA_CAMPANA_MUNDIAL AS (
    SELECT 
         cod_persona,
        fc_obj_monto_cash_in as meta_vieja
    FROM "ueno_common"."dim_loyalty_desafio_mundial"
    ),
    seguimiento_diario AS (
        SELECT *
        FROM (
            SELECT *,
                   -- Snapshot al cierre de cada mes
                   ROW_NUMBER() OVER (
                       PARTITION BY cod_persona, SUBSTRING(partition_date, 1, 7) 
                       ORDER BY partition_date DESC
                   ) AS rn_ultimo_dia
            FROM "ueno_common"."stk_ben_desafio_mundialista_diario_v2"
            WHERE partition_date = '2026-05-11'
        )
        WHERE rn_ultimo_dia = 1
    ),
    base_modificacion as (
        select-- count(distinct mu.cod_persona)  as cod_persona, 
          cast( mu.cod_persona as varchar) as cod_persona,
           CAST( case 
            when monto_promedio_mensual >=0 and monto_promedio_mensual <=150000 then 1200000 
            when monto_promedio_mensual >150000 and monto_promedio_mensual <=350000 then 1800000 
            when monto_promedio_mensual >350000 and monto_promedio_mensual <=620000 then 2400000 
            when monto_promedio_mensual >620000 and monto_promedio_mensual <=1100000 then 3600000 
            when monto_promedio_mensual >1100000 and monto_promedio_mensual <=1530000 then 6000000 
            when monto_promedio_mensual >1530000 and monto_promedio_mensual <=2250000 then 8400000 
            when monto_promedio_mensual >2250000 and monto_promedio_mensual <=3500000 then 12000000 
            when monto_promedio_mensual >3500000 and monto_promedio_mensual <=5000000 then 18000000 
            when monto_promedio_mensual >5000000 then ROUND((monto_promedio_mensual * 1.50) / 100000.0) * 100000
            end AS BIGINT) AS  meta_nueva--,
         from METRICAS_USUARIO mu
       --  where mu.cod_persona  in (3437127,2461839)
         --left join ueno_common.dim_persona p  on  mu.cod_persona = p.cod_persona
    ),
final_v1 as (

 select bm.cod_persona,
           nombre_completo,
           meta_nueva,
           meta_vieja, 
           ROUND(CAST(meta_nueva AS DOUBLE) / NULLIF(CAST(meta_vieja AS DOUBLE), 0),3) AS variacion,
           flag_monto_cash,
           desc_segmento_cliente, 
           cod_Nivel,
           fc_mont_cash_progreso
  from base_modificacion bm
    left join BASE_ACTIVA_CAMPANA_MUNDIAl mu on bm.cod_persona = mu.cod_persona
    left join ueno_common.dim_persona p  on  bm.cod_persona = cast(p.cod_persona as varchar)
    left join ueno_common.stk_ben_balance_cliente c on  bm.cod_persona = cast(c.cod_persona as varchar)
    AND c.partition_date ='2026-05-12'
    left join seguimiento_diario sd on  bm.cod_persona = cast(sd.cod_persona as varchar)
 --where bm.cod_persona  in ('9516190','8727312')
),
BASE_BLACK AS (
select distinct cod_persona from  ueno_common.stk_tar_tarjeta  
where  1=1 
--and cod_persona =9568535 
and partition_date ='2026-05-12'
AND cod_modalidad IN ('54','55') 
AND flag_tarjeta_activa=true
) ,
 base_braze AS (
    SELECT
       distinct CAST(external_user_id AS varchar) AS cod_persona
    FROM ueno_staging.ueno_braze_users_messages_inappmessage_impression
    WHERE
        UPPER(campaign_name) LIKE '%RETOS MUNDIAL%'
        AND DATE(SUBSTRING(formatted_time, 1, 10)) >= date'2026-05-01' 
        AND partition_date >= '2026-01-01'
)    
select *,
        CASE 
        WHEN variacion <= 0.05 THEN '01. Reducción Extrema (Meta < 5% de la anterior)'
        WHEN variacion > 0.05 AND variacion <= 0.10 THEN '02. Reducción Muy Alta (5% a 10%)'
        WHEN variacion > 0.10 AND variacion <= 0.25 THEN '03. Reducción Alta (10% a 25%)'
        WHEN variacion > 0.25 AND variacion <= 0.50 THEN '04. Reducción Media (25% a 50%)'
        WHEN variacion > 0.50 AND variacion <= 0.75 THEN '05. Reducción Moderada (50% a 75%)'
        WHEN variacion > 0.75 AND variacion < 0.95 THEN '06. Reducción Ligera (75% a 95%)'
        WHEN variacion >= 0.95 AND variacion <= 1.05 THEN '07. Sin Cambios Significativos (+/- 5%)'
        WHEN variacion > 1.05 AND variacion <= 1.50 THEN '08. Aumento Moderado (Hasta 50%)'
        WHEN variacion > 1.50 THEN '09. Aumento Significativo (> 50%)'
        ELSE '10. Sin Meta Previa / Otros'
            END AS rango_variacion_detallado,
        case when bb.cod_persona is not null then 1 else 0  end  as flag_black_tc,
        case when bf.cod_persona is not null then 1 else 0  end  as flag_in_app
     from final_v1   f
      LEFT JOIN BASE_BLACK BB ON  f.cod_persona = cast(BB.cod_persona as varchar)
      LEFT JOIN base_braze Bf on  f.cod_persona = cast(Bf.cod_persona as varchar)
 
-- select * from  ueno_common.dim_persona where  nro_documento in ('2461839','3437127')
--9516190
---8727312
