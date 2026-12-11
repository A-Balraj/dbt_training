{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key=['src_orderNumber', 'orderLineNumber'],
    incremental_strategy='delete+insert'
) }}

SELECT
    o.dw_order_id,
    p.dw_product_id,
    s.orderNumber AS src_orderNumber,
    s.productCode AS src_productCode,
    s.quantityOrdered,
    s.priceEach,
    s.orderLineNumber,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'orderdetails') }} s
LEFT JOIN {{ ref('orders') }} o
    ON o.src_orderNumber = s.orderNumber
LEFT JOIN {{ ref('products') }} p
    ON p.src_productCode = s.productCode
LEFT JOIN {{ this }} d
    ON d.src_orderNumber = s.orderNumber
   AND d.orderLineNumber = s.orderLineNumber
{% if is_incremental() %}
WHERE d.src_orderNumber IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR d.dw_order_id IS NULL
   OR d.dw_product_id IS NULL
{% endif %}