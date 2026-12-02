{{
    config(
        materialized = 'table'
    )
}}

-- ekstrakcja daty z timestampu dla kolumny updated_at
with base as (

    select *,
        cast(date(updated_at) as date) as reference_date
    from {{ source("shop", "customers") }}

),

-- ustalenie ostatniej wersji każdego rekordu dla danego dnia
last_version_per_day as (

    select *
    from base
    qualify row_number() over (
        partition by customer_id, reference_date
        order by updated_at desc, _loaded_at desc
    ) = 1

),

-- dodanie kolumn valid_from i valid_to, typowych dla SCD typu 2
version_bounds as (

    select
        customer_id,
        first_name,
        last_name,
        email,
        city,
        region_id,
        loyalty_tier,
        reference_date,
        reference_date as valid_from,
        date_sub(
            lead(reference_date) over (partition by customer_id order by reference_date),
            interval 1 day
        ) as valid_to
    from last_version_per_day

)

-- dodanie klucza zastępczego (ang. surrogate key) i flagi aktywnej wersji
select
    to_hex(md5(concat(cast(customer_id as string), '|', cast(reference_date as string)))) as customer_sk,
    customer_id,
    first_name,
    last_name,
    email,
    city,
    region_id,
    loyalty_tier,
    valid_from,
    valid_to,
    case when valid_to is null then true else false end as is_active
from version_bounds