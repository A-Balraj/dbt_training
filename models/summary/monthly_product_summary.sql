{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key=['start_of_the_month_date', 'dw_product_id']
) }}

WITH batch_parameters AS (
    SELECT
        CASE
            WHEN '{{ batch['etl_batch_date'] }}' = '2005-06-09' THEN '2001-01-01'::DATE
            ELSE '{{ batch['etl_batch_date'] }}'::DATE
        END AS batch_date
),

customer_daily_activity AS (
    SELECT
        od.dw_product_id,
        o.orderDate::DATE AS summary_date,
        COUNT(DISTINCT o.dw_customer_id) AS customer_count
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON od.dw_order_id = o.dw_order_id
    CROSS JOIN batch_parameters bp
    WHERE o.orderDate >= bp.batch_date
    GROUP BY od.dw_product_id, o.orderDate::DATE
),

customer_activity_monthly AS (
    SELECT
        dw_product_id,
        DATE_TRUNC('month', summary_date)::DATE AS start_of_the_month_date,
        SUM(customer_count) AS customer_apd
    FROM customer_daily_activity
    GROUP BY dw_product_id, DATE_TRUNC('month', summary_date)::DATE
),

order_amounts AS (
    SELECT
        od.dw_product_id,
        DATE_TRUNC('month', o.orderDate)::DATE AS start_of_the_month_date,
        COUNT(DISTINCT o.dw_customer_id) AS customer_apm,
        SUM(od.quantityOrdered * p.buyPrice) AS product_cost_amount,
        SUM(od.quantityOrdered * p.MSRP) AS product_mrp_amount
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON od.dw_order_id = o.dw_order_id
    JOIN {{ ref('products') }} p ON od.dw_product_id = p.dw_product_id
    CROSS JOIN batch_parameters bp
    WHERE o.orderDate >= bp.batch_date
    GROUP BY od.dw_product_id, DATE_TRUNC('month', o.orderDate)::DATE
),

cancelled_order_amounts AS (
    SELECT
        od.dw_product_id,
        DATE_TRUNC('month', o.cancelledDate)::DATE AS start_of_the_month_date,
        SUM(od.quantityOrdered) AS cancelled_product_qty,
        SUM(od.quantityOrdered * p.buyPrice) AS cancelled_cost_amount,
        SUM(od.quantityOrdered * p.MSRP) AS cancelled_mrp_amount,
        COUNT(DISTINCT o.cancelledDate::DATE) AS cancelled_order_apd
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON od.dw_order_id = o.dw_order_id
    JOIN {{ ref('products') }} p ON od.dw_product_id = p.dw_product_id
    CROSS JOIN batch_parameters bp
    WHERE UPPER(o.status) = 'CANCELLED'
      AND o.cancelledDate >= bp.batch_date
    GROUP BY od.dw_product_id, DATE_TRUNC('month', o.cancelledDate)::DATE
),

activity_dates AS (
    SELECT dw_product_id, start_of_the_month_date FROM order_amounts
    UNION
    SELECT dw_product_id, start_of_the_month_date FROM cancelled_order_amounts
)

SELECT
    ad.start_of_the_month_date,
    ad.dw_product_id,
    COALESCE(ca.customer_apd, 0) AS customer_apd,
    COALESCE(oa.customer_apm, 0) AS customer_apm,
    COALESCE(oa.product_cost_amount, 0) AS product_cost_amount,
    COALESCE(oa.product_mrp_amount, 0) AS product_mrp_amount,
    COALESCE(coa.cancelled_product_qty, 0) AS cancelled_product_qty,
    COALESCE(coa.cancelled_cost_amount, 0) AS cancelled_cost_amount,
    COALESCE(coa.cancelled_mrp_amount, 0) AS cancelled_mrp_amount,
    COALESCE(coa.cancelled_order_apd, 0) AS cancelled_order_apd,
    CASE WHEN coa.dw_product_id IS NOT NULL THEN 1 ELSE 0 END AS cancelled_order_apm,
    GETDATE() AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM activity_dates ad
LEFT JOIN customer_activity_monthly ca
    ON ad.dw_product_id = ca.dw_product_id AND ad.start_of_the_month_date = ca.start_of_the_month_date
LEFT JOIN order_amounts oa
    ON ad.dw_product_id = oa.dw_product_id AND ad.start_of_the_month_date = oa.start_of_the_month_date
LEFT JOIN cancelled_order_amounts coa
    ON ad.dw_product_id = coa.dw_product_id AND ad.start_of_the_month_date = coa.start_of_the_month_date