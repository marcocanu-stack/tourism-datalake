-- Altro 2/3: notti in alloggi prenotati su piattaforme (statistiche sperimentali Eurostat tour_ce_*: Airbnb, Booking,
-- Expedia Group e, fino al 2024, Tripadvisor) per capitale × livello (citta, nuts3, nuts2, paese) × anno, e rapporto
-- con le presenze negli esercizi ricettivi (tour_occ_*) della stessa area e anno.
-- Le piattaforme coprono solo alloggi di tipo NACE 55.2 (non alberghi né campeggi) e in parte sono già conteggiate
-- in tour_occ (sovrapposizione con i registri nazionali, metadati ESMS tour_ce): i rapporti servono al confronto,
-- NON sono quote e le due grandezze non vanno mai sommate.
-- Il rapporto è calcolato solo se l'area coincide (area_id: PT170 = PT1A0 + PT1B0 per Lisbona).
-- NUTS2 annuale: dal file mensile tour_ce_omn12 (month_code TOTAL). Città e NUTS3 hanno presenze solo dal 2020 e solo
-- I551-I553 (I552 esiste solo per NUTS2 e paese).

{% set base_year = var('index_base_year') %}

with plat as (
    select * from {{ ref('int_eurostat__capitals') }}
    where ambito = 'piattaforme' and period_type = 'anno'
      and (
            (dataset in ('short_stay_platforms_nuts3_annual', 'short_stay_platforms_city_annual')
             and level in ('citta', 'nuts3', 'paese'))
         or (dataset = 'short_stay_platforms_nuts2_monthly' and level = 'nuts2')
      )
),

plat_pivot as (
    select
        capital, country_code, level, year,
        max(territory_codes) filter (where measure = 'notti_piattaforme' and residence = 'totale')        as territory_codes,
        max(area_id) filter (where measure = 'notti_piattaforme' and residence = 'totale')               as area_id,
        any_value(territory_description)                                                                as territory_description,
        bool_and(equivalent_to_city)                                                                    as equivalent_to_city,
        bool_and(is_preferred_comparison)                                                               as is_preferred_comparison,
        max(comparison_note)                                                                            as comparison_note,
        max(obs_value) filter (where measure = 'notti_piattaforme' and residence = 'totale')            as platform_nights,
        max(obs_value) filter (where measure = 'notti_piattaforme' and residence = 'non_residenti')     as platform_foreign_nights,
        max(obs_value) filter (where measure = 'soggiorni_piattaforme' and residence = 'totale')        as platform_stays,
        max(obs_value) filter (where measure = 'notti_affittate_piattaforme' and residence = 'totale')  as platform_nights_rented,
        bool_or(is_series_break)                       as is_series_break,
        string_agg(distinct series_break_reason, '; ') as series_break_reason,
        bool_or(is_coverage_change)                    as is_coverage_change,
        string_agg(distinct series_note, '; ')         as series_note,
        bool_or(is_quality_issue)                      as is_quality_issue,
        string_agg(distinct quality_note, '; ')        as quality_note,
        bool_or(is_provisional)                        as is_provisional,
        max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from plat
    group by capital, country_code, level, year
),

accommodation as (
    select capital, level, year,
           max(area_id) filter (where accommodation_code = 'I551-I553')                 as accommodation_area_id,
           max(territory_codes) filter (where accommodation_code = 'I551-I553')         as accommodation_territory_codes,
           max(obs_value) filter (where accommodation_code = 'I551-I553')               as accommodation_nights,
           max(obs_value) filter (where accommodation_code = 'I552')                    as accommodation_nights_i552,
           bool_or(is_series_break) filter (where accommodation_code = 'I551-I553')     as accommodation_series_break,
           string_agg(distinct series_break_reason, '; ') filter (where accommodation_code = 'I551-I553') as accommodation_break_reason,
           bool_or(is_quality_issue)                                                    as accommodation_quality_issue,
           string_agg(distinct quality_note, '; ')                                      as accommodation_quality_note,
           bool_or(is_excluded_from_comparison)                                         as accommodation_excluded,
           max(snapshot_date)                                                           as accommodation_snapshot_date
    from {{ ref('int_eurostat__capitals') }}
    where ambito = 'presenze' and period_type = 'anno' and measure = 'presenze' and residence = 'totale'
      and accommodation_code in ('I551-I553', 'I552') and level in ('citta', 'nuts3', 'nuts2', 'paese')
    group by capital, level, year
),

