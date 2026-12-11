WITH
-- CTE 1: Datos de los comercios (sin cambios)
COMERCIOS AS (
    SELECT DISTINCT
        COMERCIO_RUC,
        comercio_fecha_fin AS EJECUTIVA,
        ARRAY_JOIN(ARRAY_AGG(DISTINCT COMERCIO_BRAND_DESC), ', ') AS BRAND_DESC
    FROM ADHOC_STAGING.ITTI_LOYALTY_COMERCIOS_BACKOFFICE_GSHEET
    WHERE DATE(PARTITION_DATE) = (SELECT MAX(DATE(PARTITION_DATE)) FROM ADHOC_STAGING.ITTI_LOYALTY_COMERCIOS_BACKOFFICE_GSHEET)
    GROUP BY COMERCIO_RUC, comercio_fecha_fin
),

-- CTE 2: Datos de las personas (sin cambios)
PERSONAS AS (
    SELECT DISTINCT
        NRO_DOCUMENTO,
        COD_PERSONA,
        NOMBRE_COMPLETO,
        DESC_TIPO_PERSONA
    FROM UENO_COMMON.DIM_PERSONA
),

-- CTE 3: Cuentas pre-filtradas (sin cambios)
CUENTAS_FILTRADAS AS (
    SELECT NRO_CUENTA, COD_PERSONA, RELACION
    FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES
    WHERE PARTITION_DATE = (SELECT MAX(PARTITION_DATE) FROM UENO_STAGING.UENO_BANKITTI_GE_CTA_CLIENTES)
      AND COD_MODULO IN ('4','3') 
      AND COD_MODALIDAD IN ('334','41','31')
),

-- CTE 4 (NUEVO): Crea un mapa que relaciona cada empresa con el COD_PERSONA de cada uno de sus firmantes
EMPRESA_FIRMANTES_MAP AS (
    SELECT DISTINCT
        A.COD_PERSONA AS COD_EMPRESA,
        B.COD_PERSONA AS COD_FIRMANTES
    FROM 
        (SELECT NRO_CUENTA, COD_PERSONA FROM CUENTAS_FILTRADAS WHERE RELACION = 'P') A
    INNER JOIN 
        (SELECT NRO_CUENTA, COD_PERSONA FROM CUENTAS_FILTRADAS WHERE RELACION IN ('Y','O','R')) B 
        ON A.NRO_CUENTA = B.NRO_CUENTA
    WHERE B.COD_PERSONA IS NOT NULL
)

-- Selección Final: Une los titulares y los firmantes en un solo resultado
-- Parte 1: Selecciona los titulares principales
SELECT
    C.COMERCIO_RUC,
    C.BRAND_DESC,
    C.EJECUTIVA,
    P.COD_PERSONA,
    P.NOMBRE_COMPLETO,
    P.DESC_TIPO_PERSONA,
    'Titular Principal' AS ROL
FROM COMERCIOS C
LEFT JOIN PERSONAS P ON C.COMERCIO_RUC = P.NRO_DOCUMENTO

UNION ALL

-- Parte 2: Selecciona los firmantes, duplicando la info del comercio para cada uno
SELECT
    C.COMERCIO_RUC,
    C.BRAND_DESC,
    C.EJECUTIVA,
    FIRMANTES.COD_PERSONA       AS COD_PERSONA,      -- El código de persona del FIRMANTE
    FIRMANTES.NOMBRE_COMPLETO   AS NOMBRE_COMPLETO,  -- El nombre del FIRMANTE
    FIRMANTES.DESC_TIPO_PERSONA AS DESC_TIPO_PERSONA,-- La descripción del FIRMANTE
    'Firmante' AS ROL
FROM COMERCIOS C
-- Unimos para obtener el COD_PERSONA de la empresa
JOIN PERSONAS P_EMPRESA ON C.COMERCIO_RUC = P_EMPRESA.NRO_DOCUMENTO
-- Unimos con el mapa para encontrar los códigos de los firmantes
JOIN EMPRESA_FIRMANTES_MAP MAPA ON cast(P_EMPRESA.COD_PERSONA as varchar) = MAPA.COD_EMPRESA
-- Finalmente, unimos de nuevo a PERSONAS para obtener los datos del firmante
JOIN PERSONAS FIRMANTES ON MAPA.COD_FIRMANTES = cast(FIRMANTES.COD_PERSONA as varchar);