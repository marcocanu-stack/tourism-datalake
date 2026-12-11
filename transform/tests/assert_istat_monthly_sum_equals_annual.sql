-- La somma dei 12 mesi (totale residenza × totale comparti) deve essere uguale al totale annuale WORLD,
-- per la provincia (SDMX) e per il comune (file comunale), negli anni completi.
with monthly as (
    select territory_code, year, sum(nights) as nights_from_months, count(*) as n_months
    from {{ ref('mart_monthly_nights_yoy') }}
    where residence_group = 'totale' and accommodation_macro = 'totale'
    group by territory_code, year
    having count(*) = 12
)
select m.*, a.nights as annual_nights
from monthly m
join {{ ref('mart_annual_volumes') }} a
  on a.territory_code = m.territory_code and a.year = m.year and a.market_code = 'WORLD'
where m.nights_from_months <> a.nights
