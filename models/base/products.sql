{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='src_productCode',
    incremental_strategy='delete+insert'
) }}

SELECT
    s.productCode AS src_productCode,
    s.productName,
    s.productLine,
    s.productScale,
    s.productVendor,
    s.productDescription,
    s.quantityInStock,
    s.buyPrice,
    s.MSRP,
    pl.dw_product_line_id,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'products') }} s
LEFT JOIN {{ ref('productlines') }} pl
    ON pl.productLine = s.productLine
LEFT JOIN {{ this }} d
    ON d.src_productCode = s.productCode
{% if is_incremental() %}
WHERE d.src_productCode IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR d.dw_product_line_id IS NULL
{% endif %}