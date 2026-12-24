
-- Stop execution if any SQL statement fails.
\set ON_ERROR_STOP on

BEGIN;

-- Create the raw schema.
CREATE SCHEMA IF NOT EXISTS raw;

-- Recreate raw tables for a full reload.
DROP TABLE IF EXISTS raw.payments;
DROP TABLE IF EXISTS raw.sales;

-- Create the raw sales table.
CREATE TABLE raw.sales (
    sale_id       text,
    sale_date     text,
    delivery_date text,
    brand         text,
    model         text,
    customer_id   text,
    customer_name text,
    customer_city text,
    showroom      text,
    manager_id    text,
    manager_name  text,
    payment_type  text,
    trade_in      text,
    sale_price    text,
    discount      text
);

-- Create the raw payments table.
CREATE TABLE raw.payments (
    payment_id    text,
    sale_id       text,
    payment_date  text,
    amount        text,
    payment_kind  text,
    customer_id   text,
    customer_name text,
    customer_city text,
    showroom      text,
    brand         text,
    model         text,
    loaded_at     timestamptz
);

-- Load sales data from CSV.
COPY raw.sales
FROM '/data/sales.csv'
WITH (
    FORMAT csv,
    HEADER true,
    ENCODING 'UTF8'
);

-- Load payments data from CSV.
COPY raw.payments (
    payment_id,
    sale_id,
    payment_date,
    amount,
    payment_kind,
    customer_id,
    customer_name,
    customer_city,
    showroom,
    brand,
    model
)
FROM '/data/payments.csv'
WITH (
    FORMAT csv,
    HEADER true,
    ENCODING 'UTF8'
);

-- Set the ingestion timestamp to 02:00 UTC on the following day.
UPDATE raw.payments
SET loaded_at = (
    payment_date::date + INTERVAL '1 day 2 hours'
) AT TIME ZONE 'UTC';

COMMIT;
