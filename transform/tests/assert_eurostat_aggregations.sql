-- Controlli sulle aggregazioni di codici del seed capitali.
with checks as (
    -- Lisbona NUTS3 presenze: PT170 fino al 2022, PT1A0+PT1B0 dal 2023 (rottura nel 2023)
    select 'lisbona_nuts3_codici' as check_name,
           bool_and(territory_codes = case when year <= 2022 then 'PT170' else 'PT1A0+PT1B0' end) as ok
    from {{ ref('mart_capitals_tourism') }} where capital = 'Lisbona' and level = 'nuts3'
    union all
    -- cambio di codice, stesso territorio: nessuna rottura, solo nota
    select 'lisbona_nuts3_nessuna_rottura', bool_and(not is_series_break and not index_crosses_break)
    from {{ ref('mart_capitals_tourism') }} where capital = 'Lisbona' and level = 'nuts3'
    union all
    select 'lisbona_nuts3_nota_2023', bool_and(series_note like '%cambio di codice%')
    from {{ ref('mart_capitals_tourism') }} where capital = 'Lisbona' and level = 'nuts3' and year = 2023
    union all
    -- rapporto piattaforme/presenze 2023 calcolato confrontando le aree (PT170 = PT1A0+PT1B0)
    select 'lisbona_ratio_2023', bool_and(is_same_territory and platform_to_accommodation_ratio is not null)
    from {{ ref('mart_capitals_short_stay') }} where capital = 'Lisbona' and level = 'nuts3' and year = 2023
    union all
    select 'lisbona_nuts3_anni', count(*) = 6
    from {{ ref('mart_capitals_tourism') }} where capital = 'Lisbona' and level = 'nuts3'
    union all
    -- piattaforme: PT170 fino al 2023 e PT1A0+PT1B0 dal 2024 (nessun doppio conteggio nel 2024)
    select 'lisbona_piattaforme_codici',
           bool_and(territory_codes = case when year <= 2023 then 'PT170' else 'PT1A0+PT1B0' end)
    from {{ ref('mart_capitals_short_stay') }} where capital = 'Lisbona' and level = 'nuts3'
    union all
    -- la somma PT1A0+PT1B0 è uguale alla somma dei due codici nel bronze (presenze 2024)
    select 'lisbona_somma_codici', (
        select nights from {{ ref('mart_capitals_tourism') }} where capital = 'Lisbona' and level = 'nuts3' and year = 2024
    ) = (
        select sum(obs_value) from {{ ref('stg_eurostat__nights_nuts3_annual') }}
        where geo_code in ('PT1A0', 'PT1B0') and year = 2024 and residence_code = 'TOTAL'
          and snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__nights_nuts3_annual') }})
    )
    union all
    -- Berlino aeroporti: somma di EDDB + EDDT (+ EDDI) nel bronze, annuale
    select 'berlino_aeroporti_somma', bool_and(m.passengers = s.passengers)
    from {{ ref('mart_capitals_air_passengers') }} m
    join (
        select year, sum(obs_value) as passengers
        from {{ ref('stg_eurostat__air_passengers_airport_annual') }}
        where airport_code in ('DE_EDDB', 'DE_EDDT', 'DE_EDDI') and measure_code = 'PAS_CRD'
          and snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__air_passengers_airport_annual') }})
        group by year
    ) s on s.year = m.year
    where m.capital = 'Berlino' and m.period_type = 'anno'
    union all
    select 'berlino_codici',
           bool_and(airport_codes = case when year <= 2009 then 'DE_EDDB+DE_EDDI+DE_EDDT'
                                         when year <= 2020 then 'DE_EDDB+DE_EDDT' else 'DE_EDDB' end)
    from {{ ref('mart_capitals_air_passengers') }} where capital = 'Berlino' and period_type = 'anno'
    union all
    select 'berlino_rottura_2020', bool_and(is_series_break = (year = 2020))
    from {{ ref('mart_capitals_air_passengers') }} where capital = 'Berlino' and period_type = 'anno'
    union all
    -- Fiumicino 2024: totale annuale di controllo
    select 'fiumicino_2024', (
        select obs_value from {{ ref('stg_eurostat__air_passengers_airport_annual') }}
        where airport_code = 'IT_LIRF' and measure_code = 'PAS_CRD' and year = 2024
          and snapshot_date = (select max(snapshot_date) from {{ ref('stg_eurostat__air_passengers_airport_annual') }})
    ) = 48680785
    union all
    -- Madrid città: problema di qualità segnalato, non nascosto
    select 'madrid_citta_qualita', bool_and(is_quality_issue and is_excluded_from_comparison and not is_preferred_comparison)
                                   and count(*) = 6
    from {{ ref('mart_capitals_tourism') }} where capital = 'Madrid' and level = 'citta'
    union all
    select 'madrid_citta_ratio_escluso', bool_and(is_excluded_from_comparison)
    from {{ ref('mart_capitals_short_stay') }} where capital = 'Madrid' and level = 'citta' and accommodation_nights is not null
    union all
    select 'solo_madrid_escluso', bool_and(not is_excluded_from_comparison)
    from {{ ref('mart_capitals_tourism') }} where not (capital = 'Madrid' and level = 'citta')
    union all
    -- indice: base 2019 per nuts2/paese, 2023 per città/nuts3
    select 'index_base', bool_and(index_base_year = case when level in ('citta', 'nuts3') then 2023 else 2019 end)
    from {{ ref('mart_capitals_tourism') }}
    union all
    -- residenti ricostruiti solo negli anni senza DOM
    select 'dom_derivati', bool_and(year in (2008, 2009, 2010, 2012))
    from {{ ref('mart_capitals_tourism') }} where is_derived
)
select * from checks where ok is distinct from true
