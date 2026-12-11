--------------------
------ QUERY ORIGIAL DE TODAS LAS TRANSACCIONES 
--------------------
WITH
QUERY_NORMAL AS ( 

WITH
ULTIMO_DIA AS (
SELECT DISTINCT dt_fecha
FROM (
SELECT dt_fecha 
       ,CASE WHEN (ROW_NUMBER() OVER( PARTITION BY ano_mes ORDER BY dt_fecha DESC )) = 1 THEN 1 
             WHEN dt_fecha = (CURRENT_DATE - INTERVAL '1' DAY) THEN 1 ELSE 0 END RN
FROM ueno_common.dim_calendario  
WHERE DT_FECHA >= DATE('2024-08-01') 
)
WHERE RN =1 
),
  --   N: Nivel de cliente por período (mes)
N AS (
    SELECT
        DATE_TRUNC('MONTH',DATE(partition_date)) AS PERIODO ,
         cast(A.COD_PERSONA as VARCHAR) AS cod_persona,
        cod_nivel AS NIVEL
     FROM "AwsDataCatalog"."ueno_common"."stk_ben_balance_cliente" a
    JOIN ULTIMO_DIA U 
    ON DATE(partition_date) = dt_fecha
),
PROMOTION AS ( ---- No hay duplicados Pero los nombres de las promos son un quilombo Arregle con expresion regular
         SELECT 
            DISTINCT id_promocion,
            UPPER(desc_nombre_promocion) as brand, -- <-- Columna base para el CASE
            UPPER(desc_promocion) as desc_promocion,
              CASE 
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPETROPAR') THEN 'PETROPAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE') THEN 'BIGGIE EXPRESS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE EXPRESS') THEN 'BIGGIE EXPRESS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(SUPERMERCADO|RETAIL|CADENA REAL)|(\bS6\b)') THEN 'SUPERMERCADOS'
             WHEN UPPER(desc_nombre_promocion) LIKE ('%SUPERMER%') OR  UPPER(desc_nombre_promocion) LIKE ('%RETAIL%') OR  UPPER(desc_nombre_promocion) LIKE ('%S6%') OR  UPPER(desc_nombre_promocion) LIKE ('%CADENA REAL%') THEN 'SUPERMERCADOS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALBIRROJA') THEN 'ALBIRROJA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALEMANIA CELL') THEN 'ALEMANIA CELL'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BARES|EVENTOS G5)') THEN 'BARES Y BOLICHES'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%BARES%') OR  UPPER(desc_nombre_promocion) LIKE ('%EVENTOS G5%') THEN 'BARES Y BOLICHES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BIENESTAR|PELUQUERIA)') THEN 'BIENESTAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCLUB CERRO') THEN 'CLUB CERRO PORTEÑO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCOMBUSTIBLE|COMBUSTIBLES') THEN 'COMBUSTIBLES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(DEPORTE|TRANSCHACO PADEL)') THEN 'DEPORTES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bDISTRITO') THEN 'DISTRITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(ENTRETENIMIENTO|ENTRADAS\s*-\s*PRE VENTA)') THEN 'ENTRETENIMIENTO'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%ENTRADAS - PRE VENTA') THEN 'ENTRETENIMIENTO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bFARMACIAS') THEN 'FARMACIAS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bGASTRONOM[IÍ]A') THEN 'GASTRONOMIA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bINTER(COLEGIAL|ESCOLAR)') THEN 'INTERCOLEGIAL'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%INTERCOLEGIAL%') OR  UPPER(desc_nombre_promocion) LIKE ('%INTERESCOLAR%') THEN 'INTERCOLEGIAL'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKOALA') THEN 'KOALA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'SUE(Ñ|N)OLAR') THEN 'SUEÑOLAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bHOTEL') THEN 'HOTELES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSAN BERNADINO') THEN 'SAN BERNADINO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPATIO GASTRON[OÓ]MICO') THEN 'PATIO GASTRONOMICO'  
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSTAY PY') THEN 'STAY PY'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'OFICINA & HOGAR|HOGAR Y OFICINA') THEN 'OFICINA & HOGAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bUELA\b') THEN 'UELA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPALMEAR') THEN 'FERIA PALMEAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV DÉBITO') THEN 'MUV DEBITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV') THEN 'MUV CREDITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKALUA') THEN 'KALUA'--SHAKIRA
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSHAKIRA') THEN 'SHAKIRA'--.
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPADEL') THEN 'DEPORTES'--
            ELSE UPPER(desc_nombre_promocion) 
          END AS BOLSA,
            MAX(CAST(DATE_TRUNC('month', ts_min_fecha_inicio) AS DATE)) as  fecha_inicio
        FROM ueno_common.dim_ben_promocion 
        where year(CAST(DATE_TRUNC('month', ts_min_fecha_inicio) AS DATE))>=2024
        group by 1,2,3,4
        order by 1 desc
),
COMERCIOS AS (
SELECT 
 distinct id_comercio,
       nombre_comercio,
       nombre_marca,
       id_procesador,
       cod_switch
FROM "ueno_common"."dim_ben_comercio" 
),
ULTIMO AS (
SELECT *
         -- 1er comprador del mes por clasificación de bolsas    
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_bolsas,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_bolsas
         -- 1er comprador del mes por clasificación de bolsas + medio de pago
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_bolsas,desc_medio_pago,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_bolsas_medio_pago
      -- flag de cliente que llegó a tope por clasificación de bolsa   
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_bolsas,cliente_llego_a_tope ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END cliente_llego_a_tope_por_clasificacion_bolsa
        -- 1er comprador del mes por clasificación de grupo
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_grupo,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_grupo
       -- 1er comprador del mes por clasificación de grupo + medio de pago
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_grupo,desc_medio_pago,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_grupo_medio_pago
       -- 1er comprador del mes por BOLSA
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,BOLSA,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_bolsas
FROM (
    SELECT A.Periodo
           ,ts_fecha_reintegro
           ,CASE WHEN desc_tipo_fuente = 'MIGRATION' THEN 'Campañas'
                 WHEN BOLSA LIKE ('%PETROPAR%') THEN 'Petropar' ELSE 'Bolsas' 
             END clasificacion_bolsas
           -- Clasificación por grupo (GV, Campañas, BOLSAS, PETROPAR, etc.)      
            ,CASE 
              WHEN desc_tipo_fuente NOT IN ('ORIGINAL','REPROCESS') OR REGEXP_LIKE(UPPER(BOLSA), 'PROMO ACUM|CINES') THEN 'CAMPAÑAS'
              WHEN REGEXP_LIKE(UPPER(BOLSA), 'PETROPAR') THEN 'PETROPAR'
              WHEN REGEXP_LIKE(UPPER(BOLSA), 'UELA|EXPO|MONCHIS|CONTO|PUKA|PAGOPAR|MUV|BARES|ALBIRROJA|PREVENTA|HENDYLA|ENTRETENIMIENTO|BAR NACIONAL|G5|OLIMPIA|CERRO|CLUBES|ENCARNACION|CHAMPIONS|FERIA PALMEAR|INTER|SHAKIRA|MULTIPLAZA|PREMIER PADEL|SAN BERNARDINO|PATIO GASTRONOMICO|DEPORTES|FORTIS|STAY PY') THEN 'GV'
              ELSE 'BOLSAS' 
           END clasificacion_grupo
           ,BOLSA
           ,a.cod_persona 
            -- 1er comprador del mes (por cliente)
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes
            -- 1er comprador del mes por medio de pago
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,desc_medio_pago,a.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_medio_pago
           ,id_operacion as transaccion_reintegro
           ,fc_monto_reintegro_lc
           ,desc_medio_pago
           ,comercio_brand_desc--comercio_brand_desc
           ,NIVEL
           -- 1er comprador del mes por nivel
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cod_persona,NIVEL ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_nivel
           ,cliente_llego_a_tope
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cliente_llego_a_tope ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END  cliente_llego_a_tope_total
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cliente_llego_a_tope,NIVEL ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END  cliente_llego_a_tope_por_nivel
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cliente_llego_a_tope,bolsa ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END  cliente_llego_a_tope_por_bolsa
    FROM (
          --ya no hace falta este paso
            SELECT DATE(DATE_TRUNC('MONTH',COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra  - INTERVAL '3' HOUR )) ) )  Periodo
                   ,COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra   - INTERVAL '3' HOUR  )) ts_fecha_reintegro
                   ,f.ts_fecha_compra
                   ,f.id_operacion
                   ,f.cod_persona 
                   ,f.desc_medio_pago
                   ,f.cod_comercio
                   ,f.cod_nivel_loyalty
                   ,CAST( f.fc_monto_reintegro_lc AS bigint) fc_monto_reintegro_lc
                   ,CASE WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc THEN f.cod_persona  ELSE NULL END cliente_llego_a_tope
                   ,f.desc_tipo_fuente
                   ,CASE WHEN UPPER(nombre_marca) LIKE ('%COPETROL%') THEN 'COPETROL' ELSE nombre_marca END  AS desc_comercio
                   ,UPPER(nombre_marca) AS comercio_brand_desc
                  ,UPPER(COALESCE(A.BOLSA,f.desc_categoria_promocion)) BOLSA --BOLSA_clasificar
            FROM ueno_common.fact_ben_reintegro F 
            LEFT JOIN PROMOTION A  ON f.id_promocion = A.id_promocion 
            LEFT JOIN  COMERCIOS C on f.id_comercio = C.id_comercio

            WHERE COALESCE((f.ts_fecha_reintegro  - INTERVAL '3' HOUR ),(f.ts_fecha_compra  - INTERVAL '3' HOUR  ))  >= DATE '2024-01-01' --AND DATE '2025-07-13'
                 AND flag_reversado = false
                --   AND A.comercio_brand_desc IS NULL
) A 
LEFT JOIN N  
ON A.periodo = N.periodo AND A.COD_PERSONA = N.COD_PERSONA 
)
)
  -- Select final datos historicos  
