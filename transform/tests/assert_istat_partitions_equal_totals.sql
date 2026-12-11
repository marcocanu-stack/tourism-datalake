-- Le partizioni usate per contributi, cluster e HHI devono ricostruire esattamente il totale annuale:
--   mercati (Italia + paesi + gruppi residui) = WORLD; cluster = WORLD / IT / WRL_X_ITA.
with totals as (
    select territory_code, year, market_code, nights
    from {{ ref('mart_annual_volumes') }}
    where market_code in ('WORLD', 'IT', 'WRL_X_ITA')
),
partition_checks as (
    select 'contributi_' || breakdown as check_name, territory_code, year, 'WORLD' as market_code,
           any_value(total_nights) as partition_nights
    from {{ ref('mart_market_growth_contribution') }}
    group by all
    union all
    select 'cluster', territory_code, year,
           case residence_group when 'totale' then 'WORLD' when 'italiani' then 'IT' else 'WRL_X_ITA' end,
           sum(nights)
    from {{ ref('mart_accommodation_clusters') }}
    group by all
    union all
    select 'hhi_' || dimension, territory_code, year,
           case when dimension = 'mercati_esteri' then 'WRL_X_ITA' else 'WORLD' end,
           total_nights
    from {{ ref('mart_concentration_hhi') }}
)
select p.*, t.nights as total_nights
from partition_checks p
left join totals t using (territory_code, year, market_code)
where p.partition_nights is distinct from t.nights
