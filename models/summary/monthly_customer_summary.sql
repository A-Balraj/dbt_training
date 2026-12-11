{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key=['start_of_the_month_date', 'dw_customer_id']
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
        o.dw_customer_id,
        DATE_TRUNC('month', o.orderDate)::DATE AS start_of_the_month_date,
        COUNT(DISTINCT o.dw_order_id) AS order_count,
        COUNT(DISTINCT o.orderDate::DATE) AS order_apd,
        SUM(od.quantityOrdered * od.priceEach) AS order_cost_amount,
        COUNT(od.dw_product_id) AS products_ordered_qty,
        SUM(od.quantityOrdered) AS products_items_qty,
        SUM(od.quantityOrdered * p.MSRP) AS order_mrp_amount
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON o.dw_order_id = od.dw_order_id
    JOIN {{ ref('products') }} p ON od.dw_product_id = p.dw_product_id
    CROSS JOIN batch_parameters bp
    WHERE o.orderDate >= bp.batch_date
    GROUP BY o.dw_customer_id, DATE_TRUNC('month', o.orderDate)::DATE
),

cancelled_order_amounts AS (
    SELECT
        o.dw_customer_id,
        DATE_TRUNC('month', o.cancelledDate)::DATE AS start_of_the_month_date,
        COUNT(DISTINCT o.dw_order_id) AS cancelled_order_count,
        COUNT(DISTINCT o.cancelledDate::DATE) AS cancelled_order_apd,
        SUM(od.quantityOrdered * od.priceEach) AS cancelled_order_amount
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON o.dw_order_id = od.dw_order_id
    CROSS JOIN batch_parameters bp
    WHERE UPPER(o.status) = 'CANCELLED'
      AND o.cancelledDate >= bp.batch_date
    GROUP BY o.dw_customer_id, DATE_TRUNC('month', o.cancelledDate)::DATE
),

shipped_order_amounts AS (
    SELECT
        o.dw_customer_id,
        DATE_TRUNC('month', o.shippedDate)::DATE AS start_of_the_month_date,
        COUNT(DISTINCT o.dw_order_id) AS shipped_order_count,
        COUNT(DISTINCT o.shippedDate::DATE) AS shipped_order_apd,
        SUM(od.quantityOrdered * od.priceEach) AS shipped_order_amount
    FROM {{ ref('orderdetails') }} od
    JOIN {{ ref('orders') }} o ON o.dw_order_id = od.dw_order_id
    CROSS JOIN batch_parameters bp
    WHERE LOWER(o.status) = 'shipped'
      AND o.shippedDate >= bp.batch_date
    GROUP BY o.dw_customer_id, DATE_TRUNC('month', o.shippedDate)::DATE
),

payment_amounts AS (
    SELECT
        p.dw_customer_id,
        DATE_TRUNC('month', p.paymentDate)::DATE AS start_of_the_month_date,
        COUNT(DISTINCT p.paymentDate::DATE) AS payment_apd,
        SUM(p.amount) AS payment_amount
    FROM {{ ref('payments') }} p
    CROSS JOIN batch_parameters bp
    WHERE p.paymentDate >= bp.batch_date
    GROUP BY p.dw_customer_id, DATE_TRUNC('month', p.paymentDate)::DATE
),

first_payment AS (
    SELECT
        p.dw_customer_id,
        MIN(p.paymentDate::DATE) AS first_payment_date
    FROM {{ ref('payments') }} p
    CROSS JOIN batch_parameters bp
    WHERE p.paymentDate >= bp.batch_date
    GROUP BY p.dw_customer_id
),

activity_dates AS (
    SELECT dw_customer_id, start_of_the_month_date FROM order_amounts
    UNION
    SELECT dw_customer_id, start_of_the_month_date FROM cancelled_order_amounts
    UNION
    SELECT dw_customer_id, start_of_the_month_date FROM shipped_order_amounts
    UNION
    SELECT dw_customer_id, start_of_the_month_date FROM payment_amounts
    UNION
    SELECT c.dw_customer_id, DATE_TRUNC('month', c.src_create_timestamp)::DATE AS start_of_the_month_date
    FROM {{ ref('customers') }} c
    CROSS JOIN batch_parameters bp
    WHERE c.src_create_timestamp >= bp.batch_date
)

SELECT
    ad.start_of_the_month_date,
    c.dw_customer_id,
    COALESCE(oa.order_count, 0) AS order_count,
    COALESCE(oa.order_apd, 0) AS order_apd,
    CASE WHEN oa.dw_customer_id IS NOT NULL THEN 1 ELSE 0 END AS order_apm,
    COALESCE(oa.order_cost_amount, 0) AS order_cost_amount,
    COALESCE(ca.cancelled_order_count, 0) AS cancelled_order_count,
    COALESCE(ca.cancelled_order_amount, 0) AS cancelled_order_amount,
    COALESCE(ca.cancelled_order_apd, 0) AS cancelled_order_apd,
    CASE WHEN ca.dw_customer_id IS NOT NULL THEN 1 ELSE 0 END AS cancelled_order_apm,
    COALESCE(sa.shipped_order_count, 0) AS shipped_order_count,
    COALESCE(sa.shipped_order_amount, 0) AS shipped_order_amount,
    COALESCE(sa.shipped_order_apd, 0) AS shipped_order_apd,
    CASE WHEN sa.dw_customer_id IS NOT NULL THEN 1 ELSE 0 END AS shipped_order_apm,
    COALESCE(pa.payment_apd, 0) AS payment_apd,
    CASE WHEN pa.dw_customer_id IS NOT NULL THEN 1 ELSE 0 END AS payment_apm,
    COALESCE(pa.payment_amount, 0) AS payment_amount,
    COALESCE(oa.products_ordered_qty, 0) AS products_ordered_qty,
    COALESCE(oa.products_items_qty, 0) AS products_items_qty,
    COALESCE(oa.order_mrp_amount, 0) AS order_mrp_amount,
    CASE WHEN DATE_TRUNC('month', c.src_create_timestamp)::DATE = ad.start_of_the_month_date THEN 1 ELSE 0 END AS new_customer_apd,
    CASE WHEN DATE_TRUNC('month', c.src_create_timestamp)::DATE = ad.start_of_the_month_date THEN 1 ELSE 0 END AS new_customer_apm,
    CASE WHEN DATE_TRUNC('month', fp.first_payment_date)::DATE = ad.start_of_the_month_date THEN 1 ELSE 0 END AS new_customer_paid_apd,
    CASE WHEN DATE_TRUNC('month', fp.first_payment_date)::DATE = ad.start_of_the_month_date THEN 1 ELSE 0 END AS new_customer_paid_apm,
    GETDATE() AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM activity_dates ad
INNER JOIN {{ ref('customers') }} c
    ON ad.dw_customer_id = c.dw_customer_id
LEFT JOIN order_amounts oa
    ON ad.dw_customer_id = oa.dw_customer_id AND ad.start_of_the_month_date = oa.start_of_the_month_date
LEFT JOIN cancelled_order_amounts ca
    ON ad.dw_customer_id = ca.dw_customer_id AND ad.start_of_the_month_date = ca.start_of_the_month_date
LEFT JOIN shipped_order_amounts sa
    ON ad.dw_customer_id = sa.dw_customer_id AND ad.start_of_the_month_date = sa.start_of_the_month_date
LEFT JOIN payment_amounts pa
    ON ad.dw_customer_id = pa.dw_customer_id AND ad.start_of_the_month_date = pa.start_of_the_month_date
LEFT JOIN first_payment fp
    ON ad.dw_customer_id = fp.dw_customer_id