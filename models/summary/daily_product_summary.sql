{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key=['summary_date', 'dw_product_id'],
    incremental_strategy='merge'
) }}

WITH batch_parameters AS (
    SELECT
        CASE
            WHEN '{{ batch['etl_batch_date'] }}' = '2005-06-09' THEN '2001-01-01'::DATE
            ELSE '{{ batch['etl_batch_date'] }}'::DATE
        END AS batch_date
),

order_amounts AS (
    SELECT
        od.dw_product_id,
        o.orderDate::DATE AS summary_date,
        COUNT(DISTINCT o.dw_customer_id) AS customer_apd,
        SUM(od.quantityOrdered * p.buyPrice) AS product_cost_amount,
        SUM(od.quantityOrdered * p.MSRP) AS product_mrp_amount
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON od.dw_order_id = o.dw_order_id
    JOIN {{ ref('products') }} p ON od.dw_product_id = p.dw_product_id
    CROSS JOIN batch_parameters bp
    WHERE o.orderDate >= bp.batch_date
    GROUP BY od.dw_product_id, o.orderDate::DATE
),

cancelled_order_amounts AS (
    SELECT
        od.dw_product_id,
        o.cancelledDate::DATE AS summary_date,
        SUM(od.quantityOrdered) AS cancelled_product_qty,
        SUM(od.quantityOrdered * p.buyPrice) AS cancelled_cost_amount,
        SUM(od.quantityOrdered * p.MSRP) AS cancelled_mrp_amount,
        COUNT(DISTINCT o.dw_order_id) AS cancelled_order_count
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON od.dw_order_id = o.dw_order_id
    JOIN {{ ref('products') }} p ON od.dw_product_id = p.dw_product_id
    CROSS JOIN batch_parameters bp
    WHERE UPPER(o.status) = 'CANCELLED'
      AND o.cancelledDate >= bp.batch_date
    GROUP BY od.dw_product_id, o.cancelledDate::DATE
),

activity_dates AS (
    SELECT dw_product_id, summary_date FROM order_amounts
    UNION
    SELECT dw_product_id, summary_date FROM cancelled_order_amounts
)

SELECT
    ad.summary_date,
    ad.dw_product_id,
    COALESCE(oa.customer_apd, 0) AS customer_apd,
    COALESCE(oa.product_cost_amount, 0) AS product_cost_amount,
    COALESCE(oa.product_mrp_amount, 0) AS product_mrp_amount,
    COALESCE(ca.cancelled_product_qty, 0) AS cancelled_product_qty,
    COALESCE(ca.cancelled_cost_amount, 0) AS cancelled_cost_amount,
    COALESCE(ca.cancelled_mrp_amount, 0) AS cancelled_mrp_amount,
    CASE WHEN COALESCE(ca.cancelled_order_count, 0) > 0 THEN 1 ELSE 0 END AS cancelled_order_apd,
    GETDATE() AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM activity_dates ad
LEFT JOIN order_amounts oa
    ON ad.dw_product_id = oa.dw_product_id AND ad.summary_date = oa.summary_date
LEFT JOIN cancelled_order_amounts ca
    ON ad.dw_product_id = ca.dw_product_id AND ad.summary_date = ca.summary_date