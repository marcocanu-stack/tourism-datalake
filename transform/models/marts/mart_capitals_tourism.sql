-- Altro 3: confronto di Roma con le capitali europee (Eurostat, esercizi ricettivi I551-I553).
-- Grana: capitale × livello territoriale (citta, nuts3, nuts2, paese) × anno.
-- Arrivi e permanenza media solo dove Eurostat pubblica gli arrivi (NUTS2 e paese: tour_occ_arn3/arnc non esistono).
-- Numeri indice: base {{ var('index_base_year') }} se la serie ha quell'anno (NUTS2, paese, dal 2008); altrimenti
-- (città e NUTS3, serie dal 2020) base {{ var('capitals_fallback_index_base_year') }}, primo anno pienamente
-- post-pandemia. Nessun dato inventato o raccordato con altri livelli/fonti. Le basi differiscono per livello:
-- non sovrapporre linee di livelli diversi, salvo la serie di confronto preferita (is_preferred_comparison).

{% set base_year = var('index_base_year') %}
{% set fallback = var('capitals_fallback_index_base_year') %}

with base as (
    select * from {{ ref('int_eurostat__capitals') }}
    where ambito = 'presenze' and level in ('citta', 'nuts3', 'nuts2', 'paese')
      and accommodation_code = 'I551-I553' and period_type = 'anno'
),

pivoted as (
    select
        capital, country_code, level, year,
        max(territory_codes) filter (where measure = 'presenze' and residence = 'totale')              as territory_codes,
        any_value(territory_description)                                                             as territory_description,
        bool_and(equivalent_to_city)                                                                 as equivalent_to_city,
        bool_and(is_preferred_comparison)                                                            as is_preferred_comparison,
        max(comparison_note)                                                                         as comparison_note,
        bool_or(is_excluded_from_comparison)                                                         as is_excluded_from_comparison,
        max(obs_value) filter (where measure = 'presenze' and residence = 'totale')                  as nights,
        max(obs_value) filter (where measure = 'presenze' and residence = 'residenti')               as domestic_nights,
        max(obs_value) filter (where measure = 'presenze' and residence = 'non_residenti')           as foreign_nights,
        max(obs_value) filter (where measure = 'arrivi' and residence = 'totale')                    as arrivals,
        max(obs_value) filter (where measure = 'arrivi' and residence = 'non_residenti')             as foreign_arrivals,
        coalesce(bool_or(is_derived), false)                                                         as is_derived,
        bool_or(is_series_break)                                                                     as is_series_break,
        string_agg(distinct series_break_reason, '; ')                                               as series_break_reason,
        string_agg(distinct series_note, '; ')                                                       as series_note,
        bool_or(is_imputed) filter (where measure = 'presenze' and residence = 'totale')            as is_imputed,
        bool_or(is_repeated_value) filter (where measure = 'presenze' and residence = 'totale')     as is_repeated_value,
        bool_or(is_quality_issue)                                                                    as is_quality_issue,
        string_agg(distinct quality_note, '; ')                                                      as quality_note,
        bool_or(is_estimated)                                                                        as is_estimated,
        bool_or(is_provisional)                                                                      as is_provisional,
        string_agg(distinct dataset, ', ' order by dataset)                                          as datasets,
        max(fonte)                                                                                   as fonte,
        max(snapshot_date)                                                                           as snapshot_date
    from base
    group by capital, country_code, level, year
),

with_base_year as (
    select *,
        case when max(case when year = {{ base_year }} and nights is not null then 1 end)
                  over (partition by capital, level) = 1
             then {{ base_year }} else {{ fallback }} end as index_base_year
    from pivoted
),

with_base as (
    select *,
        max(case when year = index_base_year then nights end)   over s as nights_base,
        max(case when year = index_base_year then arrivals end) over s as arrivals_base,
        lag(nights)   over w as nights_prev_year,
        lag(arrivals) over w as arrivals_prev_year,
        lag(year)     over w as prev_year
    from with_base_year
    window s as (partition by capital, level),
           w as (partition by capital, level order by year)
),

index_breaks as (
    select a.capital, a.level, a.year,
           string_agg(distinct b.year || ': ' || b.series_break_reason, '; ') as index_break_reason
    from with_base_year a
    join with_base_year b
      on b.capital = a.capital and b.level = a.level and b.is_series_break
     and b.year >  least(a.year, a.index_base_year)
     and b.year <= greatest(a.year, a.index_base_year)
    group by all
)

select
    b.capital,
    b.country_code,
    b.level,
    b.year,
    b.territory_codes,
    b.territory_description,
    b.equivalent_to_city,
    b.is_preferred_comparison,
    b.comparison_note,
    b.is_excluded_from_comparison,
    b.nights,
    b.domestic_nights,
    b.foreign_nights,
    -- quota straniera = presenze non residenti / presenze totali
    case when b.nights > 0 then b.foreign_nights::double / b.nights end                         as foreign_share,
    b.arrivals,
    b.foreign_arrivals,
    -- permanenza media = presenze / arrivi (solo NUTS2 e paese)
    case when b.arrivals > 0 then b.nights::double / b.arrivals end                              as average_stay,
    case when b.prev_year = b.year - 1 and b.nights_prev_year > 0
         then b.nights::double / b.nights_prev_year - 1 end                                      as nights_yoy_change,
    case when b.prev_year = b.year - 1 and b.arrivals_prev_year > 0
         then b.arrivals::double / b.arrivals_prev_year - 1 end                                  as arrivals_yoy_change,
    b.index_base_year,
    case when b.nights_base > 0 then b.nights::double / b.nights_base * 100 end                  as nights_index,
    case when b.arrivals_base > 0 then b.arrivals::double / b.arrivals_base * 100 end            as arrivals_index,
    ib.year is not null                                                                          as index_crosses_break,
    ib.index_break_reason,
    b.is_derived,
    b.is_series_break,
    b.series_break_reason,
    b.series_note,
    coalesce(b.is_imputed, false)                                                                as is_imputed,
    coalesce(b.is_repeated_value, false)                                                         as is_repeated_value,
    b.is_quality_issue,
    b.quality_note,
    b.is_estimated,
    b.is_provisional,
    b.datasets,
    b.fonte,
    b.snapshot_date
from with_base b
left join index_breaks ib on ib.capital = b.capital and ib.level = b.level and ib.year = b.year
