{{ config(materialized="table") }}

-- Fatto armonizzato Eurostat per il confronto di Roma con le capitali europee.
-- Una riga = dataset × capitale × livello × periodo × misura × residenza × tipologia (NACE).
-- Usa l'ultimo snapshot di ogni tabella bronze. I codici Eurostat sono ricondotti a capitale/livello con il seed
-- `capitali` (periodi di validità): se più codici sono validi nello stesso anno (Lisbona PT1A0 + PT1B0, aeroporti)
-- i valori sono sommati (is_aggregated). I residenti (DOM) mancanti sono ricostruiti come TOTAL − FOR (is_derived).
-- Rotture e note di serie dal seed `eventi_serie_eurostat` e dal flag Eurostat b (anche sulle componenti NACE).
-- Nessuna formula: le metriche sono nei marts.

{% set tables = [
    ('nights_nuts3_annual',               'presenze',    'presenze'),
    ('nights_nuts2_annual',               'presenze',    'presenze'),
    ('arrivals_nuts2_annual',             'presenze',    'arrivi'),
    ('nights_country_annual',             'presenze',    'presenze'),
    ('arrivals_country_annual',           'presenze',    'arrivi'),
    ('nights_city_annual',                'presenze',    'presenze'),
] %}

with

raw as (
    {% for t, ambito, measure in tables %}
    select
        '{{ t }}' as dataset, '{{ ambito }}' as ambito, geo_code, year, cast(null as integer) as month,
        '{{ measure }}' as measure, residence_code, nace_code as accommodation_code,
        obs_value, obs_flag, conf_status, fonte, snapshot_date
    from {{ ref('stg_eurostat__' ~ t) }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__' ~ t) }})
    union all
    {% endfor %}

    {% for t in ['short_stay_platforms_nuts3_annual', 'short_stay_platforms_city_annual'] %}
    select
        '{{ t }}', 'piattaforme', geo_code, year, null,
        case indicator_code when 'NGT_SP' then 'notti_piattaforme' when 'STY' then 'soggiorni_piattaforme'
                            when 'LSTY' then 'notti_affittate_piattaforme' end,
        residence_code, 'TOTAL', obs_value, obs_flag, conf_status, fonte, snapshot_date
    from {{ ref('stg_eurostat__' ~ t) }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__' ~ t) }})
    union all
    {% endfor %}

    -- mensile piattaforme: month_code M01-M12 (TOTAL = anno intero, tenuto come riga annuale)
    select
        'short_stay_platforms_nuts2_monthly', 'piattaforme', geo_code, year,
        case when month_code = 'TOTAL' then null else cast(substr(month_code, 2) as integer) end,
        case indicator_code when 'NGT_SP' then 'notti_piattaforme' when 'STY' then 'soggiorni_piattaforme'
                            when 'LSTY' then 'notti_affittate_piattaforme' end,
        residence_code, 'TOTAL', obs_value, obs_flag, conf_status, fonte, snapshot_date
    from {{ ref('stg_eurostat__short_stay_platforms_nuts2_monthly') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__short_stay_platforms_nuts2_monthly') }})

    {% for t in ['air_passengers_airport_annual', 'air_passengers_airport_monthly'] %}
    union all
    select
        '{{ t }}', 'aeroporti', airport_code, year, month,
        case measure_code when 'PAS_CRD' then 'passeggeri' when 'PAS_CRD_ARR' then 'passeggeri_arrivi'
                          when 'PAS_CRD_DEP' then 'passeggeri_partenze' end,
        'TOTAL', 'TOTAL', obs_value, obs_flag, conf_status, fonte, snapshot_date
    from {{ ref('stg_eurostat__' ~ t) }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__' ~ t) }})
      and schedule_code = 'TOTAL' and coverage_code = 'TOTAL' and unit_code = 'PAS'
    {% endfor %}
),

seed as (
    select * from {{ ref('capitali') }}
),

-- righe con il codice valido nell'anno (i codici fuori validità, es. PT170 piattaforme 2024, sono esclusi)
mapped as (
    select r.*, s.capitale, s.paese, s.livello, s.area_id, s.descrizione, s.equivalente_citta,
           s.livello_confronto, s.nota_confronto, s.escluso_dal_confronto, s.nota_qualita
    from raw r
    join seed s
      on  s.ambito = r.ambito
      and s.codice_eurostat = r.geo_code
      and r.year between s.valid_from and coalesce(s.valid_to, 9999)
),

-- numero di codici attesi per capitale × livello × ambito × anno
expected as (
    select s.capitale, s.livello, s.ambito, y.year, count(*) as n_codes_expected
    from seed s
    join (select distinct year from raw) y on y.year between s.valid_from and coalesce(s.valid_to, 9999)
    group by all
),

aggregated as (
    select
        m.dataset, m.ambito, m.capitale, m.paese, m.livello, m.year, m.month, m.measure,
        m.residence_code, m.accommodation_code,
        cast(sum(m.obs_value) as bigint)                            as obs_value,
        string_agg(m.geo_code, '+' order by m.geo_code)             as territory_codes,
        string_agg(distinct m.area_id, '+' order by m.area_id)      as area_id,
        count(*)                                                    as n_codes,
        any_value(m.descrizione)                                    as territory_description,
        coalesce(bool_and(m.equivalente_citta), false)              as equivalent_to_city,
        coalesce(bool_and(m.livello_confronto), false)              as is_preferred_comparison,
        max(m.nota_confronto)                                       as comparison_note,
        coalesce(bool_or(m.escluso_dal_confronto), false)           as is_excluded_from_comparison,
        nullif(string_agg(distinct m.obs_flag, ''), '')             as obs_flag,
        bool_or(m.conf_status is not null)                          as has_confidential_status,
        max(m.nota_qualita)                                         as seed_quality_note,
        max(m.fonte)                                                as fonte,
        max(m.snapshot_date)                                        as snapshot_date
    from mapped m
    group by all
),

-- residenti ricostruiti come TOTAL − FOR dove Eurostat non li pubblica (paesi e NUTS2 2008-2010, 2012)
derived_dom as (
    select
        t.* replace (
            'DOM' as residence_code,
            t.obs_value - f.obs_value as obs_value,
            nullif(concat(coalesce(t.obs_flag, ''), coalesce(f.obs_flag, '')), '') as obs_flag
        ),
        true as is_derived
    from aggregated t
    join aggregated f
      on  f.dataset = t.dataset and f.capitale = t.capitale and f.livello = t.livello and f.year = t.year
      and f.month is not distinct from t.month and f.measure = t.measure
      and f.accommodation_code = t.accommodation_code and f.residence_code = 'FOR'
    where t.residence_code = 'TOTAL'
      and t.measure in ('presenze', 'arrivi')
      and not exists (
          select 1 from aggregated d
          where d.dataset = t.dataset and d.capitale = t.capitale and d.livello = t.livello and d.year = t.year
            and d.month is not distinct from t.month and d.measure = t.measure
            and d.accommodation_code = t.accommodation_code and d.residence_code = 'DOM'
      )
),

unioned as (
    select *, false as is_derived from aggregated
    union all by name
    select * from derived_dom
),

-- flag b su una componente NACE (I551, I552, I553, I552_I553) dello stesso territorio/anno/residenza
component_breaks as (
    select dataset, capitale, livello, year, month, measure, residence_code
    from unioned
    where accommodation_code in ('I551', 'I552', 'I553', 'I552_I553') and obs_flag like '%b%'
    group by all
),

events as (
    select * from {{ ref('eventi_serie_eurostat') }}
),

-- ultimo anno di ciascun dataset annuale (per i mensili: dataset annuale di riferimento)
last_years as (
    select dataset, max(year) as last_year from unioned where month is null group by dataset
),

flagged as (
    select
        u.*,
        cb.dataset is not null and u.accommodation_code = 'I551-I553'                  as has_component_break,
        coalesce(bool_or(ev.tipo = 'rottura'), false)                                  as has_event_break,
        string_agg(distinct case when ev.tipo = 'rottura' then ev.motivo end, '; ')    as event_break_reason,
        coalesce(bool_or(ev.tipo = 'cambio_copertura'), false)                         as is_coverage_change,
        string_agg(distinct case when ev.tipo <> 'rottura' then ev.motivo end, '; ')   as series_note,
        max(ly.last_year)                                                              as dataset_last_year
    from unioned u
    left join component_breaks cb
      on  cb.dataset = u.dataset and cb.capitale = u.capitale and cb.livello = u.livello and cb.year = u.year
      and cb.month is not distinct from u.month and cb.measure = u.measure and cb.residence_code = u.residence_code
    left join events ev
      on  ev.ambito = u.ambito and ev.anno = u.year
      and ev.capitale in ('tutte', u.capitale) and ev.livello in ('tutti', u.livello)
    left join last_years ly
      on ly.dataset = case u.dataset when 'air_passengers_airport_monthly' then 'air_passengers_airport_annual'
                                     else u.dataset end
    group by all
),

with_runs as (
    select
        f.*,
        lag(obs_value)  over w as prev_value,
        lag(year)       over w as prev_year,
        lead(obs_value) over w as next_value,
        lead(year)      over w as next_year
    from flagged f
    window w as (partition by dataset, capitale, livello, month, measure, residence_code, accommodation_code order by year)
)

select
    u.dataset,
    u.ambito,
    u.capitale                                                      as capital,
    u.paese                                                         as country_code,
    u.livello                                                       as level,
    case when u.month is null then 'anno' else 'mese' end           as period_type,
    u.year,
    u.month,
    case when u.month is null then cast(u.year as varchar)
         else cast(u.year as varchar) || '-' || lpad(cast(u.month as varchar), 2, '0') end as period_key,
    u.measure,
    case u.residence_code when 'TOTAL' then 'totale' when 'DOM' then 'residenti' when 'FOR' then 'non_residenti' end
                                                                    as residence,
    u.accommodation_code,
    u.obs_value,
    u.obs_flag,
    u.territory_codes,
    u.area_id,
    u.n_codes,
    u.n_codes > 1                                                   as is_aggregated,
    u.territory_description,
    u.equivalent_to_city,
    u.is_preferred_comparison,
    u.comparison_note,
    u.is_excluded_from_comparison,
    u.is_derived,
    -- rotture di serie: eventi del seed (CIN 2025 Roma/Italia, Lazio 2022, BER 2020), flag Eurostat b sul dato o
    -- su una sua componente NACE
    u.has_event_break or coalesce(u.obs_flag like '%b%', false) or u.has_component_break as is_series_break,
    nullif(concat_ws('; ',
        u.event_break_reason,
        case when u.obs_flag like '%b%' then 'Flag Eurostat b: rottura di serie' end,
        case when u.has_component_break and not coalesce(u.obs_flag like '%b%', false)
             then 'Flag Eurostat b su una componente (I551/I552/I553)' end
    ), '')                                                          as series_break_reason,
    u.series_note,
    u.is_coverage_change,
    coalesce(u.obs_flag like '%e%', false)                          as is_estimated,
    -- valore identico all'anno precedente
    coalesce(u.prev_year = u.year - 1 and u.obs_value = u.prev_value and u.obs_value > 0, false) as is_repeated_value,
    -- dati italiani con valori identici in anni consecutivi: Istat replica l'ultimo anno disponibile (es. Lazio 2011-2013)
    u.paese = 'IT' and u.ambito = 'presenze' and u.obs_value > 0 and (
        coalesce(u.prev_year = u.year - 1 and u.obs_value = u.prev_value, false)
     or coalesce(u.next_year = u.year + 1 and u.obs_value = u.next_value, false)
    )                                                               as is_imputed,
    -- qualità: nota del seed (Madrid città), flag u, aggregato con codici mancanti, stato confidenziale
    u.seed_quality_note is not null
        or coalesce(u.obs_flag like '%u%', false)
        or u.n_codes < coalesce(e.n_codes_expected, u.n_codes)       as is_quality_issue,
    nullif(concat_ws('; ',
        u.seed_quality_note,
        case when u.obs_flag like '%u%' then 'Flag Eurostat u: bassa affidabilità' end,
        case when u.n_codes < e.n_codes_expected
             then 'Aggregato incompleto: ' || u.n_codes || ' codici su ' || e.n_codes_expected end,
        case when u.has_confidential_status then 'Stato confidenziale (C) ma valore pubblicato' end
    ), '')                                                          as quality_note,
    -- provvisorio: flag p, oppure ultimo anno del dataset annuale (per i mensili: mesi dell'ultimo anno annuale
    -- pubblicato e successivi, non ancora coperti da un dato annuale definitivo)
    coalesce(u.obs_flag like '%p%', false) or u.year >= u.dataset_last_year as is_provisional,
    u.dataset_last_year,
    u.fonte,
    u.snapshot_date
from with_runs u
left join expected e
  on e.capitale = u.capitale and e.livello = u.livello and e.ambito = u.ambito and e.year = u.year
