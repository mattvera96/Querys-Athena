        with
         ueno AS (
            select
            
                nro_documento
                , correo_electronico
                , id_cliente
                ,gv_id
            FROM itti_external_data.itti_cliente_id a
            left join (select distinct person_code,gv_id
            from ueno_staging.ueno_hup_api_customers ) b on a.id_cliente =b.person_code
            WHERE empresa = 'ueno'
        ),
  -----Usuarios Loyalty ------
  con esto deberia poder cruzar al tabla de dim_usuario de monchis
  
  
  with franquicia_sucursal AS (
SELECT DISTINCT 
  id_franquicia
    , id_sucursal
    , desc_categoria_franquicia
FROM monchis_common.dim_franquicia_sucursal
)

, actividad_monchis AS (
SELECT

    o.id_usuario
    , COUNT (DISTINCT o.id_orden) AS cant_ordenes_monchis
    , COUNT (DISTINCT CASE WHEN o.desc_estado_orden = 'Entregada' THEN o.id_orden END) AS cant_ordenes_entregadas_monchis
    , COUNT (DISTINCT CASE WHEN 
                                o.desc_estado_orden = 'Entregada' 
                                AND DATE (o.ts_fecha_orden_confirmada) BETWEEN DATE (DATE_ADD('day', -30, CURRENT_DATE)) AND DATE(CURRENT_DATE) 
                            THEN o.id_orden 
                    END) 
    AS cant_ordenes_entregadas_monchis_ultimo_mes
 
    
FROM monchis_common.fact_orden o
LEFT JOIN franquicia_sucursal f
    ON o.id_franquicia = f.id_franquicia
    AND o.id_sucursal = f.id_sucursal

WHERE f.desc_categoria_franquicia NOT IN ('Apuestas', 'Carga de Saldo')
and  partition_date>='2025-06-01'
GROUP BY 1
)
select * from actividad_monchis 



select * from dim_usuario where email='amvd96-@hotmail.com'
		
		
		