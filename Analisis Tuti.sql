WITH relevant_fc AS (
  SELECT *
  FROM tuti_common.fact_carrito
  
),

last_ts AS (
  SELECT
    id_carrito,
    id_evento,
    MAX(ROW(
      CAST(ts_fecha_update AS TIMESTAMP),
      CAST(ingested_timestamp AS TIMESTAMP)
    )) AS max_ts
  FROM relevant_fc
  GROUP BY id_carrito, id_evento
),
pago_priorizado AS (
  SELECT
    fp.id_checkout,
    fp.id_carrito,
    fp.nombre_cliente_factura,
    fp.desc_tipo_documento_cliente_factura,
    CASE
        WHEN strpos(fp.nro_documento_cliente_factura, '-') > 0 THEN substr(fp.nro_documento_cliente_factura, 1, strpos(fp.nro_documento_cliente_factura, '-') - 1)
        ELSE  fp.nro_documento_cliente_factura
    END AS nro_doc,
   -- fp.nro_documento_cliente_factura,
    fp.correo_electronico_cliente_factura,
    fp.desc_forma_pago,
    fp.fc_monto_precio_total,
    fp.desc_forma_pago_proveedor,
    fp.desc_tipo_plataforma_pago,
    fp.desc_estatus_pago,
    ROW_NUMBER() OVER (PARTITION BY fp.id_carrito ORDER BY CASE WHEN fp.desc_estatus_pago LIKE '%REFUND%' THEN 1 ELSE 2 END,
                        fp.ts_fecha_update DESC ) AS rn_pago
  FROM tuti_common.fact_pago fp

),
carritos_actualizados AS (
  SELECT
    fc.*,p.nro_doc
  FROM relevant_fc fc
  JOIN last_ts lt
    ON fc.id_carrito = lt.id_carrito
   AND fc.id_evento = lt.id_evento
   AND ROW(
         CAST(fc.ts_fecha_update AS TIMESTAMP),
         CAST(fc.ingested_timestamp AS TIMESTAMP)
       ) = lt.max_ts
    LEFT JOIN pago_priorizado p
     ON fc.id_carrito = p.id_carrito
     AND p.rn_pago = 1            
),

base_carritos AS (
  SELECT 
    fc.id_usuario,
    fc.nro_doc,
    fc.id_evento,
    fc.nombre_evento,
    fc.cant_tickets,
    fc.fc_monto_total,
    fc.ts_fecha_inicio_carrito,
    fc.desc_estado_carrito,
    de.desc_tipo_evento,
    de.desc_productora,
    CASE 
      WHEN UPPER(de.desc_productora) LIKE '%SPORTIVO%' THEN de.desc_productora
      WHEN de.desc_productora LIKE '%CLUB%' THEN de.desc_productora
      ELSE NULL
    END AS club_detectado

  FROM carritos_actualizados fc
  JOIN tuti_common.dim_evento de ON fc.id_evento = de.id_evento
  WHERE de.desc_tipo_evento = 'SPORT'
),

resumen_usuario AS (
  SELECT 
    id_usuario,
    nro_doc,
    COUNT(*) AS total_carritos,
    COUNT(DISTINCT id_evento) AS eventos_distintos,
    SUM(cant_tickets) AS total_tickets,
    SUM(fc_monto_total) AS total_gastado,
    SUM(CASE WHEN desc_estado_carrito IN ('PAID','ACQUIRED','REDEEMED') THEN fc_monto_total ELSE 0 END) AS gastado_real,
    COUNT(DISTINCT desc_tipo_evento) AS tipos_evento_distintos,
    
    SUM(CASE WHEN desc_estado_carrito IN ('PAID','ACQUIRED','REDEEMED') THEN 1 ELSE 0 END) AS carritos_emitidos,
    SUM(CASE WHEN desc_estado_carrito = 'CANCELED' THEN 1 ELSE 0 END) AS carritos_cancelados,
    SUM(CASE WHEN desc_estado_carrito NOT IN ('PAID','ACQUIRED','REDEEMED','CANCELED') THEN 1 ELSE 0 END) AS carritos_no_emitidos
  FROM base_carritos
  GROUP BY id_usuario,2
),

