with source as (

    select * from {{ source('thelook', 'order_items') }}

),

renamed as (

    select
        id as order_item_id,
        order_id,
        user_id,
        product_id,
        status as item_status,
        sale_price,
        created_at as item_created_at

    from source

)

select * from renamed
