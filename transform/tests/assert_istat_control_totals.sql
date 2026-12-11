-- Riconciliazione con i totali di controllo Istat (presenze), verificati a mano sulla fonte.
-- Restituisce le righe in cui il valore del mart è diverso dall'atteso (o manca).
with expected (territory_code, year, market_code, expected_nights) as (
    values
        ('058091', 2024, 'WORLD',     42705319),
        ('058091', 2024, 'IT',        11405303),
        ('058091', 2024, 'WRL_X_ITA', 31300016),
        ('058091', 2025, 'WORLD',     50383357),
        ('058',    2024, 'WORLD',     47220329),
        ('058',    2024, 'IT',        13345736),
        ('058',    2024, 'WRL_X_ITA', 33874593),
        ('058',    2025, 'WORLD',     56002908),
        ('058',    2024, 'US',         7590281)
)
select e.*, m.nights as actual_nights
from expected e
left join {{ ref('mart_annual_volumes') }} m
  on m.territory_code = e.territory_code and m.year = e.year and m.market_code = e.market_code
where m.nights is distinct from e.expected_nights
