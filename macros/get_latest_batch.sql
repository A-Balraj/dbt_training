{% macro get_latest_batch() %}
  {% set query %}
    SELECT 
      etl_batch_no,
      TO_CHAR(etl_batch_date, 'YYYY-MM-DD') AS etl_batch_date
    FROM etl_metadata.batch_control
    ORDER BY etl_batch_no DESC
    LIMIT 1
  {% endset %}

  {% if execute %}
    {% set results = run_query(query) %}
    {% if results and results.rows | length > 0 %}
      {% set batch_no = results.columns[0].values()[0] %}
      {% set batch_date = results.columns[1].values()[0] %}
      {{ log("Fetched batch from etl_metadata.batch_control -> etl_batch_no: " ~ batch_no ~ ", etl_batch_date: " ~ batch_date, info=True) }}
      {{ return({
        'etl_batch_no': batch_no,
        'etl_batch_date': batch_date
      }) }}
    {% endif %}
  {% endif %}

  {{ return({
    'etl_batch_no': var('etl_batch_no', 101),
    'etl_batch_date': var('etl_batch_date', '2005-06-09')
  }) }}
{% endmacro %}