ranking_club AS (
  SELECT 
    id_usuario,
    club_detectado,
    SUM(cant_tickets) AS tickets_por_club,
    ROW_NUMBER() OVER (PARTITION BY id_usuario ORDER BY SUM(cant_tickets) DESC) AS rn
  FROM base_carritos
  WHERE club_detectado IS NOT NULL
  GROUP BY id_usuario, club_detectado
),

club_favorito AS (
  SELECT id_usuario, club_detectado AS club_favorito
  FROM ranking_club
  WHERE rn = 1
),
DOCUMENTO AS (
        SELECT DISTINCT cod_persona,nro_documento,nom_completo
        FROM ueno_staging.ueno_bankitti_ba_personas A 
        WHERE 1=1 
               AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-04-30'
               --AND nro_documento = '324032'
),
COD_PERSONA AS ( 
        SELECT DISTINCT COD_PERSONA,NRO_CUENTA 
        FROM ueno_staging.ueno_bankitti_ge_cta_clientes
        WHERE 1=1 
              AND DATE(SUBSTRING(partition_date,1,10)) = DATE '2025-04-30'
              AND RELACION ='P'
)--,
-- Segmentación Final
SELECT 
  ru.id_usuario,
  ru.nro_doc,
  d.cod_persona,
  CLI.NRO_CUENTA,
  ru.total_carritos,
  ru.eventos_distintos,
  ru.total_tickets,
  ru.total_gastado,
  ru.gastado_real,
  ru.tipos_evento_distintos,
  ru.carritos_emitidos,
  ru.carritos_cancelados,
  ru.carritos_no_emitidos,
  cf.club_favorito,

  CASE 
    WHEN ru.carritos_emitidos = 0 THEN 'No Emisor'
    WHEN ru.total_tickets >= 10 AND ru.eventos_distintos >= 5 THEN 'Frecuente'
    WHEN ru.total_tickets >= 5 AND ru.eventos_distintos = 1 THEN 'Enganchado'
    WHEN ru.eventos_distintos >= 5 AND ru.total_tickets < 5 THEN 'Explorador'
    WHEN ru.total_carritos > 5 AND (ru.carritos_cancelados * 1.0 / ru.total_carritos) > 0.4 THEN 'Cancelador Recurrente'
    ELSE 'Ocasional'
  END AS segmento_usuario

FROM resumen_usuario ru
LEFT JOIN club_favorito cf ON ru.id_usuario = cf.id_usuario
LEFT JOIN DOCUMENTO D ON ru.nro_doc = D.nro_documento
LEFT JOIN COD_PERSONA CLI ON D.cod_persona =CLI.COD_PERSONA  
 /*
    SELECT
    fp.id_checkout,
    fp.id_carrito,
    fp.nombre_cliente_factura,
    fp.desc_tipo_documento_cliente_factura,
   -- fp.nro_documento_cliente_factura,
    fp.correo_electronico_cliente_factura,
    fp.desc_forma_pago,
    fp.fc_monto_precio_total,
    fp.desc_forma_pago_proveedor,
    fp.desc_tipo_plataforma_pago,
    fp.desc_estatus_pago--,
    --ROW_NUMBER() OVER (PARTITION BY fp.id_carrito ORDER BY CASE WHEN fp.desc_estatus_pago LIKE '%REFUND%' THEN 1 ELSE 2 END,
                      --  fp.ts_fecha_update DESC ) AS rn_pago
  FROM tuti_common.fact_pago fp
    where  nro_documento_cliente_factura  in ('4758950','4758950-7')
*/

------------------------------------------------------------------
WITH relevant_fc AS (
  SELECT *
  FROM tuti_common.fact_carrito
),

