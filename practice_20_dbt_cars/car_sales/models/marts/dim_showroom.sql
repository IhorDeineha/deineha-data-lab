WITH unique_showrooms AS (
    SELECT showroom
    FROM {{ ref('stg_sales') }}

    UNION

    SELECT showroom
    FROM {{ ref('stg_payments') }}
)

SELECT
    ROW_NUMBER() OVER (ORDER BY s.showroom) AS showroom_key,
    s.showroom,
    r.region
FROM unique_showrooms AS s
LEFT JOIN {{ ref('showrooms') }} AS r
    ON s.showroom = r.showroom