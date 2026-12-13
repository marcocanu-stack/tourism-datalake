-- Flag introdotti dopo la revisione dei modelli Eurostat. Una riga per ogni controllo non rispettato.
with checks as (
    -- CIN 2025: rottura per Roma e Italia a ogni livello, e indici che la attraversano
    select 'cin_2025_roma_italia' as check_name, bool_and(is_series_break and series_break_reason like '%CIN%') and count(*) = 4 as ok
    from {{ ref('mart_capitals_tourism') }} where capital = 'Roma' and year = 2025
    union all
    select 'cin_2025_index', bool_and(index_crosses_break)
    from {{ ref('mart_capitals_tourism') }} where capital = 'Roma' and year = 2025
    union all
    select 'cin_2025_altre_capitali', bool_and(coalesce(series_break_reason, '') not like '%CIN%')
    from {{ ref('mart_capitals_tourism') }} where capital <> 'Roma'
    union all
    select 'cin_2025_quota', bool_and(is_series_break)
    from {{ ref('mart_rome_market_share') }} where year = 2025
    union all
    select 'cin_2025_ue27_nota', bool_and(series_note like '%UE27%')
    from {{ ref('mart_rome_market_share') }} where year = 2025 and market_scope = 'non_residenti_ue27'
    union all
    select 'cin_2025_piattaforme_denominatore', bool_and(is_accommodation_series_break)
    from {{ ref('mart_capitals_short_stay') }} where capital = 'Roma' and year = 2025
    union all
    -- una sola serie di confronto preferita per capitale e anno (dal 2020), non esclusa
    select 'preferita_unica', bool_and(n = 1)
    from (
        select capital, year, count(*) filter (where is_preferred_comparison) as n
        from {{ ref('mart_capitals_tourism') }} where year >= 2020 group by all
    )
    union all
    select 'preferita_non_esclusa_base_2023', bool_and(not is_excluded_from_comparison and index_base_year = 2023)
    from {{ ref('mart_capitals_tourism') }} where is_preferred_comparison
    union all
    select 'preferita_livelli', bool_and(territory_codes = case capital
        when 'Roma' then 'IT001C' when 'Parigi' then 'FR101' when 'Berlino' then 'DE001C'
        when 'Vienna' then 'AT001C' when 'Lisbona' then 'PT001C' when 'Madrid' then 'ES300' end)
    from {{ ref('mart_capitals_tourism') }} where is_preferred_comparison
    union all
    -- Lazio 2011-2013: valori replicati da Istat; rottura 2022
    select 'lazio_imputato', bool_and(is_imputed = (year between 2011 and 2013))
    from {{ ref('mart_capitals_tourism') }} where capital = 'Roma' and level = 'nuts2' and year between 2009 and 2016
    union all
    select 'lazio_rottura_2022', bool_and(is_series_break)
    from {{ ref('mart_capitals_tourism') }} where capital = 'Roma' and level = 'nuts2' and year = 2022
    union all
    -- flag b 2012 ereditato dal totale I551-I553
    select 'b_2012_totale', bool_and(is_series_break)
    from {{ ref('mart_capitals_tourism') }} where level in ('nuts2', 'paese') and year = 2012
    union all
    -- Tripadvisor: cambio di copertura dal 2025, non rottura
    select 'tripadvisor_2025', bool_and(is_coverage_change = (year = 2025))
    from {{ ref('mart_capitals_short_stay') }}
    union all
    -- provvisorio: solo l'ultimo anno di ciascun dataset annuale; mensili dall'ultimo anno annuale in poi
    select 'provvisorio_annuale', bool_and(is_provisional = (year = dataset_last_year))
    from {{ ref('int_eurostat__capitals') }} where period_type = 'anno'
    union all
    select 'provvisorio_mensile', bool_and(is_provisional = (year >= dataset_last_year))
    from {{ ref('int_eurostat__capitals') }} where period_type = 'mese'
    union all
    select 'provvisorio_ultimo_anno', bool_and(dataset_last_year = (select max(year) from {{ ref('int_eurostat__capitals') }} x
                                                                     where x.dataset = i.dataset and x.period_type = 'anno'))
    from {{ ref('int_eurostat__capitals') }} i where period_type = 'anno'
)
select * from checks where ok is distinct from true