SELECT periodo
       ,nivel
       ,ts_fecha_reintegro
       ,desc_medio_pago
       ,clasificacion_bolsas
       ,bolsa
       ,comercio_brand_desc
       ,sum(clientes_compradores_mes) clientes_compradores_mes 
       ,sum(clientes_compradores_mes_medio_pago) clientes_compradores_mes_medio_pago 
       ,SUM(fc_monto_reintegro_lc) fc_monto_reintegro_lc
       ,COUNT(DISTINCT transaccion_reintegro) transaccion_reintegro 
       ,SUM(clientes_compradores_mes_clasificacion_bolsas) clientes_compradores_mes_clasificacion_bolsas
       ,SUM(clientes_compradores_mes_clasificacion_bolsas_medio_pago) clientes_compradores_mes_clasificacion_bolsas_medio_pago
       ,SUM(clientes_compradores_mes_nivel) clientes_compradores_mes_nivel
       ,sum(cliente_llego_a_tope_total)cliente_llego_a_tope_total
       ,sum(cliente_llego_a_tope_por_nivel)cliente_llego_a_tope_por_nivel
       ,sum(cliente_llego_a_tope_por_clasificacion_bolsa)cliente_llego_a_tope_por_clasificacion_bolsa
      ,'Real' AS TIPO_PPTO
      ,SUM(clientes_compradores_mes_clasificacion_grupo) clientes_compradores_mes_clasificacion_grupo
      ,SUM(clientes_compradores_mes_clasificacion_grupo_medio_pago) clientes_compradores_mes_clasificacion_grupo_medio_pago
      ,clasificacion_grupo
      ,sum(cliente_llego_a_tope_por_bolsa)cliente_llego_a_tope_por_bolsa
      ,sum(clientes_compradores_mes_bolsas)clientes_compradores_mes_bolsas
