-- Riconciliazione del file provinciale per provenienza (sezione 4b) con i totali di controllo 2024 (presenze).
with expected (market_code, expected_nights) as (
    values ('WORLD', 47220329), ('IT', 13345736), ('WRL_X_ITA', 33874593), ('US', 7590281)
),
actual as (
    select market_code, any_value(market_total_nights) as market_total_nights, sum(nights) as sum_groups
    from {{ ref('mart_cluster_market_specialization') }}
    where year = 2024
    group by market_code
)
select e.*, a.market_total_nights, a.sum_groups
from expected e
left join actual a using (market_code)
where a.market_total_nights is distinct from e.expected_nights
   or a.sum_groups is distinct from e.expected_nights
