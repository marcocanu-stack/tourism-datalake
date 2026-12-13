-- Passeggeri: la somma dei 12 mesi deve essere uguale al dato annuale (anni completi).
with monthly as (
    select capital, year, sum(passengers) as passengers_from_months
    from {{ ref('mart_capitals_air_passengers') }}
    where period_type = 'mese'
    group by capital, year
    having count(*) = 12
)
select m.*, a.passengers as annual_passengers
from monthly m
join {{ ref('mart_capitals_air_passengers') }} a
  on a.capital = m.capital and a.year = m.year and a.period_type = 'anno'
where m.passengers_from_months <> a.passengers
