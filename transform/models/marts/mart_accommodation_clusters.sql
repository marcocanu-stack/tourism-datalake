-- Sezione 4a: dove dormono i turisti – presenze per cluster ricettivo, crescita cumulata, contributo dei cluster.
-- Grana: anno × residenza (totale/italiani/stranieri) × cluster. Solo provincia di Roma (SDMX annuale, dal 2008):
-- a livello comunale Istat non pubblica le tipologie di dettaglio (solo alberghiero/extra-alberghiero).
-- Cluster = somma delle tipologie foglia (seed cluster_ricettivi); la somma dei cluster è il totale ALL.

{% set base_year = var('index_base_year') %}

with base as (
    select
        i.territory_code, i.territory_level, i.year,
        mk.residenza as residence_group,
        cr.cluster, cr.macro as accommodation_macro,
        i.measure, i.obs_value, i.is_series_break, i.series_break_reason, i.is_imputed, i.is_repeated_value,
        i.is_provisional, i.dataset, i.fonte, i.snapshot_date
    from {{ ref('int_istat__movimento') }} i
    join {{ ref('cluster_ricettivi') }} cr on cr.codice_tipologia = i.accommodation_code
    join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    where i.dataset = 'sdmx_annuale'
      and i.market_code in ('WORLD', 'IT', 'WRL_X_ITA')
),

clusters as (
    select
        territory_code, territory_level, year, residence_group, cluster,
        any_value(accommodation_macro)                                 as accommodation_macro,
        coalesce(cast(sum(obs_value) filter (where measure = 'presenze') as bigint), 0) as nights,
        coalesce(cast(sum(obs_value) filter (where measure = 'arrivi') as bigint), 0)   as arrivals,
        bool_or(is_series_break)                                       as is_series_break,
        string_agg(distinct series_break_reason, '; ')                 as series_break_reason,
        bool_or(is_imputed)                                            as is_imputed,
        bool_or(is_repeated_value)                                     as is_repeated_value,
        bool_or(is_provisional)                                        as is_provisional,
        max(dataset) as dataset, max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from base
    group by territory_code, territory_level, year, residence_group, cluster
),

-- rotture di serie del cluster tra l'anno base e l'anno della riga (esclusa la base)
index_breaks as (
    select a.territory_code, a.residence_group, a.cluster, a.year,
           string_agg(distinct b.year || ': ' || b.series_break_reason, '; ') as index_break_reason
    from clusters a
    join clusters b
      on  b.territory_code = a.territory_code
      and b.residence_group = a.residence_group
      and b.cluster = a.cluster
      and b.is_series_break
      and b.year >  least(a.year, {{ base_year }})
      and b.year <= greatest(a.year, {{ base_year }})
    group by all
),

enriched as (
    select
        c.*,
        cast(sum(nights) over y as bigint)                   as total_nights,
        bool_or(is_series_break) over y                      as is_total_series_break,
        lag(nights)     over w                               as nights_prev_year,
        lag(year)       over w                               as prev_year,
        lag(is_imputed) over w                               as prev_is_imputed,
        max(nights) filter (where year = {{ base_year }}) over (partition by territory_code, residence_group, cluster) as nights_base
    from clusters c
    window
        y as (partition by territory_code, residence_group, year),
        w as (partition by territory_code, residence_group, cluster order by year)
),

with_prev_total as (
    select
        e.*,
        -- totale dell'anno precedente (stessa residenza), solo se l'anno precedente esiste
        case when prev_year = year - 1
             then lag(total_nights) over (partition by territory_code, residence_group, cluster order by year) end
                                                                                    as total_nights_prev_year
    from enriched e
)

select
    e.territory_code,
    e.territory_level,
    e.year,
    e.residence_group,
    e.cluster,
    e.accommodation_macro,
    e.nights,
    e.arrivals,
    case when e.arrivals > 0 then e.nights::double / e.arrivals end                    as average_stay,
    e.total_nights,
    case when e.total_nights > 0 then e.nights::double / e.total_nights end             as cluster_share,
    -- crescita cumulata: numero indice base {{ base_year }} = 100
    {{ base_year }}                                                                      as index_base_year,
    case when e.nights_base > 0 then e.nights::double / e.nights_base * 100 end         as nights_index,
    ib.year is not null                                                                  as index_crosses_break,
    ib.index_break_reason,
    case when e.prev_year = e.year - 1 then e.nights_prev_year end                       as nights_prev_year,
    e.total_nights_prev_year,
    case when e.prev_year = e.year - 1 and e.nights_prev_year > 0
         then e.nights::double / e.nights_prev_year - 1 end                              as cluster_growth_rate,
    case when e.total_nights_prev_year > 0
         then e.total_nights::double / e.total_nights_prev_year - 1 end                  as total_growth_rate,
    -- contributo del cluster = Δpresenze_cluster / presenze_totali(t−1)
    case when e.total_nights_prev_year > 0 and e.prev_year = e.year - 1
         then (e.nights - e.nights_prev_year)::double / e.total_nights_prev_year end     as growth_contribution,
    e.is_series_break,
    e.series_break_reason,
    e.is_total_series_break,
    e.is_imputed,
    e.is_imputed or (e.prev_year = e.year - 1 and coalesce(e.prev_is_imputed, false))   as is_change_imputed,
    e.is_repeated_value,
    e.is_provisional,
    e.dataset,
    e.fonte,
    e.snapshot_date
from with_prev_total e
left join index_breaks ib
  on ib.territory_code = e.territory_code and ib.residence_group = e.residence_group
 and ib.cluster = e.cluster and ib.year = e.year
