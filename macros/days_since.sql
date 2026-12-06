-- Whole days between today and a timestamp or date column.
-- Usage in a model: days_since('ordered_at') written inside double curly braces.
{% macro days_since(timestamp_column) %}
    date_diff(current_date(), date({{ timestamp_column }}), day)
{% endmacro %}
