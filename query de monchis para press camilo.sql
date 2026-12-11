WITH
-- 1) Normalizamos emails por cada marca -----------------------------
ueno AS (
    SELECT DISTINCT
        LOWER(TRIM(p.correo_electronico)) AS email
    FROM ueno_common.dim_persona p
    JOIN ueno_common.stk_ben_balance_cliente l
        ON p.cod_persona = l.cod_persona
    WHERE l.partition_date =  '2025-11-20'       
      AND p.correo_electronico IS NOT NULL
      AND TRIM(p.correo_electronico) <> ''
      AND p.correo_electronico LIKE '%@%'
),
monchis AS (
    SELECT count(distinct email)
    FROM monchis_common.dim_usuario
    WHERE email IS NOT NULL
      AND TRIM(email) <> ''
      AND email LIKE '%@%'
      AND flag_eliminado = FALSE
),
muv AS (
    SELECT DISTINCT
        LOWER(TRIM(correo_electronico)) AS email
    FROM muv_common.dim_pasajero
    WHERE correo_electronico IS NOT NULL
      AND TRIM(correo_electronico) <> ''
      AND correo_electronico LIKE '%@%'
),
tuti AS (
    SELECT DISTINCT
        LOWER(TRIM(correo_electronico)) AS email
    FROM tuti_common.dim_cliente
    WHERE correo_electronico IS NOT NULL
      AND TRIM(correo_electronico) <> ''
      AND correo_electronico LIKE '%@%'
),
-- 2) Unificamos todos los emails con flags por marca ----------------
all_users AS (
    SELECT
        email,
        MAX(ueno_flag)    AS ueno,
        MAX(monchis_flag) AS monchis,
        MAX(muv_flag)     AS muv,
        MAX(tuti_flag)    AS tuti
    FROM (
        SELECT email, 1 AS ueno_flag, 0 AS monchis_flag, 0 AS muv_flag, 0 AS tuti_flag FROM ueno
        UNION ALL
        SELECT email, 0, 1, 0, 0 FROM monchis
        UNION ALL
        SELECT email, 0, 0, 1, 0 FROM muv
        UNION ALL
        SELECT email, 0, 0, 0, 1 FROM tuti
    ) x
    GROUP BY email
)
-- 3) Contamos cada combinación (16 posibles) -----------------------
SELECT
    ueno,
    monchis,
    muv,
    tuti,
    COUNT(*) AS cant_usuarios,
    100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS pct_sobre_total
FROM all_users
GROUP BY
    ueno,
    monchis,
    muv,
    tuti
ORDER BY
    ueno DESC,
    monchis DESC,
    muv DESC,
    tuti DESC;