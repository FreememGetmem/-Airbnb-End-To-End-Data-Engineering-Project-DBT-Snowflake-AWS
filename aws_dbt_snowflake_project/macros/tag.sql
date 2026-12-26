{% macro tag(colname) %}
    CASE
        WHEN {{ colname }} < 100 THEN 'Low'
        WHEN {{ colname }} < 200 THEN 'Medium'
        ELSE 'High'
    END
{% endmacro %}