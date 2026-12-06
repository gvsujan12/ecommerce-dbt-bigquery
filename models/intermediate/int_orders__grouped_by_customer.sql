-- One row per customer who has placed at least one order, of ANY status.
-- "Kept" orders still hold earned or pending money; they drive revenue and recency.
-- Cancelled and returned orders are counted separately: they show behaviour.
with orders as (

    select * from {{ ref('stg_thelook__orders') }}

),

order_revenue as (

    select * from {{ ref('int_order_items__grouped_by_order') }}

),

orders_with_revenue as (

    select
        orders.user_id,
        orders.order_id,
        orders.order_status,
        orders.ordered_at,
        coalesce(order_revenue.earned_revenue, 0) as earned_revenue,
        coalesce(order_revenue.pending_revenue, 0) as pending_revenue,
        coalesce(order_revenue.earned_revenue, 0)
            + coalesce(order_revenue.pending_revenue, 0) > 0 as is_kept

    from orders
    -- left join: an order with no item rows must still be counted
    left join order_revenue
        on orders.order_id = order_revenue.order_id

),

grouped as (

    select
        user_id,
        count(*) as total_order_count,
        countif(is_kept) as order_count,
        countif(order_status = 'Cancelled') as cancelled_order_count,
        countif(order_status = 'Returned') as returned_order_count,
        min(case when is_kept then ordered_at end) as first_ordered_at,
        max(case when is_kept then ordered_at end) as last_ordered_at,
        max(ordered_at) as last_any_order_at,
        sum(earned_revenue) as earned_revenue,
        sum(pending_revenue) as pending_revenue

    from orders_with_revenue
    group by user_id

)

select * from grouped