FROM ULTIMO U 
GROUP BY 1,2,3,4,5,6,7,21

),



/* =============================================================
   QUERY_PROYECCION: Proyección del mes en curso
   - Calcula % acumulados por día y proyecta KPIs al cierre
   ============================================================= */
QUERY_PROYECCION AS (

WITH
N AS (
    SELECT
        DATE_TRUNC('MONTH',DATE(partition_date)) AS PERIODO ,
         cast(A.COD_PERSONA as VARCHAR) AS cod_persona,
        cod_nivel AS NIVEL
     FROM "AwsDataCatalog"."ueno_common"."stk_ben_balance_cliente" a
     WHERE  DATE(partition_date) = (CURRENT_DATE - INTERVAL '1' DAY)
),
PROMOTION AS (---- No hay duplicados Pero los nombres de las promos son un quilombo Arregle con expresion regular
        SELECT 
            DISTINCT id_promocion,
            UPPER(desc_nombre_promocion) as brand, -- <-- Columna base para el CASE
            UPPER(desc_promocion) as desc_promocion,
              CASE 
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPETROPAR') THEN 'PETROPAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE') THEN 'BIGGIE EXPRESS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE EXPRESS') THEN 'BIGGIE EXPRESS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(SUPERMERCADO|RETAIL|CADENA REAL)|(\bS6\b)') THEN 'SUPERMERCADOS'
             WHEN UPPER(desc_nombre_promocion) LIKE ('%SUPERMER%') OR  UPPER(desc_nombre_promocion) LIKE ('%RETAIL%') OR  UPPER(desc_nombre_promocion) LIKE ('%S6%') OR  UPPER(desc_nombre_promocion) LIKE ('%CADENA REAL%') THEN 'SUPERMERCADOS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALBIRROJA') THEN 'ALBIRROJA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bALEMANIA CELL') THEN 'ALEMANIA CELL'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BARES|EVENTOS G5)') THEN 'BARES Y BOLICHES'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%BARES%') OR  UPPER(desc_nombre_promocion) LIKE ('%EVENTOS G5%') THEN 'BARES Y BOLICHES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(BIENESTAR|PELUQUERIA)') THEN 'BIENESTAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCLUB CERRO') THEN 'CLUB CERRO PORTEÑO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bCOMBUSTIBLE|COMBUSTIBLES') THEN 'COMBUSTIBLES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(DEPORTE|TRANSCHACO PADEL)') THEN 'DEPORTES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bDISTRITO') THEN 'DISTRITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\b(ENTRETENIMIENTO|ENTRADAS\s*-\s*PRE VENTA)') THEN 'ENTRETENIMIENTO'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%ENTRADAS - PRE VENTA') THEN 'ENTRETENIMIENTO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bFARMACIAS') THEN 'FARMACIAS'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bGASTRONOM[IÍ]A') THEN 'GASTRONOMIA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bINTER(COLEGIAL|ESCOLAR)') THEN 'INTERCOLEGIAL'
             WHEN  UPPER(desc_nombre_promocion) LIKE ('%INTERCOLEGIAL%') OR  UPPER(desc_nombre_promocion) LIKE ('%INTERESCOLAR%') THEN 'INTERCOLEGIAL'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKOALA') THEN 'KOALA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'SUE(Ñ|N)OLAR') THEN 'SUEÑOLAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bHOTEL') THEN 'HOTELES'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSAN BERNADINO') THEN 'SAN BERNADINO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPATIO GASTRON[OÓ]MICO') THEN 'PATIO GASTRONOMICO'  
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSTAY PY') THEN 'STAY PY'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), 'OFICINA & HOGAR|HOGAR Y OFICINA') THEN 'OFICINA & HOGAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bUELA\b') THEN 'UELA'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPALMEAR') THEN 'FERIA PALMEAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV DÉBITO') THEN 'MUV DEBITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV') THEN 'MUV CREDITO'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKALUA') THEN 'KALUA'--SHAKIRA
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSHAKIRA') THEN 'SHAKIRA'--.
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPADEL') THEN 'DEPORTES'--
            ELSE UPPER(desc_nombre_promocion) 
          END AS BOLSA,
            MAX(CAST(DATE_TRUNC('month', ts_min_fecha_inicio) AS DATE)) as  fecha_inicio
        FROM ueno_common.dim_ben_promocion 
        where year(CAST(DATE_TRUNC('month', ts_min_fecha_inicio) AS DATE))>=2024
        group by 1,2,3,4
        order by 1 desc
),
COMERCIOS AS (
SELECT 
 distinct id_comercio,
       nombre_comercio,
       nombre_marca,
       id_procesador,
       cod_switch
       FROM "ueno_common"."dim_ben_comercio" 
),
ULTIMO AS (
SELECT *
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_bolsas,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_bolsas
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_bolsas,desc_medio_pago,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_bolsas_medio_pago
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_grupo,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_grupo
       ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY periodo,clasificacion_grupo,desc_medio_pago,cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_clasificacion_grupo_medio_pago
FROM (
    SELECT A.Periodo
           ,ts_fecha_reintegro
            ,CASE WHEN desc_tipo_fuente = 'MIGRATION' THEN 'Campañas'
                  WHEN BOLSA LIKE ('%PETROPAR%') THEN 'Petropar' ELSE 'Bolsas' END clasificacion_bolsas
           -- Clasificación por grupo (GV, Campañas, BOLSAS, PETROPAR, etc.)      
            ,CASE 
              WHEN desc_tipo_fuente NOT IN ('ORIGINAL','REPROCESS') OR REGEXP_LIKE(UPPER(BOLSA), 'PROMO ACUM|CINES') THEN 'CAMPAÑAS'
              WHEN REGEXP_LIKE(UPPER(BOLSA), 'PETROPAR') THEN 'PETROPAR'
              WHEN REGEXP_LIKE(UPPER(BOLSA), 'UELA|EXPO|MONCHIS|CONTO|PUKA|PAGOPAR|MUV CREDITO|MUV DEBITO|BARES|ALBIRROJA|PREVENTA|HENDYLA|ENTRETENIMIENTO|BAR NACIONAL|G5|OLIMPIA|CERRO|CLUBES|ENCARNACION|CHAMPIONS|FERIA PALMEAR|INTER|SHAKIRA|MULTIPLAZA|PREMIER PADEL|SAN BERNARDINO|PATIO GASTRONOMICO|DEPORTES|FORTIS|STAY PY') THEN 'GV'
              ELSE 'BOLSAS' 
           END clasificacion_grupo
           ,BOLSA
           ,a.cod_persona 
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,desc_medio_pago,a.cod_persona ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_medio_pago
           ,id_operacion as transaccion_reintegro
           ,fc_monto_reintegro_lc
           ,desc_medio_pago
           ,comercio_brand_desc
           ,NIVEL
           ,CASE WHEN (ROW_NUMBER() OVER(PARTITION BY a.periodo,a.cod_persona,NIVEL ORDER BY ts_fecha_reintegro ASC)) = 1 THEN 1 ELSE 0 END clientes_compradores_mes_nivel
    FROM (
            SELECT DATE(DATE_TRUNC('MONTH',COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR),(f.ts_fecha_compra - INTERVAL '3' HOUR )) ) )  Periodo
                   ,COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR),(f.ts_fecha_compra  - INTERVAL '3' HOUR)) ts_fecha_reintegro
                   ,(f.ts_fecha_compra ) ts_fecha_compra
                   ,f.id_operacion
                   ,f.cod_persona 
                   ,f.desc_medio_pago
                   ,f.cod_comercio
                   ,f.cod_nivel_loyalty
                   ,CAST( f.fc_monto_reintegro_lc AS bigint) fc_monto_reintegro_lc
                   ,CASE WHEN f.fc_monto_acumulado_post_reintegro_lc >= f.fc_monto_limite_reintegro_lc THEN 1 ELSE 0 END cliente_llego_a_tope
                   ,f.desc_tipo_fuente
                   ,CASE WHEN UPPER(nombre_marca) LIKE ('%COPETROL%') THEN 'COPETROL' ELSE nombre_marca END AS  desc_comercio
                   ,UPPER(nombre_marca) AS comercio_brand_desc
                   ,UPPER(COALESCE(A.BOLSA,f.desc_categoria_promocion)) BOLSA --BOLSA_clasificar
            FROM ueno_common.fact_ben_reintegro F 
            LEFT JOIN PROMOTION A  ON f.id_promocion = A.id_promocion
            LEFT JOIN  COMERCIOS C on f.id_comercio = C.id_comercio
            WHERE COALESCE((f.ts_fecha_reintegro - INTERVAL '3' HOUR),(f.ts_fecha_compra  - INTERVAL '3' HOUR ))  BETWEEN DATE_TRUNC( 'MONTH', CURRENT_DATE) AND CURRENT_DATE --(CURRENT_DATE - INTERVAL '1' DAY)
                   AND UPPER(COALESCE(A.BOLSA,f.desc_categoria_promocion))  NOT LIKE ('%FORTIS%')
                  AND desc_tipo_fuente IN ('ORIGINAL','REPROCESS') 
) A 
LEFT JOIN N  
ON A.periodo = N.periodo AND A.COD_PERSONA = N.COD_PERSONA 
)
)
    ,
