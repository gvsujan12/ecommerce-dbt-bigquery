-- Dimension table: one row per registered customer, with their health.
with users as (

    select * from {{ ref('stg_thelook__users') }}

),

customer_orders as (

    select * from {{ ref('int_orders__grouped_by_customer') }}

),

joined as (

    select
        users.user_id,
        users.first_name,
        users.last_name,
        users.email,
        users.country,
        users.traffic_source,
        users.user_created_at,
        coalesce(customer_orders.total_order_count, 0) as total_order_count,
        coalesce(customer_orders.order_count, 0) as order_count,
        coalesce(customer_orders.cancelled_order_count, 0) as cancelled_order_count,
        coalesce(customer_orders.returned_order_count, 0) as returned_order_count,
        customer_orders.first_ordered_at,
        customer_orders.last_ordered_at,
        customer_orders.last_any_order_at,
        coalesce(customer_orders.earned_revenue, 0) as earned_revenue,
        coalesce(customer_orders.pending_revenue, 0) as pending_revenue,
        {{ days_since('customer_orders.last_ordered_at') }}
            as days_since_last_order

    from users
    left join customer_orders
        on users.user_id = customer_orders.user_id

),

final as (

    select
        *,
        -- thresholds come from vars in dbt_project.yml (active_days, at_risk_days)
        case
            when total_order_count = 0 then 'never_ordered'
            when order_count = 0 then 'no_kept_orders'
            when days_since_last_order <= {{ var('active_days') }} then 'active'
            when days_since_last_order <= {{ var('at_risk_days') }} then 'at_risk'
            else 'lapsed'
        end as customer_status

    from joined

)

select * from final
