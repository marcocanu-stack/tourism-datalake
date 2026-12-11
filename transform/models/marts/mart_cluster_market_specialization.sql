-- Sezione 4b: specializzazione dei comparti ricettivi per mercato.
-- Grana: anno × mercato × gruppo di tipologie. Solo provincia di Roma, dal 2019 (file provinciale per provenienza,
-- l'unico che incrocia paese e tipologia). Livello di dettaglio massimo consentito dal dato: 5 gruppi
-- (4-5 stelle, 1-3 stelle, open-air, alloggi in affitto, altri extra-alberghieri = agriturismi + B&B + altri esercizi).
-- I gruppi "alloggi in affitto" e "altri extra-alberghieri" NON coincidono con i cluster locazioni/collettivo
-- (il B&B è dentro il gruppo misto). Mercati: totale, Italia e regioni, estero e singoli paesi (nessun gruppo residuo).
-- Specializzazione = quota del mercato nel gruppo / quota del mercato sul totale.

with base as (
    select
        i.year, i.market_code, i.accommodation_code, tp.gruppo_specializzazione,
        i.obs_value, i.obs_status, i.is_series_break, i.series_break_reason, i.is_imputed, i.is_repeated_value,
        i.is_provisional,
        i.territory_code, i.territory_level, i.dataset, i.fonte, i.snapshot_date
    from {{ ref('int_istat__movimento') }} i
    join {{ ref('tipologie_ricettive') }} tp on tp.codice_tipologia = i.accommodation_code
    where i.dataset = 'provinciale_paese_tipologia'
      and i.measure = 'presenze'
),

market_totals as (
    select year, market_code, obs_value as market_total_nights, is_series_break as total_break
    from base where accommodation_code = 'ALL'
),

groups as (
    select
        territory_code, territory_level, year, market_code, gruppo_specializzazione as accommodation_group,
        cast(sum(obs_value) as bigint)                  as nights,
        count(*) filter (where obs_status = '(*)') > 0  as has_suppressed_value,
        bool_or(is_series_break)                        as is_series_break,
        string_agg(distinct series_break_reason, '; ')  as series_break_reason,
        bool_or(is_imputed)                             as is_imputed,
        bool_or(is_repeated_value)                      as is_repeated_value,
        bool_or(is_provisional)                         as is_provisional,
        max(dataset) as dataset, max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from base
    where accommodation_code <> 'ALL'
    group by all
),

joined as (
    select
        g.*,
        mt.market_total_nights,
        gw.nights               as group_total_nights,
        tw.market_total_nights  as grand_total_nights,
        mt.total_break
    from groups g
    join market_totals mt on mt.year = g.year and mt.market_code = g.market_code
    join groups gw        on gw.year = g.year and gw.market_code = 'WORLD' and gw.accommodation_group = g.accommodation_group
    join market_totals tw on tw.year = g.year and tw.market_code = 'WORLD'
)

select
    j.territory_code,
    j.territory_level,
    j.year,
    j.market_code,
    mk.nome      as market_name,
    mk.livello   as market_level,
    mk.residenza as residence_group,
    mk.macro_area,
    j.accommodation_group,
    j.nights,
    j.market_total_nights,
    j.group_total_nights,
    j.grand_total_nights,
    -- quota del mercato nel gruppo
    case when j.group_total_nights > 0 then j.nights::double / j.group_total_nights end            as market_share_in_group,
    -- quota del mercato sul totale
    case when j.grand_total_nights > 0 then j.market_total_nights::double / j.grand_total_nights end as market_share_total,
    -- quota del gruppo sulle presenze del mercato
    case when j.market_total_nights > 0 then j.nights::double / j.market_total_nights end           as group_share_in_market,
    -- indice di specializzazione (1 = come la media; > 1 = mercato sovrarappresentato nel gruppo)
    case when j.group_total_nights > 0 and j.market_total_nights > 0 and j.grand_total_nights > 0
         then (j.nights::double / j.group_total_nights)
              / (j.market_total_nights::double / j.grand_total_nights) end                         as specialization_index,
    j.has_suppressed_value,
    j.is_series_break or j.total_break                                                              as is_series_break,
    coalesce(j.series_break_reason, case when j.total_break then 'CIN: totale del mercato include le locazioni non imprenditoriali' end) as series_break_reason,
    j.is_imputed,
    j.is_repeated_value,
    j.is_provisional,
    j.dataset,
    j.fonte,
    j.snapshot_date
from joined j
join {{ ref('mercati') }} mk on mk.codice_mercato = j.market_code
