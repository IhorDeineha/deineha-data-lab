SELECT
    CAST(payment_id AS INTEGER) AS payment_id,
    CAST(sale_id AS INTEGER) AS sale_id,
    CAST(payment_date AS DATE) AS payment_date,
    CAST(amount AS INTEGER) AS amount,
    payment_kind,
    CAST(customer_id AS INTEGER) AS customer_id,
    showroom,
    brand,
    model,
    loaded_at
FROM  {{ source('raw', 'payments') }}