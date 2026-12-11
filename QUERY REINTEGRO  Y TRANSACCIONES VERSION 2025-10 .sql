WITH
COD_PERSONA AS (
    SELECT DISTINCT
        cod_persona,
        nro_cuenta 
    FROM
        ueno_staging.ueno_bankitti_ge_cta_clientes
    WHERE
        1 = 1
        AND DATE(SUBSTRING(partition_date, 1, 10)) = (select max( DATE(SUBSTRING(partition_date, 1, 10))) from ueno_staging.ueno_bankitti_ge_cta_clientes ) -- Asumo que esta fecha es correcta para el mapeo.
        AND relacion = 'P'
),
TRX_TC_TD AS (
    SELECT
        DATE(SUBSTRING(fec_operacion, 1, 10)) AS date_dt,
        nro_comprobante,
        cod_comercio AS commerce_code,
        nom_comercio AS commerce_name,
        cod_autorizacion,
        imp_mon_movimiento AS amount,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN a.cta_externa ELSE a.nro_cuenta END nro_cuenta,
        CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'debito' ELSE 'credito' END tipo_tarjeta,
        cod_ica_adquiriente,
        mcc
    FROM
        ueno_staging.ueno_tarjetas_ah_con_dia_det A
    WHERE
        DATE(SUBSTRING(fec_operacion, 1, 10)) BETWEEN DATE '2025-01-01' AND DATE '2025-09-30'
        AND cod_ica_adquiriente IN ('34038', '1863')
        AND des_movimiento NOT IN ('ADELANTO DE EFECTIVO', 'RETIRO EN EFECTIVO')
        AND CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'S' ELSE PROCESADO  END = 'S'
        AND upper(nom_comercio) LIKE '%FARMACENTER%'
),
TRX_QR AS (
	SELECT DATE(SUBSTRING(transaction_date, 1, 10)) AS date_dt,
		ticket_number AS nro_comprobante,
		commerce_code,
		commerce_name,
		authorization_number AS cod_autorizacion,
		'0' AS id_auto,
		transaction_amount AS amount,
		customer_account_number AS nro_cuenta,
		'QR' AS tipo_tarjeta,
		'0' AS cod_ica_adquiriente,
		mcc_code AS MCC,
		'0' AS CUOTAS,
		'S' AS procesado,
		NULL AS request_id,
		IDENTIFICADOR
	FROM ueno_staging.ueno_bankitti_ta_bus_transacciones
	WHERE 1 = 1
		AND DATE(SUBSTRING(transaction_date, 1, 10)) BETWEEN DATE '2025-01-01'
		AND DATE '2025-09-30'
		AND Provide_Service_Code in ('TDQR', 'STQR')
		AND response_description = 'APROBADA' --AND ticket_number='4071549758'
		AND UPPER(commerce_name) LIKE ('%FARMACENTER%') 
),

CRUCE_TC_TD AS (
            SELECT date_dt
                   ,nro_comprobante
                   ,CAST( commerce_code AS bigint ) commerce_code
                   ,commerce_name
                   ,cod_autorizacion
                   ,CAST(split(amount, ',')[1] AS INT) amount 
                   ,A.nro_cuenta
                   ,cod_persona
                   ,tipo_tarjeta
                   ,cod_ica_adquiriente
            FROM TRX_TC_TD A
            LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
            WHERE 1=1 
            ORDER BY COD_PERSONA ASC ,DATE_DT ASC
),
CRUCE_QR AS (
            SELECT date_dt--SI
                   ,nro_comprobante
                   ,CAST( commerce_code AS bigint ) commerce_code
                   ,commerce_name--SI
                   ,cod_autorizacion
                   ,CAST(split(amount, ',')[1] AS INT) amount 
                   ,A.nro_cuenta
                   ,cod_persona
                   ,tipo_tarjeta
                   ,cod_ica_adquiriente
            FROM TRX_QR A
            LEFT JOIN COD_PERSONA B ON A.NRO_CUENTA = B.NRO_CUENTA
            WHERE 1=1 
            ORDER BY COD_PERSONA ASC ,DATE_DT ASC
),
CRUCE_ALL AS (
    SELECT * FROM CRUCE_TC_TD
    UNION ALL
    SELECT * FROM CRUCE_QR

)

select  
        DATE_FORMAT(DATE_TRUNC('month', date_dt), '%Y-%m') AS PERIODO,
        upper(tipo_tarjeta) as tipo_tarjeta,
        SUM(amount) as VENTA ,
        count(distinct cod_persona) as CLIENTES,
        count(distinct nro_comprobante) as TRX,
        SUM(amount)/count(distinct nro_comprobante) TKT_PROM,
        SUM(amount)/count(distinct cod_persona) EXPENDING,
        count(distinct nro_comprobante)/count(distinct cod_persona) as TRX_CLIENTE

        
    
from  CRUCE_ALL 
group by 1,2
ORDER BY 1


----------------------------------------------------------------------------------------------------TRANSACCIONAL FIN------------------------------------------------------
WITH
 REINTEGRO AS (  
            SELECT  DATE_TRUNC('MONTH',COALESCE((ts_fecha_reintegro - INTERVAL '3' HOUR),(ts_fecha_compra - INTERVAL '3' HOUR )) )  Periodo
                   ,COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra   - INTERVAL '3' HOUR  )) ts_fecha_reintegro
                   ,f.ts_fecha_compra
                   ,f.id_operacion
                   ,f.cod_persona 
                   ,f.desc_medio_pago
                   ,f.cod_comercio
                   ,f.cod_nivel_loyalty
                   ,CAST( f.fc_monto_reintegro_lc AS bigint) fc_monto_reintegro_lc
                   ,f.desc_tipo_fuente
                   ,desc_comercio
            FROM ueno_common.fact_ben_reintegro F 
            WHERE 1=1
            and UPPER(desc_categoria_promocion) LIKE ('%FARMA%') 
            AND UPPER(desc_comercio) LIKE ('%FARMACENTER%')
            AND COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra   - INTERVAL '3' HOUR  ))  BETWEEN DATE '2025-01-01' AND DATE '2025-09-30' 
            and flag_reversado = false
            and desc_tipo_fuente NOT IN ('MIGRATION') 
            
 )
 
 SELECT 
        Periodo,
        desc_medio_pago as tipo_tarjeta,
        count(distinct cod_persona)as clientes_con_reintegro,
        SUM(fc_monto_reintegro_lc)as monto_reintegro,
        count(DISTINCT id_operacion)as cant_transac

 FROM REINTEGRO R
 group by 1,2
---------------------------------------------------REINTEGRO FIN-------------------------------------------------------------------------------------------------------------------------




















