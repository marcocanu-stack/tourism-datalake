-- Sezioni 3a/3b: arrivi, presenze, permanenza media e numeri indice annuali.
-- Grana: territorio × anno × mercato.
-- Comune (dal 2014): solo totale / italiani / stranieri (file comunale).
-- Provincia (dal 2008): tutti i mercati SDMX (aggregati, paesi, gruppi residui); in più, dal 2019, le regioni
-- italiane di residenza e l'Ucraina dal file provinciale per provenienza (livelli *_dettaglio, senza codice SDMX).

{% set base_year = var('index_base_year') %}

with base as (
    select i.*
    from {{ ref('int_istat__movimento') }} i
    join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    where i.accommodation_code = 'ALL'
      and (
            i.dataset in ('comunale_annuale', 'sdmx_annuale')
         or (i.dataset = 'provinciale_paese_tipologia' and mk.codice_sdmx is null)
      )
),

annual as (
    select
        territory_code, territory_level, year, market_code,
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

-- rotture di serie tra l'anno base e l'anno della riga (esclusa la base): rendono l'indice non confrontabile
index_breaks as (
    select a.territory_code, a.market_code, a.year,
           string_agg(distinct b.year || ': ' || b.series_break_reason, '; ') as index_break_reason
    from annual a
    join annual b
      on  b.territory_code = a.territory_code
      and b.market_code = a.market_code
      and b.is_series_break
      and b.year >  least(a.year, {{ base_year }})
      and b.year <= greatest(a.year, {{ base_year }})
    group by all
),

with_base as (
    select
        a.*,
        case when arrivals > 0 then nights::double / arrivals end as average_stay,
        lag(nights)     over w as nights_prev_year,
        lag(arrivals)   over w as arrivals_prev_year,
        lag(year)       over w as prev_year,
        lag(is_imputed) over w as prev_is_imputed,
        max(nights)   filter (where year = {{ base_year }}) over (partition by territory_code, market_code) as nights_base,
        max(arrivals) filter (where year = {{ base_year }}) over (partition by territory_code, market_code) as arrivals_base
    from annual a
    window w as (partition by territory_code, market_code order by year)
)

select
    b.territory_code,
    b.territory_level,
    b.year,
    b.market_code,
    mk.nome               as market_name,
    mk.livello            as market_level,
    mk.residenza          as residence_group,
    mk.macro_area,
    mk.codice_padre       as parent_market_code,
    mk.is_partizione      as is_partition,
    mk.somma_figli_valida as children_sum_to_total,
    b.arrivals,
    b.nights,
    -- permanenza media = presenze / arrivi
    b.average_stay,
    case when b.prev_year = b.year - 1 and b.nights_prev_year > 0
         then b.nights::double / b.nights_prev_year - 1 end                       as nights_yoy_change,
    case when b.prev_year = b.year - 1 and b.arrivals_prev_year > 0
         then b.arrivals::double / b.arrivals_prev_year - 1 end                   as arrivals_yoy_change,
    -- numero indice = valore / valore anno base × 100
    {{ base_year }}                                                               as index_base_year,
    case when b.nights_base > 0 then b.nights::double / b.nights_base * 100 end    as nights_index,
    case when b.arrivals_base > 0 then b.arrivals::double / b.arrivals_base * 100 end as arrivals_index,
    case when b.arrivals_base > 0 and b.nights_base > 0 and b.average_stay is not null
         then b.average_stay / (b.nights_base::double / b.arrivals_base) * 100 end as average_stay_index,
    ib.year is not null                                                           as index_crosses_break,
    ib.index_break_reason,
    b.is_series_break,
    b.series_break_reason,
    b.is_imputed,
    b.is_imputed or (b.prev_year = b.year - 1 and coalesce(b.prev_is_imputed, false)) as is_change_imputed,
    b.is_repeated_value,
    b.is_provisional,
    b.istat_flag,
    b.dataset,
    b.fonte,
    b.snapshot_date
from with_base b
join {{ ref('mercati') }} mk on mk.codice_mercato = b.market_code
left join index_breaks ib
  on ib.territory_code = b.territory_code and ib.market_code = b.market_code and ib.year = b.year
