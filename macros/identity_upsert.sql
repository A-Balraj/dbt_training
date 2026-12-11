{% materialization incremental, adapter='redshift', supported_languages=['sql'] %}
  {%- set unique_key = config.get('unique_key') -%}
  {%- set target_relation = this -%}
  {%- set tmp_relation = make_temp_relation(target_relation) -%}

  {{ run_hooks(pre_hooks, inside_transaction=False) }}
  {{ run_hooks(pre_hooks, inside_transaction=True) }}

  {% call statement('create_tmp') %}
    CREATE TEMPORARY TABLE {{ tmp_relation.include(database=false, schema=false) }} AS (
      {{ sql }}
    );
  {% endcall %}

  {% set dest_columns = adapter.get_columns_in_relation(target_relation) %}
  {% set tmp_columns = adapter.get_columns_in_relation(tmp_relation) %}
  {% set tmp_col_names = tmp_columns | map(attribute='name') | map('lower') | list %}
  {% set sync_cols = [] %}
  {% for col in dest_columns %}
    {% if col.name | lower in tmp_col_names %}
      {% do sync_cols.append(col.quoted) %}
    {% endif %}
  {% endfor %}

  {% call statement('main') %}
    {% if unique_key is not none %}
      {% set keys = [unique_key] if unique_key is string else unique_key %}
      {% set key_lowers = keys | map('lower') | list %}
      {% set update_cols = [] %}
      {% for col in dest_columns %}
        {% if (col.name | lower in tmp_col_names) and (col.name | lower not in key_lowers) and (col.name | lower != 'dw_create_timestamp') %}
          {% do update_cols.append(col.quoted ~ ' = s.' ~ col.quoted) %}
        {% endif %}
      {% endfor %}

      {% if update_cols | length > 0 %}
      UPDATE {{ target_relation }}
      SET {{ update_cols | join(', ') }}
      FROM {{ tmp_relation.include(database=false, schema=false) }} s
      WHERE {% for k in keys %}{{ target_relation }}.{{ adapter.quote(k) }} = s.{{ adapter.quote(k) }}{% if not loop.last %} AND {% endif %}{% endfor %};
      {% endif %}

      INSERT INTO {{ target_relation }} ({{ sync_cols | join(', ') }})
      SELECT {% for c in sync_cols %}s.{{ c }}{% if not loop.last %}, {% endif %}{% endfor %}
      FROM {{ tmp_relation.include(database=false, schema=false) }} s
      WHERE NOT EXISTS (
        SELECT 1 FROM {{ target_relation }} t
        WHERE {% for k in keys %}t.{{ adapter.quote(k) }} = s.{{ adapter.quote(k) }}{% if not loop.last %} AND {% endif %}{% endfor %}
      );
    {% else %}
      INSERT INTO {{ target_relation }} ({{ sync_cols | join(', ') }})
      SELECT {{ sync_cols | join(', ') }}
      FROM {{ tmp_relation.include(database=false, schema=false) }};
    {% endif %}
  {% endcall %}

  {{ run_hooks(post_hooks, inside_transaction=True) }}
  {% do adapter.commit() %}
  {{ run_hooks(post_hooks, inside_transaction=False) }}

  {{ return({'relations': [target_relation]}) }}
{% endmaterialization %}
