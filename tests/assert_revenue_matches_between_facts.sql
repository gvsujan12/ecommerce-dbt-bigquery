-- Earned revenue must be the same whether added up by order or by item.
with by_order as (
    select sum(earned_revenue) as total from {{ ref('fct_orders') }}
),

by_item as (
    select sum(sale_price) as total
    from {{ ref('fct_order_items') }}
    where item_status = 'Complete'
)

select by_order.total as order_total, by_item.total as item_total
from by_order
cross join by_item
where abs(by_order.total - by_item.total) > 0.01
