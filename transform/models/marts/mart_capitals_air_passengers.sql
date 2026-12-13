-- Sezione 5b / Altro 3: passeggeri aerei (Eurostat avia_paoa) per capitale, sommando gli aeroporti della capitale
-- (seed capitali: Roma FCO + CIA, Parigi CDG + ORY, Berlino Schönefeld/BER + Tegel fino al 2020 + Tempelhof 2008-09).
-- Grana: capitale × periodo (anno, mese). Indice 2019 = 100 (mensile: stesso mese del 2019).
-- Berlino 2020: rottura di serie (BER sostituisce Schönefeld e Tegel); il totale della città resta confrontabile.

{% set base_year = var('index_base_year') %}

with base as (
    select * from {{ ref('int_eurostat__capitals') }}
    where ambito = 'aeroporti'
),

pivoted as (
    select
        capital, country_code, period_type, year, month, period_key,
        max(territory_codes) filter (where measure = 'passeggeri')     as airport_codes,
        max(n_codes) filter (where measure = 'passeggeri')             as n_airports,
        any_value(territory_description)                               as territory_description,
        max(obs_value) filter (where measure = 'passeggeri')           as passengers,
        max(obs_value) filter (where measure = 'passeggeri_arrivi')    as arriving_passengers,
        max(obs_value) filter (where measure = 'passeggeri_partenze')  as departing_passengers,
        bool_or(is_series_break)                       as is_series_break,
        string_agg(distinct series_break_reason, '; ') as series_break_reason,
        string_agg(distinct series_note, '; ')         as series_note,
        bool_or(is_quality_issue)                      as is_quality_issue,
        string_agg(distinct quality_note, '; ')        as quality_note,
        bool_or(is_provisional)                        as is_provisional,
        max(dataset) as dataset, max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from base
    group by capital, country_code, period_type, year, month, period_key
)

select
    c.capital, c.country_code, c.period_type, c.year, c.month, c.period_key,
    c.airport_codes, c.n_airports, c.territory_description,
    c.passengers, c.arriving_passengers, c.departing_passengers,
    p.passengers                                                                        as passengers_prev_year,
    -- variazione annua (mensile: stesso mese dell'anno precedente)
    case when p.passengers > 0 then c.passengers::double / p.passengers - 1 end         as passengers_yoy_change,
    {{ base_year }}                                                                     as index_base_year,
    case when b.passengers > 0 then c.passengers::double / b.passengers * 100 end       as passengers_index,
    c.is_series_break, c.series_break_reason, c.series_note, c.is_quality_issue, c.quality_note, c.is_provisional,
    c.dataset, c.fonte, c.snapshot_date
from pivoted c
left join pivoted p
  on p.capital = c.capital and p.period_type = c.period_type and p.year = c.year - 1
 and p.month is not distinct from c.month
left join pivoted b
  on b.capital = c.capital and b.period_type = c.period_type and b.year = {{ base_year }}
 and b.month is not distinct from c.month
