-- One row per customer who has at least one kept order.
with orders as (

    select * from {{ ref('stg_thelook__orders') }}

),

order_revenue as (

    select * from {{ ref('int_order_items__grouped_by_order') }}

),

-- keep orders that still have money in them (not fully cancelled or returned)
kept_orders as (

    select
        orders.user_id,
        orders.order_id,
        orders.ordered_at,
        order_revenue.earned_revenue,
        order_revenue.pending_revenue

    from orders
    inner join order_revenue
        on orders.order_id = order_revenue.order_id
    where order_revenue.earned_revenue + order_revenue.pending_revenue > 0

),

grouped as (

    select
        user_id,
        count(*) as order_count,
        min(ordered_at) as first_ordered_at,
        max(ordered_at) as last_ordered_at,
        sum(earned_revenue) as earned_revenue,
        sum(pending_revenue) as pending_revenue

    from kept_orders
    group by user_id

)

select * from grouped
