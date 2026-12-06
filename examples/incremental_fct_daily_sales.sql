-- EXAMPLE, NOT PART OF THE BUILD (dbt does not read the examples/ folder).
-- Incremental model using MERGE. First build worked; later runs need BigQuery billing, because the
-- free sandbox blocks MERGE. To use: copy into models/marts/core/ on a billing-enabled project.
-- One row per day: items sold and earned/pending revenue, by the day the item was ordered.
-- INCREMENTAL: after the first full build, each run reprocesses only the most recent days
-- (incremental_lookback_days) and merges them into the existing table by sales_date.
{{
    config(
        materialized='incremental',
        unique_key='sales_date',
        incremental_strategy='merge'
    )
}}

with order_items as (

    select * from {{ ref('stg_thelook__order_items') }}

    {% if is_incremental() %}
    -- runs only on later builds: skip days we have already settled
    where date(item_created_at) >= date_sub(
        (select max(sales_date) from {{ this }}),
        interval {{ var('incremental_lookback_days') }} day
    )
    {% endif %}

),

status_groups as (

    select * from {{ ref('item_status_groups') }}

),

joined as (

    select
        date(order_items.item_created_at) as sales_date,
        order_items.sale_price,
        status_groups.revenue_group

    from order_items
    left join status_groups
        on order_items.item_status = status_groups.item_status

),

final as (

    select
        sales_date,
        count(*) as item_count,
        sum(case when revenue_group = 'earned'
            then sale_price else 0 end) as earned_revenue,
        sum(case when revenue_group = 'pending'
            then sale_price else 0 end) as pending_revenue

    from joined
    group by sales_date

)

select * from final