SUMMARY_METRICAS AS(
SELECT *
       ,CASE WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 1 THEN 0.129
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 2 THEN 0.242
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 3 THEN 0.312
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 4 THEN 0.398
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 5 THEN 0.467
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 6 THEN 0.530
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 7 THEN 0.582
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 8 THEN 0.621
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 9 THEN 0.659
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 10 THEN 0.687
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 11 THEN 0.727
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 12 THEN 0.770
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 13 THEN 0.818
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 14 THEN 0.835
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 15 THEN 0.847
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 16 THEN 0.860
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 17 THEN 0.863
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 18 THEN 0.865
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 19 THEN 0.893
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 20 THEN 0.921
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 21 THEN 0.929
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 22 THEN 0.937
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 23 THEN 0.954
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 24 THEN 0.958
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 25 THEN 0.959
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 26 THEN 0.976
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 27 THEN 0.994
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 28 THEN 1
             
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 1 THEN 0.129
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 2 THEN 0.242 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 3 THEN 0.312
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 4 THEN 0.398
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 5 THEN 0.467 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 6 THEN 0.530 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 7 THEN 0.582 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 8 THEN 0.621 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 9 THEN 0.659 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 10 THEN 0.687 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 11 THEN 0.709 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 12 THEN 0.737 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 13 THEN 0.764 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 14 THEN 0.789 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 15 THEN 0.810 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 16 THEN 0.828 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 17 THEN 0.838 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 18 THEN 0.847 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 19 THEN 0.867 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 20 THEN 0.886 
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 21 THEN 0.901  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 22 THEN 0.912
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 23 THEN 0.922  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 24 THEN 0.934  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 25 THEN 0.942  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 26 THEN 0.945  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 27 THEN 0.958  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 28 THEN 0.981  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 29 THEN 0.990
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 30 THEN 1
             
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 1 THEN 0.147 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 2 THEN 0.210 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 3 THEN 0.272 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 4 THEN 0.355 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 5 THEN 0.387 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 6 THEN 0.455 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 7 THEN 0.561 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 8 THEN 0.612 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 9 THEN 0.640 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 10 THEN 0.671 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 11 THEN 0.679 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 12 THEN 0.713 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 13 THEN 0.745 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 14 THEN 0.773 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 15 THEN 0.795 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 16 THEN 0.807 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 17 THEN 0.811 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 18 THEN 0.814 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 19 THEN 0.851 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 20 THEN 0.880 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 21 THEN 0.907 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 22 THEN 0.919 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 23 THEN 0.928 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 24 THEN 0.934 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 25 THEN 0.940 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 26 THEN 0.951 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 27 THEN 0.963 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 28 THEN 0.981 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 29 THEN 0.988 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 30 THEN 0.995 
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 31 THEN 1 ELSE 0 END PORCENTAJE_DIA 
      ,CASE WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 1 THEN 0.036
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 2 THEN 0.080
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 3 THEN 0.093
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 4 THEN 0.101
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 5 THEN 0.169
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 6 THEN 0.249
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 7 THEN 0.285
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 8 THEN 0.319
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 9 THEN 0.359
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 10 THEN 0.364
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 11 THEN 0.370
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 12 THEN 0.415
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 13 THEN 0.501
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 14 THEN 0.534
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 15 THEN 0.566
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 16 THEN 0.603
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 17 THEN 0.610
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 18 THEN 0.614
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 19 THEN 0.665
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 20 THEN 0.751
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 21 THEN 0.777
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 22 THEN 0.805
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 23 THEN 0.839
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 24 THEN 0.847
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 25 THEN 0.848
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 26 THEN 0.893
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 27 THEN 0.971
             WHEN ULTIMO_DIA_PROYECCION IN (28,29) AND DIA_CORTE = 28 THEN 1     
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 1 THEN 0.017
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 2 THEN 0.045
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 3 THEN 0.113
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 4 THEN 0.141
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 5 THEN 0.165
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 6 THEN 0.239
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 7 THEN 0.268
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 8 THEN 0.290
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 9 THEN 0.333
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 10 THEN 0.381
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 11 THEN 0.400
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 12 THEN 0.418
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 13 THEN 0.437
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 14 THEN 0.481
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 15 THEN 0.526
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 16 THEN 0.570
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 17 THEN 0.613
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 18 THEN 0.634
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 19 THEN 0.640
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 20 THEN 0.681
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 21 THEN 0.711
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 22 THEN 0.727
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 23 THEN 0.748
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 24 THEN 0.771
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 25 THEN 0.786
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 26 THEN 0.814
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 27 THEN 0.854
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 28 THEN 0.929  
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 29 THEN 0.956
             WHEN ULTIMO_DIA_PROYECCION = 30 AND DIA_CORTE = 30 THEN 1
             
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 1 THEN 0.039
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 2 THEN 0.072
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 3 THEN 0.097
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 4 THEN 0.140
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 5 THEN 0.179
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 6 THEN 0.211
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 7 THEN 0.260
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 8 THEN 0.304
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 9 THEN 0.340
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 10 THEN 0.367
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 11 THEN 0.394
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 12 THEN 0.429
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 13 THEN 0.463
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 14 THEN 0.494
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 15 THEN 0.535
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 16 THEN 0.566
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 17 THEN 0.583
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 18 THEN 0.607
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 19 THEN 0.648
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 20 THEN 0.681
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 21 THEN 0.704
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 22 THEN 0.736
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 23 THEN 0.757
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 24 THEN 0.782
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 25 THEN 0.716
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 26 THEN 0.757
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 27 THEN 0.883
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 28 THEN 0.915
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 29 THEN 0.944
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 30 THEN 0.976
             WHEN ULTIMO_DIA_PROYECCION = 31 AND DIA_CORTE = 31 THEN 1 ELSE 0 END PORCENTAJE_DIA_REINTEGRO
FROM (
SELECT periodo
       ,nivel
       ,ts_fecha_reintegro
       ,desc_medio_pago
       ,clasificacion_bolsas
       ,bolsa
       ,comercio_brand_desc
       ,CAST(sum(clientes_compradores_mes) AS double) clientes_compradores_mes 
       ,CAST(sum(clientes_compradores_mes_medio_pago) AS double) clientes_compradores_mes_medio_pago 
       ,round(CAST(SUM(fc_monto_reintegro_lc) AS bigint),0) fc_monto_reintegro_lc
       ,CAST(COUNT(DISTINCT transaccion_reintegro) AS double) transaccion_reintegro 
       ,CAST(SUM(clientes_compradores_mes_clasificacion_bolsas) AS double) clientes_compradores_mes_clasificacion_bolsas
       ,CAST(SUM(clientes_compradores_mes_clasificacion_bolsas_medio_pago) AS double) clientes_compradores_mes_clasificacion_bolsas_medio_pago
       ,CAST(SUM(clientes_compradores_mes_nivel) AS double) clientes_compradores_mes_nivel
       ,DAY(CURRENT_DATE - INTERVAL '1' DAY) DIA_CORTE
       ,DAY(DATE_TRUNC('MONTH',(CURRENT_DATE + INTERVAL '1' MONTH)) - INTERVAL '1' DAY) ULTIMO_DIA_PROYECCION 
       ,CAST(SUM(clientes_compradores_mes_clasificacion_grupo) AS double) clientes_compradores_mes_clasificacion_grupo
       ,CAST(SUM(clientes_compradores_mes_clasificacion_grupo_medio_pago) AS double) clientes_compradores_mes_clasificacion_grupo_medio_pago
       ,clasificacion_grupo
FROM ULTIMO U 
GROUP BY 1,2,3,4,5,6,7,19
)),

