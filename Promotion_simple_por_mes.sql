WITH promotion_duplicado AS (
    SELECT
        json_parse(payload) AS p,
        json_extract_scalar(payload, '$.id') AS promotion_id,
        json_extract_scalar(payload, '$.name') AS promotion_name,
        TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
        partition_date,
        ROW_NUMBER() OVER (
            PARTITION BY json_extract_scalar(payload, '$.id')
            ORDER BY partition_date DESC,
                     TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
        ) AS ultima_version
    FROM ueno_staging.ueno_beneficios_promotions
    WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
),

promotion_with_dates AS (
    SELECT
        pd.promotion_id,
        pd.promotion_name,
        pd.partition_date,
        from_iso8601_timestamp(MIN(json_extract_scalar(range, '$.startDate'))) AS start_date,
        MAX(json_extract_scalar(range, '$.endDate')) AS end_date
    FROM promotion_duplicado pd
    CROSS JOIN UNNEST(CAST(json_extract(pd.p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t(range)
    WHERE pd.ultima_version = 1
    GROUP BY pd.promotion_id, pd.promotion_name, pd.partition_date
)

SELECT 
    promotion_id,
    promotion_name,
    start_date,
    end_date,
    EXTRACT(MONTH FROM start_date) AS mes_promo
FROM promotion_with_dates
WHERE EXTRACT(MONTH FROM start_date) = 4;
