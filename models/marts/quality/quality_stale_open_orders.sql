-- Orders still Shipped or Processing for more than stale_order_days (see vars in dbt_project.yml).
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
    where
        order_status in ('Shipped', 'Processing')
        and {{ days_since('ordered_at') }} > {{ var('stale_order_days') }}

)

select * from final
