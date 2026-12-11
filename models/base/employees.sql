{% set batch = get_latest_batch() %}

{{ config(
    materialized='incremental',
    unique_key='employeeNumber',
    incremental_strategy='delete+insert',
    post_hook=[
        """
        UPDATE {{ this }} d
        SET dw_reporting_employee_id = r.dw_employee_id
        FROM {{ source('devstage', 'employees') }} s
        JOIN {{ this }} r ON r.employeeNumber = s.reportsTo
        WHERE d.employeeNumber = s.employeeNumber
          AND s.reportsTo IS NOT NULL
          AND (d.dw_reporting_employee_id IS NULL OR d.dw_reporting_employee_id <> r.dw_employee_id);
        """
    ]
) }}

SELECT
    s.employeeNumber,
    s.lastName,
    s.firstName,
    s.extension,
    s.email,
    s.officeCode,
    s.reportsTo,
    s.jobTitle,
    o.dw_office_id,
    r.dw_employee_id AS dw_reporting_employee_id,
    s.create_timestamp AS src_create_timestamp,
    s.update_timestamp AS src_update_timestamp,
    COALESCE(d.dw_create_timestamp, GETDATE()) AS dw_create_timestamp,
    GETDATE() AS dw_update_timestamp,
    {{ batch['etl_batch_no'] }}::INTEGER AS etl_batch_no,
    '{{ batch['etl_batch_date'] }}'::DATE AS etl_batch_date
FROM {{ source('devstage', 'employees') }} s
LEFT JOIN {{ ref('offices') }} o
    ON o.officeCode = s.officeCode
LEFT JOIN {{ this }} r
    ON r.employeeNumber = s.reportsTo
LEFT JOIN {{ this }} d
    ON d.employeeNumber = s.employeeNumber
{% if is_incremental() %}
WHERE d.employeeNumber IS NULL
   OR d.src_update_timestamp IS NULL
   OR s.update_timestamp > d.src_update_timestamp
   OR d.dw_office_id IS NULL
{% endif %}