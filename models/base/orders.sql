{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='src_orderNumber',
    incremental_strategy='delete+insert'
) }}

SELECT
    c.dw_customer_id,
    s.orderNumber AS src_orderNumber,
    s.orderDate,
    s.requiredDate,
    s.shippedDate,
    s.status,
    s.comments,
    s.customerNumber AS src_customerNumber,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date,
    s.cancelledDate
FROM {{ source('devstage', 'orders') }} s
LEFT JOIN {{ ref('customers') }} c
    ON c.src_customerNumber = s.customerNumber
LEFT JOIN {{ this }} d
    ON d.src_orderNumber = s.orderNumber
{% if is_incremental() %}
WHERE d.src_orderNumber IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR d.dw_customer_id IS NULL
{% endif %}