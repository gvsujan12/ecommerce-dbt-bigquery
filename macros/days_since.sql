-- Whole days between today and a timestamp or date column.
-- Usage: {{ days_since('ordered_at') }}
{% macro days_since(timestamp_column) %}
    date_diff(current_date(), date({{ timestamp_column }}), day)
{% endmacro %}
