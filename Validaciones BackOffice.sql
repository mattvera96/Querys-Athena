----data de los locales----
select *  FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet  --cod_comercio pk --- tiene brand id ambos van a marca_comercio
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '1' day
-------------------------------
SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet ---clave FK Y PK  "beneficio_indice" ,"target" = si es store = cod_comercio or brand id_brand backoffice DE COMERCIOS
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '1' day
----------- -------------------------------
SELECT * 
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet  ------ PK "beneficio_indice" USA DE INTERMEDIA A MARCA COMERCIO DONDE VIENE LA CONFIGURACION DE CADA PROMOCION POR NIVEL
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '1' day
       and benedicio_indice='39'
------- --------------------------- ---------------------------
SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '1' day
      and beneficios_indice = '39'
      
select * from itti_loyalty_recobro_backoffice_gsheet    
      
      
      
-- 1. Duplicados en BENEFICIOS (No hay)
SELECT beneficios_indice, COUNT(*) AS registros
FROM adhoc_staging.itti_loyalty_beneficios_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY
GROUP BY 1
HAVING COUNT(*) > 1;

-- 2. Duplicados en BENEFICIOS_MARCA_COMERCIO (clave: beneficio_indice + target + comercio_brand_o_cod) si hay
SELECT beneficio_indice, target, comercio_brand_o_cod, COUNT(*) AS duplicados
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY
GROUP BY 1, 2, 3
HAVING COUNT(*) > 1;
------- identificando duplicados-----

SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY
and beneficio_indice = '43' and comercio_brand_o_cod = '2683449'

SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY
and beneficio_indice = '79' and comercio_brand_o_cod = '900000000004582'

-- 3. Duplicados en BENEFICIOS_NIVEL (clave: beneficio_indice + nivel) No hay
SELECT benedicio_indice, nivel, COUNT(*) AS duplicados
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
GROUP BY 1, 2
HAVING COUNT(*) > 1;

-- 4. Duplicados en RECOBRO (clave: beneficio_indice + brand_cod + nivel)---- aun no verifique 
SELECT benedicio_indice, nivel, COUNT(*) AS duplicados
FROM adhoc_staging.itti_loyalty_recobro_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
GROUP BY 1,2
HAVING COUNT(*) > 1;

-- 5. Duplicados en COMERCIOS (clave: comercio_cod) si hay duplicados
SELECT comercio_cod, COUNT(*) AS duplicados
FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet
WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
GROUP BY comercio_cod
HAVING COUNT(*) > 1;

-- 6. Nulos en campos clave en BENEFICIOS_MARCA_COMERCIO  -- no hay nulos raros
SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE (beneficio_indice IS NULL OR comercio_brand_o_cod IS NULL OR target IS NULL)
  AND DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY;

-- 7. Nulos en campos clave en BENEFICIOS_NIVEL
SELECT *
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet
WHERE (beneficio_indice IS NULL OR nivel IS NULL)
  AND DATE(partition_date) = CURRENT_DATE - INTERVAL '1' DAY;

-- 8. Verificar target='STORE' con IDs que no existen en COMERCIOS---  no hay errores Bienn
SELECT DISTINCT target, comercio_brand_o_cod
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE target = 'STORE'
and DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
  AND comercio_brand_o_cod NOT IN (
        SELECT DISTINCT CAST(comercio_cod AS VARCHAR)
        FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet
        WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
    );

-- 9. Verificar target='STORE_BRAND' con IDs que no existen como brand
SELECT DISTINCT target, comercio_brand_o_cod
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet
WHERE target = 'STORE_BRAND'
and DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
  AND comercio_brand_o_cod NOT IN (
        SELECT DISTINCT comercio_brand_cod
        FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet
        WHERE DATE(partition_date) = CURRENT_DATE - INTERVAL '2' DAY
    );
      
	  