last_ts AS (
  SELECT
    id_carrito,
    id_evento,
    MAX(ROW(
      CAST(ts_fecha_update AS TIMESTAMP),
      CAST(ingested_timestamp AS TIMESTAMP)
    )) AS max_ts
  FROM relevant_fc
  GROUP BY id_carrito, id_evento
),

carritos_actualizados AS (
  SELECT
    fc.*
  FROM relevant_fc fc
  JOIN last_ts lt
    ON fc.id_carrito = lt.id_carrito
   AND fc.id_evento = lt.id_evento
   AND ROW(
         CAST(fc.ts_fecha_update AS TIMESTAMP),
         CAST(fc.ingested_timestamp AS TIMESTAMP)
       ) = lt.max_ts
),

base_carritos AS (
  SELECT 
    fc.id_usuario,
    fc.id_evento,
    fc.nombre_evento,
    fc.cant_tickets,
    fc.fc_monto_total,
    fc.ts_fecha_inicio_carrito,
    fc.desc_estado_carrito,
    de.desc_tipo_evento,
    de.desc_productora,
    CASE 
      WHEN UPPER(de.desc_productora) LIKE '%SPORTIVO%' THEN de.desc_productora
      WHEN de.desc_productora LIKE '%CLUB%' THEN de.desc_productora
      ELSE NULL
    END AS club_detectado

  FROM carritos_actualizados fc
  JOIN tuti_common.dim_evento de ON fc.id_evento = de.id_evento
  WHERE de.desc_tipo_evento = 'SPORT'
),

resumen_usuario AS (
  SELECT 
    id_usuario,
    COUNT(*) AS total_carritos,
    COUNT(DISTINCT id_evento) AS eventos_distintos,
    SUM(cant_tickets) AS total_tickets,
    SUM(fc_monto_total) AS total_gastado,
    SUM(CASE WHEN desc_estado_carrito IN ('PAID','ACQUIRED','REDEEMED') THEN fc_monto_total ELSE 0 END) AS gastado_real,
    COUNT(DISTINCT desc_tipo_evento) AS tipos_evento_distintos,
    
    SUM(CASE WHEN desc_estado_carrito IN ('PAID','ACQUIRED','REDEEMED') THEN 1 ELSE 0 END) AS carritos_emitidos,
    SUM(CASE WHEN desc_estado_carrito = 'CANCELED' THEN 1 ELSE 0 END) AS carritos_cancelados,
    SUM(CASE WHEN desc_estado_carrito NOT IN ('PAID','ACQUIRED','REDEEMED','CANCELED') THEN 1 ELSE 0 END) AS carritos_no_emitidos
  FROM base_carritos
  GROUP BY id_usuario
),

ranking_club AS (
  SELECT 
    id_usuario,
    club_detectado,
    SUM(cant_tickets) AS tickets_por_club,
    ROW_NUMBER() OVER (PARTITION BY id_usuario ORDER BY SUM(cant_tickets) DESC) AS rn
  FROM base_carritos
  WHERE club_detectado IS NOT NULL
  GROUP BY id_usuario, club_detectado
),

club_favorito AS (
  SELECT id_usuario, club_detectado AS club_favorito
  FROM ranking_club
  WHERE rn = 1
)

-- Segmentación Final
SELECT 
  ru.id_usuario,
  ru.total_carritos,
  ru.eventos_distintos,
  ru.total_tickets,
  ru.total_gastado,
  ru.gastado_real,
  ru.tipos_evento_distintos,
  ru.carritos_emitidos,
  ru.carritos_cancelados,
  ru.carritos_no_emitidos,
  cf.club_favorito,

  CASE 
    WHEN ru.carritos_emitidos = 0 THEN 'No Emisor'
    WHEN ru.total_tickets >= 10 AND ru.eventos_distintos >= 5 THEN 'Frecuente'
    WHEN ru.total_tickets >= 5 AND ru.eventos_distintos = 1 THEN 'Enganchado'
    WHEN ru.eventos_distintos >= 5 AND ru.total_tickets < 5 THEN 'Explorador'
    WHEN ru.total_carritos > 5 AND (ru.carritos_cancelados * 1.0 / ru.total_carritos) > 0.4 THEN 'Cancelador Recurrente'
    ELSE 'Ocasional'
  END AS segmento_usuario

