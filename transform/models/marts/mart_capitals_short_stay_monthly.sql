-- Piattaforme (Eurostat tour_ce_omn12: Airbnb, Booking, Expedia e Tripadvisor fino al 2024) mensili per capitale × livello (nuts2, paese, ue27) × anno × mese:
-- notti trascorse (totale e non residenti), soggiorni, notti affittate, variazione sullo stesso mese dell'anno prima.
-- Lisbona: PT17 fino al 2023, PT1A + PT1B dal 2024 (stesso territorio: cambio di codice, non rottura).

with base as (
    select * from {{ ref('int_eurostat__capitals') }}
    where dataset = 'short_stay_platforms_nuts2_monthly' and period_type = 'mese'
),

pivoted as (
    select
        capital, country_code, level, year, month, period_key,
        max(territory_codes) filter (where measure = 'notti_piattaforme' and residence = 'totale')        as territory_codes,
        any_value(territory_description)                                                                as territory_description,
        bool_and(equivalent_to_city)                                                                    as equivalent_to_city,
        max(obs_value) filter (where measure = 'notti_piattaforme' and residence = 'totale')            as platform_nights,
        max(obs_value) filter (where measure = 'notti_piattaforme' and residence = 'non_residenti')     as platform_foreign_nights,
        max(obs_value) filter (where measure = 'soggiorni_piattaforme' and residence = 'totale')        as platform_stays,
        max(obs_value) filter (where measure = 'notti_affittate_piattaforme' and residence = 'totale')  as platform_nights_rented,
        bool_or(is_series_break)                       as is_series_break,
        string_agg(distinct series_break_reason, '; ') as series_break_reason,
        string_agg(distinct series_note, '; ')         as series_note,
        bool_or(is_coverage_change)                    as is_coverage_change,
        bool_or(is_quality_issue)                      as is_quality_issue,
        string_agg(distinct quality_note, '; ')        as quality_note,
        bool_or(is_provisional)                        as is_provisional,
        max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from base
    group by capital, country_code, level, year, month, period_key
)

select
    c.capital, c.country_code, c.level, c.year, c.month, c.period_key,
    c.territory_codes, c.territory_description, c.equivalent_to_city,
    c.platform_nights, c.platform_foreign_nights,
    case when c.platform_nights > 0 then c.platform_foreign_nights::double / c.platform_nights end as platform_foreign_share,
    c.platform_stays, c.platform_nights_rented,
    p.platform_nights                                                                            as platform_nights_prev_year,
    -- variazione tendenziale = mese / stesso mese anno precedente − 1
    case when p.platform_nights > 0 then c.platform_nights::double / p.platform_nights - 1 end   as platform_nights_yoy_change,
    c.is_series_break, c.series_break_reason, c.series_note, c.is_coverage_change, c.is_quality_issue, c.quality_note, c.is_provisional,
    c.fonte, c.snapshot_date
from pivoted c
left join pivoted p
  on p.capital = c.capital and p.level = c.level and p.year = c.year - 1 and p.month = c.month
