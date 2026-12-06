-- Orders still Shipped or Processing more than 30 days after being placed.
-- 30 days is an assumed limit.
with orders as (

    select * from {{ ref('fct_orders') }}

),

final as (

    select
        order_id,
        user_id,
        order_status,
        ordered_at,
        {{ days_since('ordered_at') }} as days_open,
        pending_revenue

    from orders
    where order_status in ('Shipped', 'Processing')
        and {{ days_since('ordered_at') }} > 30

)

select * from final
