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
        sum(earned_revenue) as earned_revenue,
        safe_divide(countif(order_count > 0), count(*)) as buyer_rate,
        safe_divide(sum(earned_revenue), countif(order_count > 0))
            as earned_revenue_per_buyer

    from customers
    group by traffic_source

)

select * from final
