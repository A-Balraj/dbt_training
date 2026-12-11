{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='officeCode',
    incremental_strategy='delete+insert'
) }}

SELECT
    s.officeCode,
    s.city,
    s.phone,
    s.addressLine1,
    s.addressLine2,
    s.state,
    s.country,
    s.postalCode,
    s.territory,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'offices') }} s
LEFT JOIN {{ this }} d
    ON d.officeCode = s.officeCode
{% if is_incremental() %}
WHERE d.officeCode IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
{% endif %}