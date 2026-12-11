{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key=['src_customerNumber', 'checkNumber'],
    incremental_strategy='delete+insert'
) }}

SELECT
    c.dw_customer_id,
    s.customerNumber AS src_customerNumber,
    s.checkNumber,
    s.paymentDate,
    s.amount,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'payments') }} s
LEFT JOIN {{ ref('customers') }} c
    ON c.src_customerNumber = s.customerNumber
LEFT JOIN {{ this }} d
    ON d.src_customerNumber = s.customerNumber
   AND d.checkNumber = s.checkNumber
{% if is_incremental() %}
WHERE d.src_customerNumber IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR d.dw_customer_id IS NULL
{% endif %}