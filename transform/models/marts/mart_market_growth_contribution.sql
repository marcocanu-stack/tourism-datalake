-- Sezione 3c1: mercati che spiegano la crescita delle presenze.
-- Grana: territorio × anno × scomposizione × mercato.
-- Scomposizioni (ognuna è una partizione del totale, senza doppi conteggi):
--   italiani_stranieri: IT + WRL_X_ITA (comune dal 2015, provincia dal 2009)
--   mercati:            IT + paesi esteri + gruppi residui SDMX (mercati.is_partizione; solo provincia)
-- Contributo alla crescita di i = Δpresenze_i / presenze_totali(t−1); la somma dei contributi = variazione totale.
-- I valori assenti (gruppi non ancora diffusi) contano 0 nella somma, e la riga è marcata come rottura di serie.

with base as (
    select
        i.territory_code, i.territory_level, i.year, i.market_code, i.obs_value as nights,
        i.is_series_break, i.series_break_reason, i.is_imputed, i.is_repeated_value, i.is_provisional,
        i.dataset, i.fonte, i.snapshot_date,
        mk.is_partizione
    from {{ ref('int_istat__movimento') }} i
    join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    where i.accommodation_code = 'ALL'
      and i.measure = 'presenze'
      and i.dataset in ('comunale_annuale', 'sdmx_annuale')
),

breakdowns as (
    select 'italiani_stranieri' as breakdown, * from base where market_code in ('IT', 'WRL_X_ITA')
    union all
    select 'mercati', * from base where dataset = 'sdmx_annuale' and is_partizione
),

paired as (
    select
        c.breakdown, c.territory_code, c.territory_level, c.year, c.market_code,
        coalesce(c.nights, 0)  as nights,
        coalesce(p.nights, 0)  as nights_prev_year,
        c.is_series_break,
        c.series_break_reason,
        c.is_imputed,
        c.is_imputed or p.is_imputed as is_change_imputed,
        c.is_repeated_value,
        c.is_provisional,
        c.dataset, c.fonte, greatest(c.snapshot_date, p.snapshot_date) as snapshot_date
    from breakdowns c
    join breakdowns p
      on  p.breakdown = c.breakdown
      and p.territory_code = c.territory_code
      and p.market_code = c.market_code
      and p.year = c.year - 1
),

totals as (
    select
        *,
        cast(sum(nights) over g as bigint)           as total_nights,
        cast(sum(nights_prev_year) over g as bigint) as total_nights_prev_year,
        bool_or(is_series_break) over g              as is_total_series_break
    from paired
    window g as (partition by breakdown, territory_code, year)
)

select
    t.breakdown,
    t.territory_code,
    t.territory_level,
    t.year,
    t.market_code,
    mk.nome       as market_name,
    mk.livello    as market_level,
    mk.residenza  as residence_group,
    mk.macro_area,
    t.nights,
    t.nights_prev_year,
    t.nights - t.nights_prev_year                                                    as nights_change,
    case when t.nights_prev_year > 0 then t.nights::double / t.nights_prev_year - 1 end as market_growth_rate,
    case when t.total_nights_prev_year > 0 then t.nights_prev_year::double / t.total_nights_prev_year end as market_share_prev_year,
    t.total_nights,
    t.total_nights_prev_year,
    case when t.total_nights_prev_year > 0
         then t.total_nights::double / t.total_nights_prev_year - 1 end             as total_growth_rate,
    case when t.total_nights_prev_year > 0
         then (t.nights - t.nights_prev_year)::double / t.total_nights_prev_year end as growth_contribution,
    t.is_series_break,
    t.series_break_reason,
    t.is_total_series_break,
    t.is_imputed,
    t.is_change_imputed,
    t.is_repeated_value,
    t.is_provisional,
    t.dataset,
    t.fonte,
    t.snapshot_date
from totals t
join {{ ref('mercati') }} mk on mk.codice_mercato = t.market_code
