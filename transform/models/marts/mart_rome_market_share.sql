-- Sezione 3c2 (torta vs fetta), solo Eurostat (nessun dato Istat): quota di Roma (NUTS3 ITI43, provincia) sulle
-- presenze negli esercizi ricettivi (I551-I553) di un mercato di riferimento.
--   domestico_italia       ITI43 residenti / Italia residenti
--   internazionale_italia  ITI43 non residenti / Italia non residenti
--   non_residenti_ue27     ITI43 non residenti / UE27 non residenti. Attenzione: per la UE27 "FOR" è la somma dei
--                          non residenti di ciascun paese, quindi include i flussi tra paesi UE (un tedesco in Italia è
--                          "non residente"): non è il mercato extra-UE.
-- Roma a livello NUTS3 esiste solo dal 2020 (tour_occ_nin3); gli anni precedenti NON sono integrati con Istat.
-- Quota di mercato = presenze a Roma del mercato m / presenze del mercato m nell'area di riferimento.

with mov as (
    select * from {{ ref('int_eurostat__capitals') }}
    where ambito = 'presenze' and period_type = 'anno' and measure = 'presenze' and accommodation_code = 'I551-I553'
),

scopes as (
    select * from (values
        ('domestico_italia',      'residenti',     'paese', 'Italia (residenti in Italia)'),
        ('internazionale_italia', 'non_residenti', 'paese', 'Italia (non residenti in Italia)'),
        ('non_residenti_ue27',    'non_residenti', 'ue27',  'UE27 (non residenti nel paese della struttura, flussi intra-UE inclusi)')
    ) as t(market_scope, residence, reference_level, reference_description)
)

select
    r.year,
    s.market_scope,
    s.residence,
    r.territory_codes                                                  as rome_territory_codes,
    r.territory_description                                            as rome_territory_description,
    r.obs_value                                                        as rome_nights,
    ref.territory_codes                                                as reference_territory_codes,
    s.reference_description,
    ref.obs_value                                                      as reference_nights,
    case when ref.obs_value > 0 then r.obs_value::double / ref.obs_value end as market_share,
    r.is_derived or ref.is_derived                                     as is_derived,
    r.is_series_break or ref.is_series_break                           as is_series_break,
    nullif(concat_ws('; ', r.series_break_reason, ref.series_break_reason), '') as series_break_reason,
    nullif(concat_ws('; ', r.series_note, ref.series_note), '')        as series_note,
    r.is_quality_issue or ref.is_quality_issue                         as is_quality_issue,
    nullif(concat_ws('; ', r.quality_note, ref.quality_note), '')      as quality_note,
    r.is_estimated or ref.is_estimated                                 as is_estimated,
    r.is_provisional or ref.is_provisional                             as is_provisional,
    r.fonte,
    greatest(r.snapshot_date, ref.snapshot_date)                       as snapshot_date
from scopes s
join mov r
  on r.capital = 'Roma' and r.level = 'nuts3' and r.residence = s.residence
join mov ref
  on ref.level = s.reference_level and ref.year = r.year and ref.residence = s.residence
 and ref.capital = case when s.reference_level = 'ue27' then 'UE27' else 'Roma' end
