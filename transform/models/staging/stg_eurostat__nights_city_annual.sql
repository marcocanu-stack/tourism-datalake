-- Eurostat nights_city_annual: presenze per città (codice Urban Audit in geo_code). Tutti gli snapshot; solo rinomina e tipizzazione.
select
    dataflow                         as source_dataflow,
    last_update,
    freq                             as frequency,
    c_resid                          as residence_code,
    unit                             as unit_code,
    nace_r2                          as nace_code,
    cities                              as geo_code,
    time_period,
    cast(year as integer)            as year,
    cast(month as integer)           as month,
    cast(obs_value as bigint)        as obs_value,
    obs_flag,
    conf_status,
    fonte,
    cast(snapshot_date as date)      as snapshot_date
from {{ source('eurostat', 'nights_city_annual') }}
