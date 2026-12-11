/*
11. Pagar con tarjeta de débito
11.1 Definición
Los clientes suman 50 upys por cada compra con tarjeta de débito desde Gs. 20.000.
Pueden sumar hasta 1.000 upys por esta acción. Aplica para pagos en guaraníes y en
moneda extranjera. Incluye compras online, con la tarjeta física y a través de Apple o
Google Pay.
11.2 Acreditación
Estos upys se acreditan luego de la compra en un máximo de 72 horas hábiles.
11.3 Vigencia
Los upys sumados por esta acción tienen una vigencia de 31 días consecutivos desde su
acreditación. Pasados los 31 días, los upys vencen automáticamente.
11.4 Exclusiones
Se excluyen los pagos a través de débito automático y con QR.
*/

WITH
COD_PERSONA AS (
    SELECT DISTINCT COD_PERSONA, NRO_CUENTA
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE 1=1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-10-05'
        AND RELACION ='P'
),
DOCUMENTO AS (
    SELECT DISTINCT cod_persona, nro_documento, nom_completo
    FROM ueno_staging.ueno_bankitti_ba_personas A
    WHERE 1=1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-10-05'
),
TRX_TC_TD AS (
    SELECT
        DATE(SUBSTRING(fec_operacion, 1, 10)) AS date_dt,
        nro_comprobante,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
    
    FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A
    WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN date_add('day', -31, current_date - interval '1' day) AND (current_date - interval '1' day)
        AND cod_ica_adquiriente IN ('1863', '34038')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO')
        AND cast(imp_mon_movimiento as decimal(38,2)) >= 20000 --en moneda local
        and a.nro_cuenta <> a.cta_externa
        
),
upys_otorgados AS (
    SELECT -- *
        cod_persona,
       cant_puntos_totales as upys_acreditados
    FROM
        stk_ben_upy_cliente
    WHERE 1=1
        AND partition_date = '2025-10-31'
       --AND cod_persona ='690695'-- '779972'--'690695'--1606525
        AND cod_tipo_evento = '18'
),
CRUCE AS (
    SELECT
         c.cod_persona, 
        COUNT(nro_comprobante) as TRX,
        max(date_dt) as fecha_trx_max,
        min(date_dt) as fecha_trx_min,
        COUNT(nro_comprobante) * 50 as UPYS_POR_TRANSACCION
    FROM TRX_TC_TD A
    LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
    LEFT JOIN DOCUMENTO C ON C.COD_PERSONA = B.COD_PERSONA
    WHERE 1=1
    group by 1
),

conteo as (
SELECT
    c.cod_persona, 
    TRX,
     CASE WHEN UPYS_POR_TRANSACCION>1000 THEN 1000 ELSE UPYS_POR_TRANSACCION END AS UPYS_POR_TRANSACCION,
    UPYS_ACREDITADOS,
    fecha_trx_min,
    fecha_trx_max
    
FROM CRUCE C
JOIN upys_otorgados U ON C.COD_PERSONA = U.COD_PERSONA
)
select * from conteo
where UPYS_POR_TRANSACCION>UPYS_ACREDITADOS

/*
11. Pagar con tarjeta de débito
11.1 Definición
Los clientes suman 50 upys por cada compra con tarjeta de débito desde Gs. 20.000.
Pueden sumar hasta 1.000 upys por esta acción. Aplica para pagos en guaraníes y en
moneda extranjera. Incluye compras online, con la tarjeta física y a través de Apple o
Google Pay.
11.2 Acreditación
Estos upys se acreditan luego de la compra en un máximo de 72 horas hábiles.
11.3 Vigencia
Los upys sumados por esta acción tienen una vigencia de 31 días consecutivos desde su
acreditación. Pasados los 31 días, los upys vencen automáticamente.
11.4 Exclusiones
Se excluyen los pagos a través de débito automático y con QR.
*/



