-- Singular test: returns bad rows, so no rows means pass.
select order_item_id, sale_price
from {{ ref('fct_order_items') }}
where sale_price is null or sale_price < 0