FROM resumen_usuario ru
LEFT JOIN club_favorito cf ON ru.id_usuario = cf.id_usuario

-------------------------------------------------------------------
WITH relevant_fc AS (
  SELECT *
  FROM tuti_common.fact_carrito
),

last_ts AS (
  SELECT
    id_carrito,
    id_evento,
    MAX( ROW(CAST(ts_fecha_update AS TIMESTAMP),CAST(ingested_timestamp AS TIMESTAMP))) AS max_ts
  FROM relevant_fc
  GROUP BY id_carrito, id_evento
),

ultimo_estado AS (
  SELECT
    fc.id_carrito,
    fc.id_evento,
    fc.desc_estado_carrito,
    fc.ts_fecha_update,
    fc.ingested_timestamp
  FROM relevant_fc fc
  JOIN last_ts lt
    ON fc.id_carrito = lt.id_carrito
   AND fc.id_evento = lt.id_evento
   AND ROW( CAST(fc.ts_fecha_update AS TIMESTAMP),CAST(fc.ingested_timestamp AS TIMESTAMP)) = lt.max_ts
),

carritos_unicos AS (
  SELECT DISTINCT
    fc.id_carrito,
    fc.id_evento,
    fc.id_usuario,
    fc.canal_operacion,
    fc.ts_fecha_inicio_carrito,
    fc.nombre_evento,
    fc.seccion_evento,
    fc.asiento_evento,
    fc.desc_tipo_producto,
    fc.nro_documento_cliente_nominado,
    fc.nombre_cliente_nominado,
    fc.fc_monto_subtotal_tarifa_c_impuesto,
    fc.fc_monto_total,
    fc.fc_monto_precio,
    fc.cant_tickets,
    ue.desc_estado_carrito,
    ue.ts_fecha_update AS ts_update_carrito
  FROM relevant_fc fc
  JOIN ultimo_estado ue
    ON fc.id_carrito = ue.id_carrito
   AND fc.id_evento = ue.id_evento
   AND fc.ts_fecha_update = ue.ts_fecha_update
   AND fc.ingested_timestamp = ue.ingested_timestamp
),
pago_priorizado AS (
  SELECT
    fp.id_checkout,
    fp.id_carrito,
    fp.nombre_cliente_factura,
    fp.desc_tipo_documento_cliente_factura,
     CASE
        WHEN strpos(fp.nro_documento_cliente_factura, '-') > 0 THEN substr(fp.nro_documento_cliente_factura, 1, strpos(fp.nro_documento_cliente_factura, '-') - 1)
        ELSE  fp.nro_documento_cliente_factura
    END AS  nro_documento_cliente_factura,
    fp.correo_electronico_cliente_factura,
    fp.desc_forma_pago,
    fp.fc_monto_precio_total,
    fp.desc_forma_pago_proveedor,
    fp.desc_tipo_plataforma_pago,
    fp.desc_estatus_pago,

    ROW_NUMBER() OVER (
      PARTITION BY fp.id_carrito
      ORDER BY 
        CASE WHEN fp.desc_estatus_pago LIKE '%REFUND%' THEN 1 ELSE 2 END,
        fp.ts_fecha_update DESC
    ) AS rn_pago
  FROM tuti_common.fact_pago fp
)--,

