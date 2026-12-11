{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='productLine',
    incremental_strategy='delete+insert'
) }}

SELECT
    s.productLine,
    s.textDescription,
    s.htmlDescription,
    CASE WHEN s.image IS NULL OR s.image = '' THEN NULL ELSE TO_VARBYTE(s.image, 'utf8') END AS image,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'productlines') }} s
LEFT JOIN {{ this }} d
    ON d.productLine = s.productLine
{% if is_incremental() %}
WHERE d.productLine IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
{% endif %}