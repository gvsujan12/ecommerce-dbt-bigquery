-- Fact table: one row per order.
with orders as (

    select * from {{ ref('stg_thelook__orders') }}

),

order_revenue as (

    select * from {{ ref('int_order_items__grouped_by_order') }}

),

final as (

    select
        orders.order_id,
        orders.user_id,
        orders.order_status,
        orders.ordered_at,
        orders.item_count,
        coalesce(order_revenue.earned_revenue, 0) as earned_revenue,
        coalesce(order_revenue.pending_revenue, 0) as pending_revenue

    from orders
    -- left join: keep every order, even one with no item rows
    left join order_revenue
        on orders.order_id = order_revenue.order_id

)

select * from final
