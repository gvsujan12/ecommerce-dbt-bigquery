with source as (

    select * from {{ source('thelook', 'products') }}

),

renamed as (

    select
        id as product_id,
        name as product_name,
        category as product_category,
        brand,
        department,
        cost as product_cost,
        retail_price

    from source

)

select * from renamed
