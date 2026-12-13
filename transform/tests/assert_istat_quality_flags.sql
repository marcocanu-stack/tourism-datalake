-- Verifica dei flag di qualità sui casi noti. Restituisce una riga per ogni controllo non rispettato.
{% set imp_start = var('imputed_start_year') %}
{% set imp_end = var('imputed_end_year') %}
with checks as (
    -- 1. is_imputed vero per tutto il blocco provinciale (annuale e mensile) e falso fuori dal blocco
    select 'imputed_provincia_annuale' as check_name,
           bool_and(is_imputed = (year between {{ imp_start }} and {{ imp_end }})) as ok
    from {{ ref('mart_annual_volumes') }} where territory_code = '058' and dataset = 'sdmx_annuale'
    union all
    select 'imputed_provincia_mensile',
           bool_and(is_imputed = (year between {{ imp_start }} and {{ imp_end }}))
    from {{ ref('mart_monthly_nights_yoy') }} where territory_code = '058'
    union all
    select 'imputed_comune_mai', bool_and(not is_imputed)
    from {{ ref('mart_annual_volumes') }} where territory_code = '058091'
    union all
    -- la variazione 2015 su 2014 usa un anno imputato
    select 'change_imputed_2015', bool_and(is_change_imputed and not is_imputed)
    from {{ ref('mart_annual_volumes') }} where territory_code = '058' and year = 2015 and dataset = 'sdmx_annuale'
    union all
    -- 2. rottura di serie 2015 (riclassificazione) sui cluster della provincia e sul totale del comune
    select 'break_2015_cluster', bool_and(is_series_break)
    from {{ ref('mart_accommodation_clusters') }} where year = {{ var('reclass_break_year') }}
    union all
    select 'break_2015_comune', bool_and(is_series_break)
    from {{ ref('mart_annual_volumes') }} where territory_code = '058091' and year = {{ var('reclass_break_year') }}
    union all
    select 'break_2015_hhi_comparti', bool_and(is_series_break)
    from {{ ref('mart_concentration_hhi') }}
    where year = {{ var('reclass_break_year') }} and dimension in ('comparti', 'comparti_macro')
    union all
    -- 3. flag comunale (a) 2023 → rottura nel mensile del comune
    select 'break_flag_a_2023', bool_and(is_series_break and series_break_reason like '%(a)%')
    from {{ ref('mart_monthly_nights_yoy') }} where territory_code = '058091' and year = 2023
    union all
    -- 4. l'indice base 2019 delle locazioni 2010 attraversa le rotture 2011 e 2015
    select 'index_crosses_locazioni_2010', bool_and(index_crosses_break)
    from {{ ref('mart_accommodation_clusters') }} where cluster = 'locazioni' and year = 2010
    union all
    select 'index_not_crossing_base_year', bool_and(not index_crosses_break)
    from {{ ref('mart_accommodation_clusters') }} where year = {{ var('index_base_year') }}
    union all
    select 'index_crosses_2025', bool_and(index_crosses_break)
    from {{ ref('mart_annual_volumes') }} where market_code = 'WORLD' and year = {{ var('cin_break_year') }}
    union all
    -- 5. provvisorio: solo l'ultimo anno di ciascun dataset annuale; nel mensile l'ultimo anno annuale e successivi
    select 'provisional_last_year', bool_and(is_provisional = (year = (select max(year) from {{ ref('mart_annual_volumes') }} x where x.dataset = v.dataset)))
    from {{ ref('mart_annual_volumes') }} v
    union all
    select 'provisional_monthly', bool_and(m.is_provisional = (m.year >= (select max(year) from {{ ref('mart_annual_volumes') }} a where a.territory_code = m.territory_code)))
    from {{ ref('mart_monthly_nights_yoy') }} m
    union all
    -- 6. HHI mercati: AME_N_OTH e OCE_OTH esclusi prima del 2014
    select 'hhi_components', bool_and(n_components = case when year < 2014 then 55 else 57 end)
    from {{ ref('mart_concentration_hhi') }} where dimension = 'mercati'
    union all
    -- 7. presenze nulle solo per i gruppi non ancora diffusi
    select 'nulls_only_before_availability', bool_and(v.nights is not null or coalesce(v.year < mk.disponibile_dal, false))
    from {{ ref('mart_annual_volumes') }} v join {{ ref('mercati') }} mk on mk.codice_mercato = v.market_code
)
select * from checks where ok is distinct from true