-- SELECT FINAL
SELECT *
FROM (

SELECT
  CASE
    WHEN cu.canal_operacion = 'BOX_OFFICE' THEN 'BOLETERIA'
    WHEN cu.canal_operacion = 'POINT_OF_SALE' THEN 'PUNTO DE VENTA'
    WHEN cu.canal_operacion = 'WEB' THEN 'WEB'
    ELSE cu.canal_operacion
  END AS canal,

  cu.id_carrito ,
  cu.id_usuario,
  CASE
    WHEN cu.desc_estado_carrito = 'PAID' THEN 'VENDIDO'
    WHEN cu.desc_estado_carrito = 'REDEEMED' THEN 'CORTESIA'
    WHEN cu.desc_estado_carrito = 'ACQUIRED' THEN 'CANJEADO'
    WHEN cu.desc_estado_carrito = 'CANCELED' THEN 'CANCELADO'
    ELSE cu.desc_estado_carrito
  END AS status_carrito,

  cu.ts_fecha_inicio_carrito AS fecha_carrito,
  DATE_FORMAT(cu.ts_fecha_inicio_carrito AT TIME ZONE 'America/Asuncion', '%Y-%m-%d') AS fecha_date,
  DATE_FORMAT(cu.ts_fecha_inicio_carrito AT TIME ZONE 'America/Asuncion', '%H:%i') AS hora,

  CASE
    WHEN EXTRACT(HOUR FROM cu.ts_fecha_inicio_carrito AT TIME ZONE 'America/Asuncion') BETWEEN 6 AND 11 THEN 'Mañana'
    WHEN EXTRACT(HOUR FROM cu.ts_fecha_inicio_carrito AT TIME ZONE 'America/Asuncion') BETWEEN 12 AND 18 THEN 'Tarde'
    ELSE 'Noche'
  END AS franja_horaria,
  cu.nombre_evento ,
  cu.seccion_evento ,
  cu.asiento_evento ,
  regexp_replace(regexp_replace(de.ubicacion_evento,'--.*$',''),'-',' ') AS "lugar_evento",
  DATE_FORMAT(de.dt_fecha_inicio_evento,'%d-%m-%Y') AS "fecha_evento",
  cu.fc_monto_subtotal_tarifa_c_impuesto AS "service_fee",
  cu.cant_tickets AS "cantidad_tkts",
  cu.fc_monto_total AS "Precio",
  de.desc_productora AS "Productora",
  cu.fc_monto_total * cu.cant_tickets AS "precio_total",
  'tuti' AS empresa,
  DATE_FORMAT(cu.ts_update_carrito AT TIME ZONE 'America/Asuncion', '%d-%m-%Y %H:%i:%s') AS "fecha_update_carrito",
 -- tp.aplicativo,
  de.desc_productora,
  de.desc_tipo_evento ,
  CASE WHEN cu.desc_estado_carrito IN ('PAID','ACQUIRED','REDEEMED') THEN 1 ELSE 0 END AS "flag_emitted",
  CASE WHEN cu.desc_estado_carrito = 'CANCELED' THEN 1 ELSE 0 END AS "flag_cancelled",
  CASE WHEN p.desc_estatus_pago LIKE '%REFUND%' THEN 1 ELSE 0 END AS "flag_refunded",
  CASE WHEN cu.desc_estado_carrito NOT IN ('PAID','ACQUIRED','REDEEMED') THEN 1 ELSE 0 END AS "flag_no_emision",
  p.id_checkout ,
  p.id_carrito ,
  p.nombre_cliente_factura,
  p.desc_tipo_documento_cliente_factura ,
  p.nro_documento_cliente_factura ,
  p.correo_electronico_cliente_factura ,
  p.desc_forma_pago ,
  p.fc_monto_precio_total ,
  p.desc_forma_pago_proveedor ,
  p.desc_tipo_plataforma_pago,
  p.desc_estatus_pago

FROM carritos_unicos cu
JOIN tuti_common.dim_evento de
  ON cu.id_evento = de.id_evento
LEFT JOIN pago_priorizado p
  ON cu.id_carrito = p.id_carrito
 AND p.rn_pago = 1
) sub_final