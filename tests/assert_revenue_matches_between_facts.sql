-- Earned revenue must be the same whether added up by order or by item.
-- Which statuses are "earned" comes from the seed, the same rule the models use.
with by_order as (
    select sum(earned_revenue) as total from {{ ref('fct_orders') }}
),

by_item as (
    select sum(fct_order_items.sale_price) as total
    from {{ ref('fct_order_items') }} as fct_order_items
    inner join {{ ref('item_status_groups') }} as status_groups
        on fct_order_items.item_status = status_groups.item_status
    where status_groups.revenue_group = 'earned'
)

select
    by_order.total as order_total,
    by_item.total as item_total
from by_order
cross join by_item
where abs(by_order.total - by_item.total) > 0.01
