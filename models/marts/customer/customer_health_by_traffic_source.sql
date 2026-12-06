-- One row per traffic source: which channels bring customers who buy and stay?
with customers as (

    select * from {{ ref('dim_customers') }}

),

final as (

    select
        traffic_source,
        count(*) as customer_count,
        countif(order_count > 0) as buyer_count,
        countif(customer_status = 'active') as active_count,
        sum(total_order_count) as total_orders,
        sum(cancelled_order_count) as cancelled_orders,
        sum(returned_order_count) as returned_orders,
        sum(earned_revenue) as earned_revenue,
        safe_divide(sum(cancelled_order_count), sum(total_order_count))
            as cancellation_rate,
        safe_divide(sum(returned_order_count), sum(total_order_count))
            as return_rate,
        safe_divide(countif(order_count > 0), count(*)) as buyer_rate,
        safe_divide(sum(earned_revenue), countif(order_count > 0))
            as earned_revenue_per_buyer

    from customers
    group by traffic_source

)

select * from final
