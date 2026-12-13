-- Eurostat short_stay_platforms_nuts3_annual: piattaforme per NUTS3, paese e UE27. Tutti gli snapshot; solo rinomina e tipizzazione.
select
    dataflow                         as source_dataflow,
    last_update,
    freq                             as frequency,
    indic_to                         as indicator_code,
    c_resid                          as residence_code,
    unit                             as unit_code,
    geo                                 as geo_code,
    time_period,
    cast(year as integer)            as year,
    cast(month as integer)           as month,
    cast(obs_value as bigint)        as obs_value,
    obs_flag,
    conf_status,
    fonte,
    cast(snapshot_date as date)      as snapshot_date
from {{ source('eurostat', 'short_stay_platforms_nuts3_annual') }}