DIAS_PROYECCION AS (
SELECT DISTINCT dt_fecha AS ts_fecha_reintegro
       ,1 AS FLAG_CRUCE
FROM ueno_common.dim_calendario  
WHERE DT_FECHA BETWEEN CURRENT_DATE AND (DATE_TRUNC('MONTH',CURRENT_DATE + INTERVAL '1' MONTH) - INTERVAL '1' DAY)
)

SELECT PERIODO
       ,nivel
      ,ts_fecha_reintegro
      ,desc_medio_pago
      ,clasificacion_bolsas
      ,bolsa
      ,comercio_brand_desc
      ,clientes_compradores_mes --proyeccion de clientes comrpadores mes
      ,clientes_compradores_mes_medio_pago 
      ,fc_monto_reintegro_lc --proyeccion lineal de reintegro mes 
      ,transaccion_reintegro 
      ,clientes_compradores_mes_clasificacion_bolsas
      ,clientes_compradores_mes_clasificacion_bolsas_medio_pago
      ,clientes_compradores_mes_nivel
      ,cliente_llego_a_tope_total
      ,cliente_llego_a_tope_por_nivel
      ,cliente_llego_a_tope_por_clasificacion_bolsa
      ,TIPO_PPTO
      ,clientes_compradores_mes_clasificacion_grupo
      ,clientes_compradores_mes_clasificacion_grupo_medio_pago
      ,clasificacion_grupo
      ,cliente_llego_a_tope_por_bolsa
      ,clientes_compradores_mes_bolsas
