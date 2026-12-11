-- Movimento clienti mensile per comune (ZIP Istat, ultimi 4 anni), filtrato sul comune di Roma. Tutti gli snapshot.
select
    time_period,
    cast(year as integer)                      as year,
    cast(month as integer)                     as month,
    region_code,
    region_name,
    province_code,
    province_name,
    municipality_code,
    municipality_name,
    flag                                       as istat_flag,
    data_type                                  as measure_code,
    type_accommodation                         as accommodation_code,
    country_res_guests                         as market_code,
    case when obs_status = '-' then 0 else cast(obs_value as bigint) end as obs_value,
    obs_status,
    fonte,
    cast(snapshot_date as date)                as snapshot_date
from {{ source('istat', 'movimento_clienti_comunale_mensile') }}
where municipality_code = '{{ var("roma_comune_code") }}'
