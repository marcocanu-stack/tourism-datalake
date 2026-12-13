-- Riconciliazione Eurostat con i totali di controllo (verificati anche contro Istat).
with expected (dataset_check, capital, level, year, expected_value) as (
    values
        ('nights', 'Roma', 'nuts3', 2024, 47220329),
        ('nights', 'Roma', 'nuts3', 2025, 56002908),
        ('domestic', 'Roma', 'nuts3', 2024, 13345736),
        ('foreign', 'Roma', 'nuts3', 2024, 33874593),
        ('nights', 'Roma', 'citta', 2024, 42705319),
        ('nights', 'Roma', 'citta', 2025, 50383357)
),
actual as (
    select capital, level, year, 'nights' as dataset_check, nights as value from {{ ref('mart_capitals_tourism') }}
    union all
    select capital, level, year, 'domestic', domestic_nights from {{ ref('mart_capitals_tourism') }}
    union all
    select capital, level, year, 'foreign', foreign_nights from {{ ref('mart_capitals_tourism') }}
)
select e.*, a.value
from expected e
left join actual a using (dataset_check, capital, level, year)
where a.value is distinct from e.expected_value