joined as (
    select p.*, a.* exclude (capital, level, year),
           coalesce(p.area_id = a.accommodation_area_id, false) as is_same_territory,
           lag(p.platform_nights) over w as platform_nights_prev_year,
           lag(p.year) over w            as prev_year,
           max(case when p.year = {{ base_year }} then p.platform_nights end) over (partition by p.capital, p.level) as platform_nights_base
    from plat_pivot p
    left join accommodation a on a.capital = p.capital and a.level = p.level and a.year = p.year
    window w as (partition by p.capital, p.level order by p.year)
),

index_breaks as (
    select a.capital, a.level, a.year,
           string_agg(distinct b.year || ': ' || b.series_break_reason, '; ') as index_break_reason
    from plat_pivot a
    join plat_pivot b
      on b.capital = a.capital and b.level = a.level and b.is_series_break
     and b.year >  least(a.year, {{ base_year }})
     and b.year <= greatest(a.year, {{ base_year }})
    group by all
)

select
    j.capital,
    j.country_code,
    j.level,
    j.year,
    j.territory_codes,
    j.area_id,
    j.territory_description,
    j.equivalent_to_city,
    j.is_preferred_comparison,
    j.comparison_note,
    coalesce(j.accommodation_excluded, false)                                                      as is_excluded_from_comparison,
    j.platform_nights,
    j.platform_foreign_nights,
    case when j.platform_nights > 0 then j.platform_foreign_nights::double / j.platform_nights end    as platform_foreign_share,
    j.platform_stays,
    j.platform_nights_rented,
    j.accommodation_nights,
    j.accommodation_nights_i552,
    j.accommodation_territory_codes,
    j.is_same_territory,
    -- rapporto (non quota) notti su piattaforme / presenze negli esercizi ricettivi I551-I553, stessa area e anno
    case when j.is_same_territory and j.accommodation_nights > 0
         then j.platform_nights::double / j.accommodation_nights end                               as platform_to_accommodation_ratio,
    -- rapporto (non quota) notti su piattaforme / presenze negli alloggi per brevi soggiorni I552 (solo NUTS2 e paese)
    case when j.is_same_territory and j.accommodation_nights_i552 > 0
         then j.platform_nights::double / j.accommodation_nights_i552 end                          as platform_to_i552_ratio,
    case when j.prev_year = j.year - 1 and j.platform_nights_prev_year > 0
         then j.platform_nights::double / j.platform_nights_prev_year - 1 end                      as platform_nights_yoy_change,
    {{ base_year }}                                                                                 as index_base_year,
    case when j.platform_nights_base > 0 then j.platform_nights::double / j.platform_nights_base * 100 end as platform_nights_index,
    ib.year is not null                                                                             as index_crosses_break,
    ib.index_break_reason,
    j.is_series_break,
    j.series_break_reason,
    -- rotture delle presenze (denominatore del rapporto): es. CIN 2025 per Roma e Italia
    coalesce(j.accommodation_series_break, false)                                                  as is_accommodation_series_break,
    j.accommodation_break_reason,
    j.is_coverage_change,
    j.series_note,
    j.is_quality_issue or coalesce(j.accommodation_quality_issue, false)                           as is_quality_issue,
    nullif(concat_ws('; ', j.quality_note,
        case when j.accommodation_quality_issue then 'Presenze: ' || j.accommodation_quality_note end), '') as quality_note,
    j.is_provisional,
    j.fonte,
    greatest(j.snapshot_date, j.accommodation_snapshot_date)                                       as snapshot_date
from joined j
left join index_breaks ib on ib.capital = j.capital and ib.level = j.level and ib.year = j.year
