-- Fact table: one row per item, with product details for revenue analysis.
with order_items as (

    select * from {{ ref('stg_thelook__order_items') }}

),

products as (

    select * from {{ ref('stg_thelook__products') }}

),

final as (

    select
        order_items.order_item_id,
        order_items.order_id,
        order_items.user_id,
        order_items.product_id,
        products.product_name,
        products.product_category,
        products.brand,
        order_items.item_status,
        order_items.item_created_at,
        order_items.sale_price,
        products.product_cost,
        order_items.sale_price - products.product_cost as item_margin

    from order_items
    left join products
        on order_items.product_id = products.product_id

)

select * from final
