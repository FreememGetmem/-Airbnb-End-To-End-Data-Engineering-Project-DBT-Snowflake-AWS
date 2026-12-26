{% macro trimmer(colname, node) %}
    {{ colname | trim | upper }}
{% endmacro %}