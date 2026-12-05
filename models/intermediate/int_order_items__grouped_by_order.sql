with order_items as (

    select * from {{ ref('stg_thelook__order_items') }}   -- read your staging model

),

grouped as (

    select
        order_id,
        count(*) as item_count,                           -- items in the order

        sum(case when item_status = 'Complete'
            then sale_price else 0 end) as earned_revenue,

        sum(case when item_status in ('Shipped', 'Processing')
            then sale_price else 0 end) as pending_revenue

    from order_items
    group by order_id                                     -- one row per order

)

select * from grouped