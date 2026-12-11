-- Altro 4: indici di concentrazione di Herfindahl-Hirschman, HHI = Σ (quota_i × 100)², da 0 a 10.000.
-- Grana: territorio × anno × dimensione. Calcolato sulle presenze.
--   mercati          provincia, SDMX annuale: Italia + paesi esteri + gruppi residui (mercati.is_partizione)
--   mercati_esteri   provincia, SDMX annuale: solo paesi esteri + gruppi residui
--   mesi             provincia (SDMX mensile, dal 2008) e comune (dal 2022): 12 mesi, solo anni completi
--   comparti         provincia, SDMX annuale: 5 cluster ricettivi (seed cluster_ricettivi)
--   comparti_macro   provincia e comune: alberghiero vs extra-alberghiero
-- I gruppi residui contano come un unico componente: l'HHI sui mercati è una stima per difetto.
-- I componenti con valore assente (gruppi non ancora diffusi da Istat) sono esclusi.

with mov as (
    select * from {{ ref('int_istat__movimento') }} where measure = 'presenze'
),

components as (
    select i.territory_code, i.territory_level, i.year, 'mercati' as dimension, i.market_code as component, i.*
           exclude (territory_code, territory_level, year)
    from mov i join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    where i.dataset = 'sdmx_annuale' and i.accommodation_code = 'ALL' and mk.is_partizione

    union all by name
    select i.territory_code, i.territory_level, i.year, 'mercati_esteri' as dimension, i.market_code as component, i.*
           exclude (territory_code, territory_level, year)
    from mov i join {{ ref('mercati') }} mk on mk.codice_mercato = i.market_code
    where i.dataset = 'sdmx_annuale' and i.accommodation_code = 'ALL' and mk.is_partizione and mk.residenza = 'stranieri'

    union all by name
    select 'mesi' as dimension, cast(month as varchar) as component, *
    from mov
    where dataset in ('sdmx_mensile', 'comunale_mensile') and accommodation_code = 'ALL' and market_code = 'WORLD'

    union all by name
    select 'comparti' as dimension, cr.cluster as component, i.*
    from mov i join {{ ref('cluster_ricettivi') }} cr on cr.codice_tipologia = i.accommodation_code
    where i.dataset = 'sdmx_annuale' and i.market_code = 'WORLD'

    union all by name
    select 'comparti_macro' as dimension, accommodation_code as component, *
    from mov
    where dataset in ('sdmx_annuale', 'comunale_annuale') and accommodation_code in ('HOTELLIKE', 'OTHER')
      and market_code = 'WORLD'
),

grouped as (
    select territory_code, territory_level, year, dimension, component,
           cast(sum(obs_value) as bigint)                 as nights,
           bool_or(is_series_break)                       as is_series_break,
           string_agg(distinct series_break_reason, '; ') as series_break_reason,
           bool_or(is_imputed)                            as is_imputed,
           bool_or(is_provisional)                        as is_provisional,
           max(fonte) as fonte, max(snapshot_date) as snapshot_date
    from components
    group by all
    having sum(obs_value) is not null
),

shares as (
    select *,
           sum(nights) over d   as total_nights,
           count(*)    over d   as n_components
    from grouped
    window d as (partition by territory_code, year, dimension)
)

select
    territory_code,
    territory_level,
    year,
    dimension,
    count(*)                                                   as n_components,
    cast(sum(nights) as bigint)                                as total_nights,
    sum(power(nights::double / total_nights * 100, 2))         as hhi,
    max(nights::double / total_nights)                         as max_component_share,
    arg_max(component, nights)                                 as max_component,
    bool_or(is_series_break)                                   as is_series_break,
    string_agg(distinct series_break_reason, '; ')             as series_break_reason,
    bool_or(is_imputed)                                        as is_imputed,
    bool_or(is_provisional)                                    as is_provisional,
    max(fonte)                                                 as fonte,
    max(snapshot_date)                                         as snapshot_date
from shares
where total_nights > 0
  -- per i mesi solo anni completi
  and (dimension <> 'mesi' or n_components = 12)
group by territory_code, territory_level, year, dimension
