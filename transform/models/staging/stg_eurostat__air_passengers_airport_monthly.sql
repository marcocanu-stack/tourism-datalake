-- Eurostat air_passengers_airport_monthly: passeggeri mensili per aeroporto. Tutti gli snapshot; solo rinomina e tipizzazione.
select
    dataflow                         as source_dataflow,
    last_update,
    freq                             as frequency,
    unit                             as unit_code,
    tra_meas                         as measure_code,
    rep_airp                         as airport_code,
    schedule                         as schedule_code,
    tra_cov                          as coverage_code,
    time_period,
    cast(year as integer)            as year,
    cast(month as integer)           as month,
    cast(obs_value as bigint)        as obs_value,
    obs_flag,
    conf_status,
    fonte,
    cast(snapshot_date as date)      as snapshot_date
from {{ source('eurostat', 'air_passengers_airport_monthly') }}
