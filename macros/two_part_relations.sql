{% macro ref(model_name) %}
  {% set rel = builtins.ref(model_name) %}
  {% do return(rel.include(database=false)) %}
{% endmacro %}

{% macro source(source_name, table_name) %}
  {% set rel = builtins.source(source_name, table_name) %}
  {% do return(rel.include(database=false)) %}
{% endmacro %}
