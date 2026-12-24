-- Завдання 2.2
-- Модель stg_sales створена як представлення (VIEW),
-- оскільки для моделей у директорії staging
-- налаштовано матеріалізацію view у dbt_project.yml.

-- Завдання 3.2
-- У таблиці dim_car створено 11 записів.
-- Це підтверджено логом dbt run: [SELECT 11 in 0.03s].


-- Завдання 4

SELECT
    brand,
    SUM(revenue) AS total_revenue
FROM analytics.brand_monthly_revenue
GROUP BY brand
ORDER BY total_revenue DESC;

-- Найбільшу сумарну виручку має бренд Škoda.
-- Загальна виручка становить 32 040 000.

-- Завдання 5
-- Моделі, які безпосередньо залежать від stg_payments:
-- dim_car та dim_showroom.
--
-- Так, модель fct_sales опосередковано залежить
-- від stg_payments через dim_car та dim_showroom.