WITH
COD_PERSONA AS (
    SELECT DISTINCT COD_PERSONA, NRO_CUENTA
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE 1=1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-10-05'
        AND RELACION ='P'
),
DOCUMENTO AS (
    SELECT DISTINCT cod_persona, nro_documento, nom_completo
    FROM ueno_staging.ueno_bankitti_ba_personas A
    WHERE 1=1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = DATE '2025-10-05'
),
TRX_TC_TD AS (
    SELECT
        DATE(SUBSTRING(fec_operacion, 1, 10)) AS date_dt,
        nro_comprobante,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END nro_cuenta
    
    FROM ueno_staging.ueno_tarjetas_ah_con_dia_det A
    WHERE DATE(SUBSTRING(fec_operacion,1,10)) BETWEEN date_add('day', -31, current_date - interval '1' day) AND (current_date - interval '1' day)
        AND cod_ica_adquiriente IN ('1863', '34038')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO', 'DEV. CONSUMO CONTADO')
        AND cast(imp_mon_movimiento as decimal(38,2)) = 20000 --en moneda local
        and a.nro_cuenta <> a.cta_externa
        
),
balance as (  
    select  person_code as cod_persona ,
          cast(balance as bigint) as balance,
          cast(level as int) as level_balance,
           mb.member_id
    from itti_staging.itti_loyalty_member_balance mb
    JOIN UENO_STAGING.ueno_hup_api_customers c ON mb.member_id = c.GV_ID
    where mb.partition_date =(select max(partition_date) from itti_staging.itti_loyalty_member_balance )
),
 new_upys_otorgados as (
        SELECT 
          DISTINCT c.PERSON_CODE AS cod_persona,
          SUM(case when date(expiration_date)>(current_date - interval '1' day) then CAST(ma.points AS BIGINT) * CAST(ma.movement_type AS BIGINT) else 0 end) AS  upys_acreditados
    FROM itti_staging.itti_loyalty_loyalty_member_account ma
        JOIN itti_staging.itti_loyalty_loyalty_event e ON ma.event_id = e.event_id
        JOIN itti_staging.itti_loyalty_configuration_event_type et ON e.event_type_id = et.event_type_id
        JOIN UENO_STAGING.ueno_hup_api_customers c ON ma.member_id = c.GV_ID
    WHERE 1=1
      AND ma.business_unit_id = '1'
      and date(ma.partition_date)>date'2025-07-01'
      and date(e.partition_date)>date'2025-07-01'
      AND CAST(ma.points AS BIGINT) * CAST(ma.movement_type AS BIGINT) > 0
      AND et.event_type_id='18'
      --AND PERSON_CODE = '1209969'
    group by 1
 ),
CRUCE AS (
    SELECT
         c.cod_persona, 
        COUNT(nro_comprobante) as TRX,
        max(date_dt) as fecha_trx_max,
        min(date_dt) as fecha_trx_min,
        COUNT(nro_comprobante) * 50 as UPYS_POR_TRANSACCION
    FROM TRX_TC_TD A
    LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
    LEFT JOIN DOCUMENTO C ON C.COD_PERSONA = B.COD_PERSONA
    WHERE 1=1
    group by 1
),

conteo as (
SELECT
    c.cod_persona, 
    TRX,
     CASE WHEN UPYS_POR_TRANSACCION>1000 THEN 1000 ELSE UPYS_POR_TRANSACCION END AS UPYS_POR_TRANSACCION,
    UPYS_ACREDITADOS as UPYS_TD,
    fecha_trx_min,
    fecha_trx_max,
    balance,
    level_balance,
    member_id
FROM CRUCE C
LEFT JOIN new_upys_otorgados U ON C.COD_PERSONA = U.COD_PERSONA
LEFT JOIN balance B ON U.COD_PERSONA = B.COD_PERSONA
)
select *,
CASE WHEN UPYS_TD=1000 THEN 0 
     WHEN UPYS_TD+UPYS_POR_TRANSACCION<=1000 THEN UPYS_POR_TRANSACCION
     WHEN UPYS_TD+UPYS_POR_TRANSACCION>1000 THEN 1000-UPYS_TD
     ELSE NULL END AS UPYS_A_DAR
from conteo
--where UPYS_POR_TRANSACCION>UPYS_ACREDITADOS