FROM (
SELECT PERIODO
       ,1 AS FLAG_CRUCE
       ,nivel
       ,desc_medio_pago as desc_medio_pago
       ,clasificacion_bolsas
       ,bolsa
       ,comercio_brand_desc
       ,((((sum(clientes_compradores_mes)/MAX(PORCENTAJE_DIA))*1)*(1-MAX(PORCENTAJE_DIA)))/(MAX(ULTIMO_DIA_PROYECCION) - DAY(CURRENT_DATE - INTERVAL '1' DAY))) clientes_compradores_mes --proyeccion de clientes comrpadores mes
       ,(((sum(clientes_compradores_mes_medio_pago)/MAX(PORCENTAJE_DIA))*1)/MAX(ULTIMO_DIA_PROYECCION))  clientes_compradores_mes_medio_pago 
       ,CAST(ROUND((((sum(fc_monto_reintegro_lc)/MAX(PORCENTAJE_DIA_REINTEGRO))*1)*(1-MAX(PORCENTAJE_DIA_REINTEGRO)))/(MAX(ULTIMO_DIA_PROYECCION) - DAY(CURRENT_DATE - INTERVAL '1' DAY)),0)AS bigint) fc_monto_reintegro_lc --proyeccion lineal de reintegro mes
       ,(CAST(SUM( transaccion_reintegro) AS bigint)/MAX(DIA_CORTE))  transaccion_reintegro 
       ,(((sum(clientes_compradores_mes_clasificacion_bolsas)/MAX(PORCENTAJE_DIA))*1)/MAX(ULTIMO_DIA_PROYECCION)) clientes_compradores_mes_clasificacion_bolsas
       ,(((sum(clientes_compradores_mes_clasificacion_bolsas_medio_pago)/MAX(PORCENTAJE_DIA))*1)/MAX(ULTIMO_DIA_PROYECCION)) clientes_compradores_mes_clasificacion_bolsas_medio_pago
       ,(((sum(clientes_compradores_mes_nivel)/MAX(PORCENTAJE_DIA))*1)) clientes_compradores_mes_nivel
       ,null as cliente_llego_a_tope_total
       ,null as cliente_llego_a_tope_por_nivel
       ,null as cliente_llego_a_tope_por_clasificacion_bolsa
      ,'Proyeccion' AS TIPO_PPTO
      ,SUM(clientes_compradores_mes_clasificacion_grupo) clientes_compradores_mes_clasificacion_grupo
      ,SUM(clientes_compradores_mes_clasificacion_grupo_medio_pago) clientes_compradores_mes_clasificacion_grupo_medio_pago
      ,clasificacion_grupo
      ,null as cliente_llego_a_tope_por_bolsa
      ,null as clientes_compradores_mes_bolsas
FROM SUMMARY_METRICAS 
GROUP BY 1,2,3,4,5,6,7,21
) B 
JOIN DIAS_PROYECCION D 
ON B.FLAG_CRUCE = D.FLAG_CRUCE 

)

SELECT *
FROM (
SELECT * FROM QUERY_NORMAL 
UNION ALL 
SELECT * FROM QUERY_PROYECCION
)