------------------------------------------------------------------------------------------------------------------------------------
WITH 
FECHA_INICIO AS (SELECT DATE '2025-06-01'AS FECHA ),
FECHA_FIN    AS (SELECT DATE '2025-06-30'AS FECHA ),
FECHA_CORTE AS (
    SELECT MAX(DATE(SUBSTRING(partition_date,1,10))) FECHA
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
    WHERE DATE(SUBSTRING(partition_date, 1, 10)) >= CURRENT_DATE - INTERVAL '5' DAY 
          AND RELACION ='P'
),
PERSONA AS (
        SELECT COD_PERSONA,NRO_CUENTA 
        FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
        WHERE 1=1 
              AND DATE(SUBSTRING(partition_date,1,10)) = (SELECT FECHA FROM FECHA_CORTE)
),
NIVEL AS (
        SELECT DATE(partition_date) FECHA_NIVEL 
               ,COD_PERSONA
               ,CAST(LEVEL AS bigint) AS NIVEL_ACTUAL
               ,CASE WHEN CAST(BALANCE AS bigint) < 3000 THEN 1
                     WHEN CAST(BALANCE AS bigint) < 6000 THEN 2
                     WHEN CAST(BALANCE AS bigint) < 8000 THEN 3
                     WHEN CAST(BALANCE AS bigint) < 10000 THEN 4
                     ELSE 5 END NIVEL_VARIABLE
        FROM itti_staging.itti_loyalty_member_balance A 
        FULL JOIN (
                    SELECT DISTINCT PERSON_CODE AS COD_PERSONA,GV_ID AS MEMBER_ID
                    FROM UENO_STAGING.ueno_hup_api_customers 
        ) B 
        ON RTRIM(LTRIM(A.member_id))=RTRIM(LTRIM(B.member_id)) 
        WHERE 1=1 
              AND DATE(partition_date) BETWEEN (SELECT FECHA FROM FECHA_INICIO) AND (SELECT FECHA FROM FECHA_FIN)   
),
TRANSACCIONAL AS (
SELECT  TRY_CAST((substring(fec_operacion,1,10)) AS DATE) FECHA_COMPRA
        ,hor_operacion AS HORA_COMPRA 
        ,NRO_TARJETA
        ,CASE WHEN SUBSTR(NRO_TARJETA,1,6) = '536090' THEN 'TC_BLACK' ELSE 'TC_CLASICA' END TIPO_TARJETA_SEGMENTO
        ,TRY_CAST(COD_COMERCIO AS bigint) COD_COMERCIO
        ,NOM_COMERCIO
        ,CAST(cast(replace(imp_mon_movimiento, ',', '.') as decimal(18,2)) AS bigint) AS VALOR_COMPRA
        ,COD_POS_COMERCIO
        ,COD_AUTORIZACION
        ,NRO_COMPROBANTE
        ,ID_AUTO
        ,ID_COD_AUTO
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END NRO_CUENTA
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'DEBITO' ELSE 'CREDITO' END TIPO_TARJETA  
        ,CASE WHEN cod_ica_adquiriente = '34038' THEN 'UPAY'
              WHEN cod_ica_adquiriente = '19696' THEN 'DINELCO'
              WHEN cod_ica_adquiriente = '1863'  THEN 'BANCARD' 
              ELSE 'OTRO' END PROCESADORA  
        ,MCC 
        ,can_pla_cuotas AS CANT_CUOTAS
        ,NOM_TERMINAL
        ,TOKEN
        ,CASE WHEN billetera = '103' THEN 'APPLE PAY'
              WHEN billetera = '216' THEN 'GOOGLE PAY'
              WHEN billetera = '337' THEN 'GARMIN PAY'
              WHEN billetera = '897' THEN 'UENO APP NFC'
              WHEN billetera = '327' THEN 'ECOMMERCE' ELSE 'OTRO' END BILLETERA
FROM ueno_staging.ueno_tarjetas_ah_con_dia_det  a
WHERE CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'S' ELSE PROCESADO  END = 'S'
      AND procesado = 'S'
      AND UPPER(des_movimiento) NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO') 
      AND cod_movimiento != '801' 
      AND TRY_CAST((substring(fec_operacion,1,10)) AS DATE) BETWEEN (SELECT FECHA FROM FECHA_INICIO) AND (SELECT FECHA FROM FECHA_FIN)   
      AND a.nro_cuenta = a.cta_externa
),
ALBIRROJA AS (

SELECT
     B.COD_PERSONA,
     'TC_ALBIRROJA' as TIPO_TARJETA_SEGMENTO
FROM ueno_staging.ueno_bankitti_ta_tarjetas t
INNER JOIN ( SELECT MAX(partition_date) AS max_p FROM ueno_staging.ueno_bankitti_ta_tarjetas WHERE DATE(partition_date) >= DATE_ADD('DAY', -7, DATE(CURRENT_DATE))) md ON partition_date=md.max_p
INNER JOIN  ueno_staging.ueno_bankitti_ta_imp_dat_embozados em  ON t.nro_cuenta=em.nro_cuenta
LEFT JOIN ueno_staging.ueno_bankitti_ba_personas b ON b.cod_persona=em.cod_persona  and t.partition_date=b.partition_date
WHERE 1=1
      AND em.COD_COLOR  IN ('19052024')
      AND em.estado = 'E'
      AND t.vigente= 'S'
      AND t.cod_estado in ('6','14')
GROUP BY 1,2
),
CONDICIONES AS (
WITH 
COMERCIOS AS (
SELECT comercio_cod
       ,comercio_desc
       ,comercio_cod_switch
       ,comercio_cod_cl
       ,comercio_cod_store
       ,comercio_cod_persona_empresa
       ,comercio_ruc
       ,comercio_brand_cod
       ,comercio_brand_desc
       ,procesadora_cod
       ,procesadora_desc
       ,comercio_fecha_inicio
       ,comercio_fecha_fin
FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS_MARCA_COMERCIO AS (
SELECT beneficio_indice
       ,target
       ,comercio_brand_o_cod
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS_NIVEL AS (
SELECT benedicio_indice
       ,nivel
       ,CAST(REPLACE(reintegro_porcentaje,',','.') AS double) REINTEGRO_PORCENTAJE 
       ,CAST(tope_compra AS bigint ) TOPE_COMPRA
       ,CAST(tope_reintegro AS bigint ) TOPE_REINTEGRO 
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS AS (
SELECT beneficios_indice
       ,beneficios_tipo
       ,beneficios_desc
       ,beneficio_cat
       ,medio_pago
       ,upay
       ,bancard
       ,fecha_inicio
       ,fecha_fin
       ,periodo
       ,l
       ,m
       ,x 
       ,j 
       ,v 
       ,s 
       ,d 
       ,flag_activo
       ,tipo_procesamiento
       ,partition_date
FROM adhoc_staging.itti_loyalty_beneficios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BBDD AS (
SELECT *
FROM COMERCIOS C 
LEFT JOIN BENEFICIOS_MARCA_COMERCIO BM  ON (C.comercio_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE') OR (C.comercio_brand_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE_BRAND')
-- LEFT JOIN RECOBRO R ON BM.beneficio_indice = R.benedicio_indice AND BM.comercio_brand_o_cod = R.brand_cod
LEFT JOIN BENEFICIOS_NIVEL BN ON BM.beneficio_indice = BN.benedicio_indice 
LEFT JOIN BENEFICIOS B ON BM.beneficio_indice = B.beneficios_indice 
)

SELECT DISTINCT CAST(COMERCIO_COD AS bigint) AS COD_COMERCIO 
       ,comercio_brand_desc
       ,beneficios_desc AS BOLSA
       ,CAST(NIVEL AS bigint) AS NIVEL 
       ,MEDIO_PAGO
       ,reintegro_porcentaje
       ,tope_compra
       ,tope_reintegro
       ,DATE(fecha_inicio) FECHA_INICIO
       ,DATE(fecha_fin) FECHA_FIN 
       ,periodo
FROM BBDD 
WHERE PERIODO = '202506'
      --AND UPPER(MEDIO_PAGO) like '%BLACK%'
    and UPPER(beneficios_desc) LIKE '%BLACK%'
   --  AND TIPO_PROCESAMIENTO = 'AUTOMATICO'
   --    and beneficios_indice = '39'
      
      ),
UNIFICADO AS (
SELECT W.*
       ,COMERCIO_BRAND_DESC 
       ,BOLSA
       ,NIVEL 
       ,REINTEGRO_PORCENTAJE 
       ,TOPE_COMPRA 
       ,TOPE_REINTEGRO
       ,FECHA_INICIO
       ,FECHA_FIN 
       ,PERIODO 
       ,ROW_NUMBER() OVER(PARTITION BY NRO_COMPROBANTE ORDER BY FECHA_COMPRA ASC ) RN 
FROM (
        SELECT FECHA_COMPRA 
               ,HORA_COMPRA
               ,CAST(P.COD_PERSONA AS bigint)COD_PERSONA 
               ,TIPO_TARJETA
               ,CASE WHEN A.TIPO_TARJETA_SEGMENTO IS NULL THEN T.TIPO_TARJETA_SEGMENTO ELSE A.TIPO_TARJETA_SEGMENTO END TIPO_TARJETA_SEGMENTO
               ,T.COD_COMERCIO
               ,VALOR_COMPRA 
               ,NRO_COMPROBANTE
               ,ID_AUTO 
               ,PROCESADORA
               ,NIVEL_ACTUAL 
               ,NIVEL_VARIABLE 
        FROM TRANSACCIONAL T 
        LEFT JOIN PERSONA P 
        ON T.NRO_CUENTA= P.NRO_CUENTA 
        LEFT JOIN ALBIRROJA A 
        ON P.COD_PERSONA =A.COD_PERSONA
        LEFT JOIN NIVEL N 
        ON P.COD_PERSONA = N.COD_PERSONA AND T.FECHA_COMPRA = N.FECHA_NIVEL
) W 
LEFT JOIN CONDICIONES C 
ON W.COD_COMERCIO = C.COD_COMERCIO 
  AND W.FECHA_COMPRA BETWEEN C.FECHA_INICIO AND C.FECHA_FIN 
  AND W.NIVEL_ACTUAL = C.NIVEL 
  AND (UPPER(W.TIPO_TARJETA_SEGMENTO) = UPPER(C.MEDIO_PAGO) OR UPPER(C.MEDIO_PAGO) = 'TC')---- ESTO NOMAS FALTA PARA TOMAR EN CUENTA EL MEDIO DE PAGO 
   ),
CALCULO AS (
SELECT *
       ,CAST(ROUND((VALOR_COMPRA*REINTEGRO_PORCENTAJE),0)AS bigint) AS REINTEGRO_TOTAL
       ,CAST(ROUND(SUM(VALOR_COMPRA*REINTEGRO_PORCENTAJE) OVER (PARTITION BY COD_PERSONA,BOLSA ORDER BY FECHA_COMPRA,HORA_COMPRA ASC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW ),0)AS bigint) AS devolucion_acumulada
FROM UNIFICADO 
WHERE RN = 1 
      AND NIVEL IS NOT NULL  --- SE QUITAN TODAS LAS TRX CON LAS QUE NO SE TIENE OFERTA 
),
RESUMEN AS (
SELECT *
       ,CASt(ROUND(CASE WHEN devolucion_acumulada <= TOPE_REINTEGRO THEN REINTEGRO_TOTAL
             WHEN devolucion_acumulada - REINTEGRO_TOTAL < TOPE_REINTEGRO 
             THEN TOPE_REINTEGRO - (devolucion_acumulada - REINTEGRO_TOTAL)
             ELSE 0
    END,0) AS bigint)AS REINTEGRO_FINAL
FROM CALCULO )

SELECT *
FROM RESUMEN 
WHERE 1=1 
      --AND UPPER(COMERCIO_BRAND_DESC) LIKE ('%PETROPAR%')	  
	  -------------------------------------------------------------------------------------------
	  WITH 
COMERCIOS AS (
SELECT comercio_cod
       ,comercio_desc
       ,comercio_cod_switch
       ,comercio_cod_cl
       ,comercio_cod_store
       ,comercio_cod_persona_empresa
       ,comercio_ruc
       ,comercio_brand_cod
       ,comercio_brand_desc
       ,procesadora_cod
       ,procesadora_desc
       ,comercio_fecha_inicio
       ,comercio_fecha_fin
FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '2' day
),
BENEFICIOS_MARCA_COMERCIO AS (
SELECT beneficio_indice
       ,target
       ,comercio_brand_o_cod
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '2' day
      and beneficio_indice='106'
),
BENEFICIOS_NIVEL AS (
SELECT benedicio_indice
       ,nivel
       ,CAST(REPLACE(reintegro_porcentaje,',','.') AS double) REINTEGRO_PORCENTAJE 
       ,CAST(tope_compra AS bigint ) TOPE_COMPRA
       ,CAST(tope_reintegro AS bigint ) TOPE_REINTEGRO 
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '2' day
      and benedicio_indice='106'
         
),
BENEFICIOS AS (
SELECT beneficios_indice
       ,beneficios_tipo
       ,beneficios_desc
       ,beneficio_cat
       ,medio_pago
       ,upay
       ,bancard
       ,fecha_inicio
       ,fecha_fin
       ,periodo
       ,l
       ,m
       ,x 
       ,j 
       ,v 
       ,s 
       ,d 
       ,flag_activo
       ,tipo_procesamiento
       ,partition_date
FROM adhoc_staging.itti_loyalty_beneficios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '2' day
      and UPPER(beneficios_desc) LIKE '%BLACK%'
        
),
RECOBRO AS (
SELECT benedicio_indice
      ,nivel AS nivel_recobro
      ,brand_desc
      ,recobro_porcentaje
FROM adhoc_staging.itti_loyalty_recobro_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - interval '2' day 
),
BBDD AS (
SELECT *
FROM COMERCIOS C 
LEFT JOIN BENEFICIOS_MARCA_COMERCIO BM  ON (C.comercio_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE') OR (C.comercio_brand_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE_BRAND')
LEFT JOIN RECOBRO R ON BM.beneficio_indice = R.benedicio_indice AND BM.comercio_brand_o_cod = R.brand_desc
LEFT JOIN BENEFICIOS_NIVEL BN ON BM.beneficio_indice = BN.benedicio_indice 
LEFT JOIN BENEFICIOS B ON BM.beneficio_indice = B.beneficios_indice 
)

SELECT * 
FROM BBDD 
WHERE PERIODO = '202506'
  and UPPER(beneficios_desc) LIKE '%BLACK%'
      --AND MEDIO_PAGO = 'TC'
      --AND TIPO_PROCESAMIENTO <> 'AUTOMATICO'
----------------------------------------------------------------------------------------------------------------------------------	 
WITH 
FECHA_INICIO AS (SELECT DATE '2025-06-01'AS FECHA ),
FECHA_FIN    AS (SELECT DATE '2025-06-30'AS FECHA ),
FECHA_CORTE AS (
    SELECT MAX(DATE(SUBSTRING(partition_date,1,10))) FECHA
    FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
    WHERE DATE(SUBSTRING(partition_date, 1, 10)) >= CURRENT_DATE - INTERVAL '5' DAY 
          AND RELACION ='P'
),
PERSONA AS (
        SELECT COD_PERSONA,NRO_CUENTA 
        FROM ueno_staging.ueno_bankitti_ge_cta_clientes 
        WHERE 1=1 
              AND DATE(SUBSTRING(partition_date,1,10)) = (SELECT FECHA FROM FECHA_CORTE)
),
NIVEL AS (
        SELECT DATE(partition_date) FECHA_NIVEL 
               ,COD_PERSONA
               ,CAST(LEVEL AS bigint) AS NIVEL_ACTUAL
               ,CASE WHEN CAST(BALANCE AS bigint) < 3000 THEN 1
                     WHEN CAST(BALANCE AS bigint) < 6000 THEN 2
                     WHEN CAST(BALANCE AS bigint) < 8000 THEN 3
                     WHEN CAST(BALANCE AS bigint) < 10000 THEN 4
                     ELSE 5 END NIVEL_VARIABLE
        FROM itti_staging.itti_loyalty_member_balance A 
        FULL JOIN (
                    SELECT DISTINCT PERSON_CODE AS COD_PERSONA,GV_ID AS MEMBER_ID
                    FROM UENO_STAGING.ueno_hup_api_customers 
        ) B 
        ON RTRIM(LTRIM(A.member_id))=RTRIM(LTRIM(B.member_id)) 
        WHERE 1=1 
              AND DATE(partition_date) BETWEEN (SELECT FECHA FROM FECHA_INICIO) AND (SELECT FECHA FROM FECHA_FIN)   
),
TRANSACCIONAL AS (
SELECT  TRY_CAST((substring(fec_operacion,1,10)) AS DATE) FECHA_COMPRA
        ,hor_operacion AS HORA_COMPRA 
        ,NRO_TARJETA
        ,CASE WHEN SUBSTR(NRO_TARJETA,1,6) = '536090' THEN 'TC_BLACK' ELSE 'TC_CLASICA' END TIPO_TARJETA_SEGMENTO
        ,TRY_CAST(COD_COMERCIO AS bigint) COD_COMERCIO
        ,NOM_COMERCIO
        ,CAST(cast(replace(imp_mon_movimiento, ',', '.') as decimal(18,2)) AS bigint) AS VALOR_COMPRA
        ,COD_POS_COMERCIO
        ,COD_AUTORIZACION
        ,NRO_COMPROBANTE
        ,ID_AUTO
        ,ID_COD_AUTO
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN cta_externa ELSE nro_cuenta END NRO_CUENTA
        ,CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'DEBITO' ELSE 'CREDITO' END TIPO_TARJETA  
        ,CASE WHEN cod_ica_adquiriente = '34038' THEN 'UPAY'
              WHEN cod_ica_adquiriente = '19696' THEN 'DINELCO'
              WHEN cod_ica_adquiriente = '1863'  THEN 'BANCARD' 
              ELSE 'OTRO' END PROCESADORA  
        ,MCC 
        ,can_pla_cuotas AS CANT_CUOTAS
        ,NOM_TERMINAL
        ,TOKEN
        ,CASE WHEN billetera = '103' THEN 'APPLE PAY'
              WHEN billetera = '216' THEN 'GOOGLE PAY'
              WHEN billetera = '337' THEN 'GARMIN PAY'
              WHEN billetera = '897' THEN 'UENO APP NFC'
              WHEN billetera = '327' THEN 'ECOMMERCE' ELSE 'OTRO' END BILLETERA
FROM ueno_staging.ueno_tarjetas_ah_con_dia_det  a
WHERE CASE WHEN a.nro_cuenta <> a.cta_externa THEN 'S' ELSE PROCESADO  END = 'S'
      AND procesado = 'S'
      AND UPPER(des_movimiento) NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO') 
      AND cod_movimiento != '801' 
      AND TRY_CAST((substring(fec_operacion,1,10)) AS DATE) BETWEEN (SELECT FECHA FROM FECHA_INICIO) AND (SELECT FECHA FROM FECHA_FIN)   
      AND a.nro_cuenta = a.cta_externa
),
ALBIRROJA AS (

SELECT
     B.COD_PERSONA,
     'TC_ALBIRROJA' as TIPO_TARJETA_SEGMENTO
FROM ueno_staging.ueno_bankitti_ta_tarjetas t
INNER JOIN ( SELECT MAX(partition_date) AS max_p FROM ueno_staging.ueno_bankitti_ta_tarjetas WHERE DATE(partition_date) >= DATE_ADD('DAY', -7, DATE(CURRENT_DATE))) md ON partition_date=md.max_p
INNER JOIN  ueno_staging.ueno_bankitti_ta_imp_dat_embozados em  ON t.nro_cuenta=em.nro_cuenta
LEFT JOIN ueno_staging.ueno_bankitti_ba_personas b ON b.cod_persona=em.cod_persona  and t.partition_date=b.partition_date
WHERE 1=1
      AND em.COD_COLOR  IN ('19052024')
      AND em.estado = 'E'
      AND t.vigente= 'S'
      AND t.cod_estado in ('6','14')
GROUP BY 1,2
),
CONDICIONES AS (
WITH 
COMERCIOS AS (
SELECT comercio_cod
       ,comercio_desc
       ,comercio_cod_switch
       ,comercio_cod_cl
       ,comercio_cod_store
       ,comercio_cod_persona_empresa
       ,comercio_ruc
       ,comercio_brand_cod
       ,comercio_brand_desc
       ,procesadora_cod
       ,procesadora_desc
       ,comercio_fecha_inicio
       ,comercio_fecha_fin
FROM adhoc_staging.itti_loyalty_comercios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS_MARCA_COMERCIO AS (
SELECT beneficio_indice
       ,target
       ,comercio_brand_o_cod
FROM adhoc_staging.itti_loyalty_beneficios_marca_comercio_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS_NIVEL AS (
SELECT benedicio_indice
       ,nivel
       ,CAST(REPLACE(reintegro_porcentaje,',','.') AS double) REINTEGRO_PORCENTAJE 
       ,CAST(tope_compra AS bigint ) TOPE_COMPRA
       ,CAST(tope_reintegro AS bigint ) TOPE_REINTEGRO 
FROM adhoc_staging.itti_loyalty_beneficios_nivel_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BENEFICIOS AS (
SELECT beneficios_indice
       ,beneficios_tipo
       ,beneficios_desc
       ,beneficio_cat
       ,medio_pago
       ,upay
       ,bancard
       ,fecha_inicio
       ,fecha_fin
       ,periodo
       ,l
       ,m
       ,x 
       ,j 
       ,v 
       ,s 
       ,d 
       ,flag_activo
       ,tipo_procesamiento
       ,partition_date
FROM adhoc_staging.itti_loyalty_beneficios_backoffice_gsheet 
WHERE 1=1 
      AND DATE(PARTITION_DATE) = CURRENT_DATE - INTERVAL '2' DAY
),
BBDD AS (
SELECT *
FROM COMERCIOS C 
LEFT JOIN BENEFICIOS_MARCA_COMERCIO BM  ON (C.comercio_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE') OR (C.comercio_brand_cod = BM.comercio_brand_o_cod AND TARGET = 'STORE_BRAND')
-- LEFT JOIN RECOBRO R ON BM.beneficio_indice = R.benedicio_indice AND BM.comercio_brand_o_cod = R.brand_cod
LEFT JOIN BENEFICIOS_NIVEL BN ON BM.beneficio_indice = BN.benedicio_indice 
LEFT JOIN BENEFICIOS B ON BM.beneficio_indice = B.beneficios_indice 
)

SELECT DISTINCT CAST(COMERCIO_COD AS bigint) AS COD_COMERCIO 
       ,comercio_brand_desc
       ,beneficios_desc AS BOLSA
       ,CAST(NIVEL AS bigint) AS NIVEL 
       ,MEDIO_PAGO
       ,reintegro_porcentaje
       ,tope_compra
       ,tope_reintegro
       ,DATE(fecha_inicio) FECHA_INICIO
       ,DATE(fecha_fin) FECHA_FIN 
       ,periodo
FROM BBDD 
WHERE PERIODO = '202506'
      --AND UPPER(MEDIO_PAGO) like '%BLACK%'
    and UPPER(beneficios_desc) LIKE '%BLACK%'
   --  AND TIPO_PROCESAMIENTO = 'AUTOMATICO'
   --    and beneficios_indice = '39'
      
      ),
UNIFICADO AS (
SELECT W.*
       ,COMERCIO_BRAND_DESC 
       ,BOLSA
       ,NIVEL 
       ,REINTEGRO_PORCENTAJE 
       ,TOPE_COMPRA 
       ,TOPE_REINTEGRO
       ,FECHA_INICIO
       ,FECHA_FIN 
       ,PERIODO 
       ,ROW_NUMBER() OVER(PARTITION BY NRO_COMPROBANTE ORDER BY FECHA_COMPRA ASC ) RN 
FROM (
        SELECT FECHA_COMPRA 
               ,HORA_COMPRA
               ,CAST(P.COD_PERSONA AS bigint)COD_PERSONA 
               ,TIPO_TARJETA
               ,CASE WHEN A.TIPO_TARJETA_SEGMENTO IS NULL THEN T.TIPO_TARJETA_SEGMENTO ELSE A.TIPO_TARJETA_SEGMENTO END TIPO_TARJETA_SEGMENTO
               ,T.COD_COMERCIO
               ,VALOR_COMPRA 
               ,NRO_COMPROBANTE
               ,ID_AUTO 
               ,PROCESADORA
               ,NIVEL_ACTUAL 
               ,NIVEL_VARIABLE 
        FROM TRANSACCIONAL T 
        LEFT JOIN PERSONA P 
        ON T.NRO_CUENTA= P.NRO_CUENTA 
        LEFT JOIN ALBIRROJA A 
        ON P.COD_PERSONA =A.COD_PERSONA
        LEFT JOIN NIVEL N 
        ON P.COD_PERSONA = N.COD_PERSONA AND T.FECHA_COMPRA = N.FECHA_NIVEL
) W 
LEFT JOIN CONDICIONES C 
ON W.COD_COMERCIO = C.COD_COMERCIO 
  AND W.FECHA_COMPRA BETWEEN C.FECHA_INICIO AND C.FECHA_FIN 
  AND W.NIVEL_ACTUAL = C.NIVEL 
  AND (UPPER(W.TIPO_TARJETA_SEGMENTO) = UPPER(C.MEDIO_PAGO) OR UPPER(C.MEDIO_PAGO) = 'TC')---- ESTO NOMAS FALTA PARA TOMAR EN CUENTA EL MEDIO DE PAGO 
   ),
CALCULO AS (
SELECT *
       ,CAST(ROUND((VALOR_COMPRA*REINTEGRO_PORCENTAJE),0)AS bigint) AS REINTEGRO_TOTAL
       ,CAST(ROUND(SUM(VALOR_COMPRA*REINTEGRO_PORCENTAJE) OVER (PARTITION BY COD_PERSONA,BOLSA ORDER BY FECHA_COMPRA,HORA_COMPRA ASC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW ),0)AS bigint) AS devolucion_acumulada
FROM UNIFICADO 
WHERE RN = 1 
      AND NIVEL IS NOT NULL  --- SE QUITAN TODAS LAS TRX CON LAS QUE NO SE TIENE OFERTA 
),
RESUMEN AS (
SELECT *
       ,CASt(ROUND(CASE WHEN devolucion_acumulada <= TOPE_REINTEGRO THEN REINTEGRO_TOTAL
             WHEN devolucion_acumulada - REINTEGRO_TOTAL < TOPE_REINTEGRO 
             THEN TOPE_REINTEGRO - (devolucion_acumulada - REINTEGRO_TOTAL)
             ELSE 0
    END,0) AS bigint)AS REINTEGRO_FINAL
FROM CALCULO )

SELECT *
FROM RESUMEN 
WHERE 1=1 
      --AND UPPER(COMERCIO_BRAND_DESC) LIKE ('%PETROPAR%') 