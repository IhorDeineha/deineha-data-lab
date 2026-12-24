SELECT
    CAST(sale_id AS INTEGER) AS sale_id,
    CAST(sale_date AS DATE) AS sale_date,
    CAST(delivery_date AS DATE) AS delivery_date,
    brand,
    model,
    CAST(customer_id AS INTEGER) AS customer_id,
    showroom,
    payment_type,
    CAST(sale_price AS INTEGER) AS sale_price,
    CAST(discount AS INTEGER) AS discount
FROM {{ source('raw', 'sales') }}