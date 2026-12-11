-- Sezione 1 (situazione anno in corso) e 3a (presenze mensili, confronto triennio).
-- Grana: territorio × anno × mese × residenza (totale/italiani/stranieri) × comparto (totale/alberghiero/extra-alberghiero).
-- Provincia: SDMX mensile dal 2008 (totale = italiani + stranieri). Comune: file comunale, solo totale × totale dal 2022.
-- L'ultimo anno disponibile per Roma è quello dei dati Istat territoriali (oggi il 2025): i mensili provvisori
-- dell'anno in corso Istat li pubblica solo per l'Italia, non per regione/provincia/comune.

with base as (
    select
        i.territory_code, i.territory_level, i.year, i.month, i.period_key,
        mk.residenza as residence_group,
        tp.macro     as accommodation_macro,
        i.*  exclude (territory_code, territory_level, year, month, period_key)
    from {{ ref('int_istat__movimento') }} i
    join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    join {{ ref('tipologie_ricettive') }} tp on tp.codice_tipologia = i.accommodation_code
    where i.dataset in ('sdmx_mensile', 'comunale_mensile')
),

monthly as (
    select
        territory_code, territory_level, year, month, period_key, residence_group, accommodation_macro,
        cast(sum(obs_value) filter (where measure = 'presenze') as bigint) as nights,
        cast(sum(obs_value) filter (where measure = 'arrivi') as bigint)   as arrivals,
        bool_or(is_series_break)                           as is_series_break,
        string_agg(distinct series_break_reason, '; ')     as series_break_reason,
        bool_or(is_imputed)                                as is_imputed,
        bool_or(is_repeated_value)                         as is_repeated_value,
        bool_or(is_provisional)                            as is_provisional,
        max(istat_flag)                                    as istat_flag,
        max(dataset)                                       as dataset,
        max(fonte)                                         as fonte,
        max(snapshot_date)                                 as snapshot_date
    from base
    group by all
),

with_prev as (
    select
        c.*,
        p.nights     as nights_prev_year,
        p.arrivals   as arrivals_prev_year,
        p.is_imputed as prev_is_imputed,
        max(c.year) over (partition by c.territory_code) as last_year
    from monthly c
    left join monthly p
      on  p.territory_code = c.territory_code
      and p.year = c.year - 1
      and p.month = c.month
      and p.residence_group = c.residence_group
      and p.accommodation_macro = c.accommodation_macro
)

select
    territory_code,
    territory_level,
    year,
    month,
    period_key,
    residence_group,
    accommodation_macro,
    nights,
    nights_prev_year,
    -- variazione tendenziale = valore mese / stesso mese anno precedente − 1
    case when nights_prev_year > 0 then nights::double / nights_prev_year - 1 end     as nights_yoy_change,
    arrivals,
    arrivals_prev_year,
    case when arrivals_prev_year > 0 then arrivals::double / arrivals_prev_year - 1 end as arrivals_yoy_change,
    case when arrivals > 0 then nights::double / arrivals end                           as average_stay,
    year = last_year                                                                    as is_last_available_year,
    year = last_year - 1                                                                as is_year_before_last_available,
    is_series_break,
    series_break_reason,
    is_imputed,
    is_imputed or coalesce(prev_is_imputed, false)                                      as is_change_imputed,
    is_repeated_value,
    is_provisional,
    istat_flag,
    dataset,
    fonte,
    snapshot_date
from with_prev
