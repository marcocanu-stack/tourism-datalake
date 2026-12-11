-- Il totale mensile provinciale ricalcolato (IT + WRL_X_ITA) deve coincidere con il WORLD pubblicato
-- dall'SDMX quando esiste (dal 2016-01). Restituisce le differenze.
with published as (
    select year, month, accommodation_code, measure_code, obs_value
    from {{ ref('stg_istat__movimento_clienti_mensile') }}
    where market_code = 'WORLD'
      and snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_mensile') }})
),
derived as (
    select year, month, accommodation_code,
           case measure when 'arrivi' then 'AR' else 'NI' end as measure_code, obs_value
    from {{ ref('int_istat__movimento') }}
    where dataset = 'sdmx_mensile' and market_code = 'WORLD'
)
select p.*, d.obs_value as derived_value
from published p
left join derived d using (year, month, accommodation_code, measure_code)
where d.obs_value is distinct from p.obs_value
