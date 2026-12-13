{{ config(materialized="table") }}

-- Fatto armonizzato del movimento dei clienti Istat (arrivi e presenze) per Roma comune e provincia.
-- Una riga = dataset × territorio × periodo × mercato × tipologia ricettiva × misura.
-- Usa solo l'ultimo snapshot di ciascuna tabella bronze. Nessuna formula: solo armonizzazione dei codici,
-- più il totale mensile provinciale WORLD ricalcolato come IT + WRL_X_ITA (serie omogenea dal 2008).

{% set cin = var('cin_break_year') %}
{% set bnb = var('bnb_break_year') %}
{% set reclass = var('reclass_break_year') %}
{% set imp_start = var('imputed_start_year') %}
{% set imp_end = var('imputed_end_year') %}

with

territori as (
    select codice as territory_code, livello as territory_level, codice_sdmx
    from {{ ref('territori') }}
),

mercati as (
    select codice_mercato, codice_sdmx, codice_istat, disponibile_dal
    from {{ ref('mercati') }}
),

-- 1. SDMX annuale provincia
sdmx_annuale as (
    select * from {{ ref('stg_istat__movimento_clienti_annuale') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_annuale') }})
      -- delimitazione del cubo: totali su tutte le altre dimensioni
      and adjustment_code = 'N' and nace_activity_code = '551_553' and locality_type_code = 'ALL'
      and urbanization_degree_code = 'ALL' and coastal_area_code = 'ALL' and size_by_rooms_code = 'TOT'
),

-- 2. SDMX mensile provincia: solo IT e WRL_X_ITA (WORLD è ricalcolato sotto)
sdmx_mensile as (
    select * from {{ ref('stg_istat__movimento_clienti_mensile') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_mensile') }})
      and adjustment_code = 'N' and nace_activity_code = '551_553' and locality_type_code = 'ALL'
      and urbanization_degree_code = 'ALL' and coastal_area_code = 'ALL' and size_by_rooms_code = 'TOT'
),

comunale_annuale as (
    select * from {{ ref('stg_istat__movimento_clienti_comunale_annuale') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_comunale_annuale') }})
),

comunale_mensile as (
    select * from {{ ref('stg_istat__movimento_clienti_comunale_mensile') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_comunale_mensile') }})
),

provinciale_paese as (
    select * from {{ ref('stg_istat__movimento_clienti_provinciale_paese_tipologia') }}
    where snapshot_date = (select max(snapshot_date) from {{ ref('stg_istat__movimento_clienti_provinciale_paese_tipologia') }})
),

unioned as (
    select
        'sdmx_annuale' as dataset,
        t.territory_code, 'anno' as period_type, s.year, cast(null as integer) as month,
        m.codice_mercato as market_code, s.accommodation_code, s.measure_code,
        s.obs_value, s.obs_status, cast(null as varchar) as istat_flag, false as is_derived,
        s.fonte, s.snapshot_date
    from sdmx_annuale s
    join territori t on t.codice_sdmx = s.territory_sdmx_code
    join mercati m on m.codice_sdmx = s.market_code

    union all

    select
        'sdmx_mensile', t.territory_code, 'mese', s.year, s.month,
        s.market_code, s.accommodation_code, s.measure_code,
        s.obs_value, s.obs_status, null, false, s.fonte, s.snapshot_date
    from sdmx_mensile s
    join territori t on t.codice_sdmx = s.territory_sdmx_code
    where s.market_code in ('IT', 'WRL_X_ITA')

    union all

    -- totale WORLD mensile = IT + WRL_X_ITA (l'SDMX pubblica WORLD solo dal 2016-01)
    select
        'sdmx_mensile', t.territory_code, 'mese', s.year, s.month,
        'WORLD', s.accommodation_code, s.measure_code,
        cast(sum(s.obs_value) as bigint), max(s.obs_status), null, true, s.fonte, max(s.snapshot_date)
    from sdmx_mensile s
    join territori t on t.codice_sdmx = s.territory_sdmx_code
    where s.market_code in ('IT', 'WRL_X_ITA')
    group by t.territory_code, s.year, s.month, s.accommodation_code, s.measure_code, s.fonte

    union all

    select
        'comunale_annuale', municipality_code, 'anno', year, null,
        market_code, accommodation_code, measure_code,
        obs_value, obs_status, istat_flag, false, fonte, snapshot_date
    from comunale_annuale

    union all

    select
        'comunale_mensile', municipality_code, 'mese', year, month,
        market_code, accommodation_code, measure_code,
        obs_value, obs_status, istat_flag, false, fonte, snapshot_date
    from comunale_mensile

    union all

    select
        'provinciale_paese_tipologia', p.province_code, 'anno', p.year, null,
        m.codice_mercato, p.accommodation_code, p.measure_code,
        p.obs_value, p.obs_status, null, false, p.fonte, p.snapshot_date
    from provinciale_paese p
    join mercati m on m.codice_istat = p.residence_istat_code
),

flagged as (
    select
        u.* replace (
            -- gruppi diffusi da Istat solo da un certo anno (mercati.disponibile_dal): prima il valore è
            -- assente (righe mancanti o '-'), non "fenomeno nullo" → nullo anziché 0
            case when mk.disponibile_dal is not null and u.year < mk.disponibile_dal then null
                 else u.obs_value end as obs_value
        ),
        mk.disponibile_dal,
        -- stesso valore del periodo precedente (anno prima / stesso mese dell'anno prima)
        coalesce(
            u.obs_value > 0
            and u.obs_value = lag(u.obs_value) over (
                partition by u.dataset, u.territory_code, u.period_type, u.month, u.market_code,
                             u.accommodation_code, u.measure_code
                order by u.year
            ),
            false
        ) as is_repeated_value
    from unioned u
    left join mercati mk on mk.codice_mercato = u.market_code
),

-- ultimo anno di ciascun dataset annuale: è provvisorio finché Istat non pubblica l'anno successivo
last_years as (
    select dataset, max(year) as last_year from unioned where period_type = 'anno' group by dataset
),

rules as (
    select
        f.*,
        f.year = {{ cin }} and f.accommodation_code in ('ALL', 'OTHER', 'DWELLINGS')          as brk_cin,
        f.year = {{ bnb }} and f.dataset = 'sdmx_annuale'
            and f.accommodation_code in ('BNB', 'OTHERACC')                                    as brk_bnb,
        f.year = {{ reclass }} and (
               (f.dataset in ('sdmx_annuale', 'sdmx_mensile') and f.accommodation_code <> 'ALL')
            or (f.dataset in ('comunale_annuale', 'comunale_mensile')
                and f.accommodation_code in ('ALL', 'HOTELLIKE', 'OTHER'))
        )                                                                                      as brk_reclass,
        coalesce(f.istat_flag in ('(a)', '(f)'), false)                                       as brk_flag,
        f.disponibile_dal is not null and f.year = f.disponibile_dal                           as brk_market
    from flagged f
)

select
    f.dataset,
    f.territory_code,
    t.territory_level,
    f.period_type,
    f.year,
    f.month,
    case when f.period_type = 'mese'
         then cast(f.year as varchar) || '-' || lpad(cast(f.month as varchar), 2, '0')
         else cast(f.year as varchar) end                                          as period_key,
    f.market_code,
    f.accommodation_code,
    case f.measure_code when 'AR' then 'arrivi' when 'NI' then 'presenze' end      as measure,
    f.obs_value,
    f.obs_status,
    f.istat_flag,
    f.is_derived,
    -- rotture di serie (vedi descrizione nello YAML)
    brk_cin or brk_bnb or brk_reclass or brk_flag or brk_market                    as is_series_break,
    nullif(concat_ws('; ',
        case when brk_cin then 'CIN: alloggi in affitto non imprenditoriali inclusi dal {{ cin }}' end,
        case when brk_bnb then 'B&B separati dagli altri esercizi dal {{ bnb }}' end,
        case when brk_reclass then 'Riclassificazione delle tipologie ricettive nel {{ reclass }}' end,
        case when brk_flag and f.istat_flag = '(a)' then 'Flag Istat (a): discontinuità nei dati degli enti intermedi' end,
        case when brk_flag and f.istat_flag = '(f)' then 'Flag Istat (f): rottura di serie (CIN / locazioni non imprenditoriali)' end,
        case when brk_market then 'Gruppo di paesi diffuso da Istat solo dal ' || f.disponibile_dal end
    ), '')                                                                          as series_break_reason,
    -- blocco imputato: per la provincia di Roma Istat replica l'ultimo anno disponibile ({{ imp_start }}-{{ imp_end }})
    t.territory_level = 'provincia' and f.dataset in ('sdmx_annuale', 'sdmx_mensile')
        and f.year between {{ imp_start }} and {{ imp_end }}                       as is_imputed,
    f.is_repeated_value,
    -- provvisorio: obs_status 'p', oppure ultimo anno del dataset annuale; per i mensili, i mesi dell'ultimo anno
    -- annuale pubblicato e quelli successivi (non ancora coperti da un dato annuale definitivo)
    coalesce(f.obs_status = 'p', false) or f.year >= ly.last_year                  as is_provisional,
    f.fonte,
    f.snapshot_date
from rules f
join territori t on t.territory_code = f.territory_code
left join last_years ly
  on ly.dataset = case f.dataset when 'sdmx_mensile' then 'sdmx_annuale'
                                 when 'comunale_mensile' then 'comunale_annuale' else f.dataset end
