{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='src_customerNumber',
    incremental_strategy='delete+insert'
) }}

SELECT
    s.customerNumber AS src_customerNumber,
    s.customerName,
    s.contactLastName,
    s.contactFirstName,
    s.phone,
    s.addressLine1,
    s.addressLine2,
    s.city,
    s.state,
    s.postalCode,
    s.country,
    s.salesRepEmployeeNumber,
    e.dw_employee_id,
    s.creditLimit,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'customers') }} s
LEFT JOIN {{ ref('employees') }} e
    ON s.salesRepEmployeeNumber = e.employeeNumber
LEFT JOIN {{ this }} d
    ON d.src_customerNumber = s.customerNumber
{% if is_incremental() %}
WHERE d.src_customerNumber IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR (s.salesRepEmployeeNumber IS NOT NULL AND d.dw_employee_id IS NULL)
{% endif %}