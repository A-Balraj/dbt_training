{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    incremental_strategy='append',
    pre_hook=[
        """
        UPDATE {{ this }}
        SET
            effective_to_date = DATEADD(day, -1, '""" ~ batch['etl_batch_date'] ~ """'::DATE),
            dw_active_record_ind = 0,
            dw_update_timestamp = GETDATE(),
            update_etl_batch_no = """ ~ batch['etl_batch_no'] ~ """::INTEGER,
            update_etl_batch_date = '""" ~ batch['etl_batch_date'] ~ """'::DATE
        FROM {{ ref('customers') }} c
        WHERE {{ this }}.dw_customer_id = c.dw_customer_id
          AND {{ this }}.dw_active_record_ind = 1
          AND {{ this }}.creditLimit IS DISTINCT FROM c.creditLimit;
        """
    ]
) }}

SELECT
    c.dw_customer_id,
    c.creditLimit,
    '{{ batch['etl_batch_date'] }}'::DATE AS effective_from_date,
    '9999-12-31'::DATE AS effective_to_date,
    1 AS dw_active_record_ind,
    GETDATE() AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS create_etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS create_etl_batch_date,
    NULL::INTEGER AS update_etl_batch_no,
    NULL::DATE AS update_etl_batch_date
FROM {{ ref('customers') }} c
LEFT JOIN {{ this }} h
    ON h.dw_customer_id = c.dw_customer_id
   AND h.dw_active_record_ind = 1
WHERE h.dw_customer_id IS NULL
