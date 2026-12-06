-- One row per order: item count plus earned and pending revenue.
-- Which statuses are earned or pending comes from the seed item_status_groups.
with order_items as (

    select * from {{ ref('stg_thelook__order_items') }}

),

status_groups as (

    select * from {{ ref('item_status_groups') }}

),

joined as (

    select
        order_items.order_id,
        order_items.sale_price,
        status_groups.revenue_group

    from order_items
    left join status_groups
        on order_items.item_status = status_groups.item_status

),

grouped as (

    select
        order_id,
        count(*) as item_count,

        sum(case
            when revenue_group = 'earned'
                then sale_price
            else 0
        end) as earned_revenue,

        sum(case
            when revenue_group = 'pending'
                then sale_price
            else 0
        end) as pending_revenue

    from joined
    group by order_id

)

select * from grouped
