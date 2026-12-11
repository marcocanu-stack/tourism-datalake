-- Movimento clienti annuale per provincia × paese/regione di residenza × tipologia (ZIP Istat),
-- filtrato sulla provincia di Roma (codice Istat 058). Tutti gli snapshot.
select
    cast(year as integer)                      as year,
    region_code,
    region_name,
    province_code,
    province_name,
    residence_code                             as residence_istat_code,
    residence_name,
    data_type                                  as measure_code,
    type_accommodation                         as accommodation_code,
    case when obs_status = '-' then 0 else cast(obs_value as bigint) end as obs_value,
    obs_status,
    fonte,
    cast(snapshot_date as date)                as snapshot_date
from {{ source('istat', 'movimento_clienti_provinciale_paese_tipologia') }}
where province_code = '{{ var("roma_provincia_code") }}'
