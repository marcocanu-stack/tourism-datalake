-- Movimento clienti mensile, provincia di Roma (SDMX DF_DCSC_TUR_3). Tutti gli snapshot.
-- Pulizia: solo freq = 'M'; obs_status '-' → 0; '(*)' resta nullo.
select
    dataflow                                   as source_dataflow,
    freq                                       as frequency,
    ref_area                                   as territory_sdmx_code,
    data_type                                  as measure_code,
    adjustment                                 as adjustment_code,
    type_accommodation                         as accommodation_code,
    econ_activity_nace_2007                    as nace_activity_code,
    country_res_guests                         as market_code,
    locality_type                              as locality_type_code,
    urbaniz_degree                             as urbanization_degree_code,
    coastal_area                               as coastal_area_code,
    size_by_number_rooms                       as size_by_rooms_code,
    time_period,
    cast(year as integer)                      as year,
    cast(month as integer)                     as month,
    case when obs_status = '-' then 0 else cast(obs_value as bigint) end as obs_value,
    obs_status,
    fonte,
    cast(snapshot_date as date)                as snapshot_date
from {{ source('istat', 'movimento_clienti_mensile') }}
where freq = 'M'
