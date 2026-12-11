WITH
-- 1. Obtener códigos de comercio por brand (Última partición)
COMERCIO_COD AS (
    SELECT 
        DISTINCT nombre_marca AS brand,
        id_procesador AS cod_comercio
    FROM "AwsDataCatalog"."ueno_common"."dim_ben_comercio"
    WHERE partition_date = (SELECT MAX(partition_date) FROM "AwsDataCatalog"."ueno_common"."dim_ben_comercio")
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
PROMOTION AS (---- No hay duplicados Pero los nombres de las promos son un quilombo Arregle con expresion regular
        SELECT 
            DISTINCT id_promocion,
            UPPER(desc_nombre_promocion) as brand, -- <-- Columna base para el CASE
            UPPER(desc_promocion) as desc_promocion,
              CASE 
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPETROPAR') THEN 'PETROPAR'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bBIGGIE') THEN 'BIGGIE'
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
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bMUV') THEN 'MUV'
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bKALUA') THEN 'KALUA'--SHAKIRA
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bSHAKIRA') THEN 'SHAKIRA'--.
             WHEN REGEXP_LIKE(UPPER(desc_nombre_promocion), '\bPADEL') THEN 'DEPORTES'--
            ELSE UPPER(desc_nombre_promocion) 
          END AS BOLSA,
            MAX(CAST(DATE_TRUNC('month', ts_Fecha_inicio) AS DATE)) as  fecha_inicio
            
        FROM ueno_common.stk_ben_promocion
        where year(CAST(DATE_TRUNC('month', ts_Fecha_inicio) AS DATE))>2024
        group by 1,2,3,4
        order by 1 desc
),        
-- 2. Transacciones de TC filtradas
TRX_TC_TD AS (
    SELECT 
        t.nro_comprobante,
        t.id_auto,
        DATE(parse_datetime(t.fec_operacion, 'YYYY-MM-DD HH:mm:ss')) AS FECHA, -- Ajustar formato según origen
        t.cod_comercio,
        t.cod_autorizacion,
        t.nom_comercio,
        t.imp_mon_movimiento AS MONTO_COMPRA,
        t.cta_externa AS nro_cuenta,
        CC.brand,
        t.cod_ica_adquiriente
    FROM "AwsDataCatalog"."ueno_staging"."ueno_tarjetas_ah_con_dia_det" t
    INNER JOIN COMERCIO_COD CC ON TRY_CAST(t.cod_comercio AS bigint) = TRY_CAST(CC.cod_comercio AS bigint)
    WHERE t.nro_cuenta = t.cta_externa 
      AND t.fec_operacion <> '1'
      AND t.cod_ica_adquiriente IN ('34038','1863')
      AND t.des_movimiento NOT IN ('ADELANTO DE EFECTIVO','RETIRO EN EFECTIVO','DEV. CONSUMO CONTADO')
      AND t.partition_date >= '2025-11-01' -- Ajustado al mes del reporte
),

-- 3. Obtener Reintegros (Unificado)
TABLA_REINTEGROS AS (
    -- Match por Comprobante
    SELECT 
        T.nro_comprobante,
        T.id_auto,
        F.fc_monto_reintegro_lc AS REINTEGRO,
        F.desc_medio_pago
    FROM TRX_TC_TD T
    LEFT JOIN ueno_common.fact_ben_reintegro F ON T.nro_comprobante = F.cod_transaccion
    WHERE F.flag_reversado = false 
      AND F.desc_tipo_fuente <> 'MIGRATION'
      AND F.partition_date >= '2025-11-01'

    UNION ALL

    -- Match por ID_AUTO (donde no hubo match por comprobante)
    SELECT 
        T.nro_comprobante,
        T.id_auto,
        F.fc_monto_reintegro_lc AS REINTEGRO,
        F.desc_medio_pago
    FROM TRX_TC_TD T
    INNER JOIN ueno_common.fact_ben_reintegro F ON CAST(T.id_auto AS VARCHAR) = SUBSTRING(F.id_auto, 4, 10)
    WHERE F.flag_reversado = false 
      AND F.desc_tipo_fuente <> 'MIGRATION'
      AND F.cod_transaccion IS NULL -- Evitar duplicar lo que ya entró arriba
      AND F.partition_date >= '2025-11-01'
),

-- 4. Consolidar Cashback para evitar duplicados por transacción
CASHBACK_AGREGADO AS (
    SELECT 
        nro_comprobante,
        MAX(desc_medio_pago) as desc_medio_pago,
        SUM(REINTEGRO) AS TOTAL_REINTEGRO
    FROM TABLA_REINTEGROS
    GROUP BY nro_comprobante
),

-- 5. Cruce Final
BASE_REINTEGROS AS (
    SELECT 
        T.FECHA,
        T.nro_comprobante,
        TRY_CAST(T.cod_comercio AS bigint) AS COD_COMERCIO,
        T.cod_autorizacion,
        T.brand AS COMERCIO,
        T.nom_comercio,
        TRY_CAST(T.MONTO_COMPRA AS bigint) AS MONTO_COMPRA,
        COALESCE(C.desc_medio_pago, 'TC') AS TARJETA,
        COALESCE(C.TOTAL_REINTEGRO, 0) AS REINTEGRO,
        ROW_NUMBER() OVER (PARTITION BY T.nro_comprobante ORDER BY T.FECHA DESC) as rn
    FROM TRX_TC_TD T
    LEFT JOIN CASHBACK_AGREGADO C ON T.nro_comprobante = C.nro_comprobante
)

SELECT 
    fecha,
    nro_comprobante,
    cod_comercio,
    cod_autorizacion,
    comercio,
    nom_comercio,
    monto_compra,
    tarjeta,
    reintegro
FROM BASE_REINTEGROS
WHERE rn = 1
ORDER BY fecha DESC, comercio ASC;