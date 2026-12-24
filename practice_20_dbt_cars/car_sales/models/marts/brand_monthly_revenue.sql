SELECT
    c.brand,
    CAST(DATE_TRUNC('month', f.sale_date) AS DATE) AS sales_month,
    COUNT(*) AS cars_sold,
    SUM(f.sale_price) AS revenue
FROM {{ ref('fct_sales') }} AS f
JOIN {{ ref('dim_car') }} AS c
    ON f.car_key = c.car_key
GROUP BY
    c.brand,
    CAST(DATE_TRUNC('month', f.sale_date) AS DATE)