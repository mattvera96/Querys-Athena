
WITH beneficios_promotion  as (

        WITH promotion_duplicado AS (
            SELECT
                json_parse(payload) AS p,
                partition_date,
                json_extract_scalar(payload, '$.id') AS promotion_id,
                TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) AS updated_at,
                ROW_NUMBER() OVER (
                    PARTITION BY json_extract_scalar(payload, '$.id')
                    ORDER BY partition_date DESC,
                             TRY(CAST(json_extract_scalar(payload, '$.updated_at') AS TIMESTAMP)) DESC
                ) AS ultima_version
            FROM ueno_staging.ueno_beneficios_promotions
            WHERE CAST(json_extract_scalar(payload, '$.is_active') AS boolean) = true
        ),
        -- Paso 1: Extraer los arrays de tipos de operación por promotion_id
        promotion_rule_types AS (
            SELECT
                pd.promotion_id,
                -- ¡CORRECCIÓN AQUÍ! Usar JSON_FORMAT para convertir el tipo JSON a VARCHAR
                JSON_FORMAT(json_extract(rule_element, '$.values')) AS operation_types_json_string,
                ROW_NUMBER() OVER (PARTITION BY pd.promotion_id ORDER BY 1) as rn_rule_type
            FROM
                promotion_duplicado pd
            CROSS JOIN UNNEST(CAST(json_extract(pd.p, '$.configuration.input.rules') AS ARRAY<JSON>)) AS t_rules(rule_element)
            WHERE
                json_extract_scalar(rule_element, '$.name') = 'operation.type'
        ),
        -- Paso 2: Unir los datos principales de la promoción con sus tipos de operación y desempaquetar validDateRange
        promotion_details_with_types AS (
            SELECT
                pd.p,
                pd.partition_date,
                pd.promotion_id,
                prt.operation_types_json_string,
                t3.range
            FROM
                promotion_duplicado pd
            LEFT JOIN promotion_rule_types prt ON pd.promotion_id = prt.promotion_id AND prt.rn_rule_type = 1
            CROSS JOIN UNNEST(CAST(json_extract(pd.p, '$.configuration.validDateRange') AS ARRAY<JSON>)) AS t3(range)
            WHERE
                pd.ultima_version = 1
                --AND DATE(pd.partition_date) BETWEEN DATE('2025-05-01') AND DATE('2025-05-31')
                AND CAST(json_extract_scalar(pd.p, '$.is_active') AS boolean) = true
        ),
        -- Paso 3: Desempaquetar los tipos de operación individuales (QR, TD, TC) para cada promoción
        unnested_operation_types AS (
            SELECT
                pdt.*,
                json_extract_scalar(type_element, '$') AS single_operation_type
            FROM
                promotion_details_with_types pdt
            CROSS JOIN UNNEST(
                CAST(
                    json_parse(
                        COALESCE(CAST(pdt.operation_types_json_string AS VARCHAR), '[]')
                    ) AS ARRAY<JSON>
                )
            ) AS t_types(type_element)
        )
        -- Consulta final: Agrupar y generar las banderas (flags)
        SELECT
            json_extract_scalar(p, '$.id') AS promotion_id,
            json_extract_scalar(p, '$.name') AS promotion_name,
            json_extract_scalar(p, '$.description') AS description,
            MAX(CASE WHEN single_operation_type = 'QR' THEN 1 ELSE 0 END) AS flag_mdp_qr,
            MAX(CASE WHEN single_operation_type = 'TD' THEN 1 ELSE 0 END) AS flag_mdp_td,
            MAX(CASE WHEN single_operation_type = 'TC' THEN 1 ELSE 0 END) AS flag_mdp_tc,
            from_iso8601_timestamp(Min(json_extract_scalar(range, '$.startDate'))) AS start_date,
            Max(json_extract_scalar(range, '$.endDate')) AS end_date,
            json_extract_scalar(p, '$.segmentation.levels[0].relation.accumalative') AS global_config,
            json_extract_scalar(p, '$.configuration.attachment.target') AS desc_attachment_target,
            partition_date--,
            --p AS data
        FROM
            unnested_operation_types
        GROUP BY
            json_extract_scalar(p, '$.id'),
            json_extract_scalar(p, '$.name'),
            json_extract_scalar(p, '$.description'),
            json_extract_scalar(p, '$.segmentation.levels[0].relation.accumalative'),
            json_extract_scalar(p, '$.configuration.attachment.target'),
            partition_date--,
           -- p;
 )
 select promotion_id,promotion_name,description,start_date,end_date,extract(month from start_date) as mes_promo
 from beneficios_promotion
where extract(month from start_date)=6