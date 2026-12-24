WITH unique_cars AS (
    SELECT
        brand,
        model
    FROM {{ ref('stg_sales') }}

    UNION

    SELECT
        brand,
        model
    FROM {{ ref('stg_payments') }}
)

SELECT
    ROW_NUMBER() OVER (ORDER BY brand, model) AS car_key,
    brand,
    model
FROM unique_cars