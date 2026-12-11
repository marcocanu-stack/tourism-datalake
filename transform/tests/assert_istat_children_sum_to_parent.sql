-- Dove mercati.somma_figli_valida = true, la somma dei figli deve dare esattamente il padre (presenze, ALL).
-- IT = somma delle regioni è verificabile solo dal 2019 (file provinciale per provenienza).
with v as (select * from {{ ref('mart_annual_volumes') }}),
children as (
    select c.territory_code, c.year, c.parent_market_code as market_code, sum(c.nights) as children_nights
    from v c
    group by all
)
select p.territory_code, p.year, p.market_code, p.nights, ch.children_nights
from v p
join children ch using (territory_code, year, market_code)
where p.children_sum_to_total
  and ch.children_nights is distinct from p.nights
