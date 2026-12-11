---
title: Concentrazione
sidebar_position: 5
description: Indice di Herfindahl-Hirschman delle presenze su mercati, mesi e comparti ricettivi.
---

```sql meta
select max(snapshot_date) as snapshot_date from gold.mart_concentration_hhi
```

<ButtonGroup name=territorio title="Territorio">
    <ButtonGroupItem valueLabel="Provincia di Roma" value="058" color="primary" default/>
    <ButtonGroupItem valueLabel="Comune di Roma" value="058091" color="primary"/>
</ButtonGroup>

```sql nomi_mercati
select distinct market_code, market_name from gold.mart_annual_volumes
```

```sql hhi
select
    h.year,
    h.dimension,
    case h.dimension
        when 'mercati' then 'Mercati (tutti)'
        when 'mercati_esteri' then 'Mercati esteri'
        when 'mesi' then 'Mesi'
        when 'comparti' then 'Cluster ricettivi'
        when 'comparti_macro' then 'Alberghiero / extra-alberghiero'
    end as dimensione,
    h.hhi, h.n_components, h.max_component_share,
    case
        when h.dimension = 'mesi' then ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][h.max_component::int]
        when h.dimension = 'comparti_macro' then case h.max_component when 'HOTELLIKE' then 'alberghiero' when 'OTHER' then 'extra-alberghiero' else h.max_component end
        when h.dimension in ('mercati', 'mercati_esteri') then coalesce(m.market_name, h.max_component)
        else h.max_component
    end as componente_principale,
    h.is_series_break, h.series_break_reason, h.is_imputed, h.is_provisional
from gold.mart_concentration_hhi h
left join ${nomi_mercati} m on m.market_code = h.max_component
where h.territory_code = '${inputs.territorio}'
order by h.year, h.dimension
```

```sql ultimo
select * from ${hhi} where year = (select max(year) from ${hhi}) order by hhi desc
```

```sql sintesi
select
    (select year from ${ultimo} limit 1) as anno,
    (select hhi from ${ultimo} where dimension = 'mercati_esteri') as hhi_esteri,
    (select componente_principale from ${ultimo} where dimension = 'mercati_esteri') as primo_estero,
    (select max_component_share from ${ultimo} where dimension = 'mercati_esteri') as quota_primo_estero,
    (select hhi from ${ultimo} where dimension = 'mesi') as hhi_mesi,
    (select hhi from ${ultimo} where dimension = 'comparti_macro') as hhi_macro,
    (select max_component_share from ${ultimo} where dimension = 'comparti_macro') as quota_alberghiero
```

{#if inputs.territorio === '058'}

Nel <Value data={sintesi} column=anno fmt="0"/> le presenze straniere sono {sintesi.length && sintesi[0].hhi_esteri < 1500 ? 'poco concentrate' : sintesi.length && sintesi[0].hhi_esteri < 2500 ? 'moderatamente concentrate' : 'molto concentrate'} (HHI <Value data={sintesi} column=hhi_esteri fmt="#,##0"/>; primo mercato <Value data={sintesi} column=primo_estero/> con il <Value data={sintesi} column=quota_primo_estero fmt="0%"/>), la stagionalità è {sintesi.length && sintesi[0].hhi_mesi < 1000 ? 'contenuta' : 'marcata'} (HHI mesi <Value data={sintesi} column=hhi_mesi fmt="#,##0"/>, il minimo possibile con 12 mesi è 833) e l'alberghiero raccoglie il <Value data={sintesi} column=quota_alberghiero fmt="0%"/> delle presenze.

{:else}

Nel <Value data={sintesi} column=anno fmt="0"/> la stagionalità nel comune è {sintesi.length && sintesi[0].hhi_mesi < 1000 ? 'contenuta' : 'marcata'} (HHI mesi <Value data={sintesi} column=hhi_mesi fmt="#,##0"/>, il minimo possibile con 12 mesi è 833) e l'alberghiero raccoglie il <Value data={sintesi} column=quota_alberghiero fmt="0%"/> delle presenze. Per il comune Istat non pubblica mercati né cluster: solo mesi (dal 2022) e alberghiero / extra-alberghiero (dal 2014).

{/if}

HHI = Σ (quota × 100)², da 0 (presenze distribuite su moltissimi componenti) a 10.000 (un solo componente). Sotto 1.500 si parla in genere di bassa concentrazione, sopra 2.500 di alta concentrazione.

```sql rotture
-- Punti con rottura di serie: marcatore sul valore dell'anno.
select year, hhi, dimensione,
    case when series_break_reason like 'CIN%' then 'CIN'
         when series_break_reason like 'Riclass%' then 'riclass.'
         when series_break_reason like 'B&B%' then 'B&B'
         when series_break_reason like 'Gruppo%' then 'gruppi 2014'
         when series_break_reason like '%(a)%' then 'flag (a)'
         else 'rottura' end as etichetta
from ${hhi}
where is_series_break
```

```sql imputati
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${hhi} where is_imputed having count(*) > 0
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${hhi} where is_provisional having count(*) > 0
```

```sql hhi_mercati_mesi
select * from ${hhi} where dimension in ('mercati', 'mercati_esteri', 'mesi')
```

```sql hhi_comparti
select * from ${hhi} where dimension in ('comparti', 'comparti_macro')
```

```sql rotture_mercati_mesi
select * from ${rotture} where dimensione in ('Mercati (tutti)', 'Mercati esteri', 'Mesi')
```

```sql rotture_comparti
select * from ${rotture} where dimensione in ('Cluster ricettivi', 'Alberghiero / extra-alberghiero')
```

## Mercati e mesi

<LineChart
    data={hhi_mercati_mesi}
    x=year
    y=hhi
    series=dimensione
    xFmt="0"
    yFmt="#,##0"
    markers=true
    title="HHI su mercati e mesi"
    seriesColors={{'Mercati (tutti)': 'serie-3', 'Mercati esteri': 'serie-2', 'Mesi': 'serie-4'}}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferencePoint data={rotture_mercati_mesi} x=year y=hhi label=etichetta color="negative"/>
</LineChart>

```sql oss_hhi_mercati_mesi
-- Osservazioni sull'HHI di mercati e mesi (ultimo anno; lettura: sotto 1.500 bassa, 1.500–2.500 moderata, sopra 2.500 alta).
with h as (select * from ${hhi}),
u as (select * from h where year = (select max(year) from h)),
e as (
    select u.*, pr.hhi as hhi_prev, b.hhi as hhi_19, b.max_component_share as quota_19, b.componente_principale as principale_19
    from u
    left join h pr on pr.dimension = u.dimension and pr.year = u.year - 1
    left join h b on b.dimension = u.dimension and b.year = 2019 and u.year > 2019
)
select 1 as ordine,
    'Mercati esteri: HHI ' || (case when abs(round(e.hhi)::int) >= 1000 then (case when round(e.hhi)::int < 0 then '-' else '' end) || (abs(round(e.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi)::int) % 1000)::varchar, 3, '0') else round(e.hhi)::int::varchar end) || ' nel ' || e.year::int || ' (' || (case when e.hhi < 1500 then 'bassa concentrazione' when e.hhi <= 2500 then 'concentrazione moderata' else 'alta concentrazione' end) || ')'
    || coalesce(', ' || (case when round(e.hhi - e.hhi_prev) > 0 then 'in aumento' when round(e.hhi - e.hhi_prev) < 0 then 'in calo' else 'stabile' end) || ' sull''anno prima (' || (case when round(e.hhi - e.hhi_prev) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_prev)::int) >= 1000 then (case when round(e.hhi - e.hhi_prev)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_prev)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_prev)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_prev)::int::varchar end)) || ')', '')
    || coalesce(' e ' || (case when round(e.hhi - e.hhi_19) > 0 then 'in aumento' when round(e.hhi - e.hhi_19) < 0 then 'in calo' else 'stabile' end) || ' rispetto al 2019 (' || (case when round(e.hhi - e.hhi_19) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_19)::int) >= 1000 then (case when round(e.hhi - e.hhi_19)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_19)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_19)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_19)::int::varchar end)) || ')', '')
    || '; primo mercato ' || e.componente_principale || ' con il ' || replace(printf('%.0f', e.max_component_share * 100), '.', ',') || '%' || ' delle presenze straniere.' as testo
from e where dimension = 'mercati_esteri'
union all
select 2,
    'Mesi: HHI ' || (case when abs(round(e.hhi)::int) >= 1000 then (case when round(e.hhi)::int < 0 then '-' else '' end) || (abs(round(e.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi)::int) % 1000)::varchar, 3, '0') else round(e.hhi)::int::varchar end) || ' nel ' || e.year::int || ' (' || (case when e.hhi < 1500 then 'bassa concentrazione' when e.hhi <= 2500 then 'concentrazione moderata' else 'alta concentrazione' end) || ', minimo possibile 833' || ')'
    || coalesce(', ' || (case when round(e.hhi - e.hhi_prev) > 0 then 'in aumento' when round(e.hhi - e.hhi_prev) < 0 then 'in calo' else 'stabile' end) || ' sull''anno prima (' || (case when round(e.hhi - e.hhi_prev) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_prev)::int) >= 1000 then (case when round(e.hhi - e.hhi_prev)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_prev)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_prev)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_prev)::int::varchar end)) || ')', '')
    || coalesce(' e ' || (case when round(e.hhi - e.hhi_19) > 0 then 'in aumento' when round(e.hhi - e.hhi_19) < 0 then 'in calo' else 'stabile' end) || ' rispetto al 2019 (' || (case when round(e.hhi - e.hhi_19) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_19)::int) >= 1000 then (case when round(e.hhi - e.hhi_19)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_19)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_19)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_19)::int::varchar end)) || ')', '')
    || '; mese principale ' || e.componente_principale || ' con il ' || replace(printf('%.0f', e.max_component_share * 100), '.', ',') || '%' || ' delle presenze.'
from e where dimension = 'mesi'
union all
select 3,
    'Tutti i mercati, Italia compresa: HHI ' || (case when abs(round(e.hhi)::int) >= 1000 then (case when round(e.hhi)::int < 0 then '-' else '' end) || (abs(round(e.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi)::int) % 1000)::varchar, 3, '0') else round(e.hhi)::int::varchar end) || ' nel ' || e.year::int || ' (' || (case when e.hhi < 1500 then 'bassa concentrazione' when e.hhi <= 2500 then 'concentrazione moderata' else 'alta concentrazione' end) || ')'
    || coalesce(', ' || (case when round(e.hhi - e.hhi_prev) > 0 then 'in aumento' when round(e.hhi - e.hhi_prev) < 0 then 'in calo' else 'stabile' end) || ' sull''anno prima (' || (case when round(e.hhi - e.hhi_prev) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_prev)::int) >= 1000 then (case when round(e.hhi - e.hhi_prev)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_prev)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_prev)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_prev)::int::varchar end)) || ')', '')
    || coalesce(' e ' || (case when round(e.hhi - e.hhi_19) > 0 then 'in aumento' when round(e.hhi - e.hhi_19) < 0 then 'in calo' else 'stabile' end) || ' rispetto al 2019 (' || (case when round(e.hhi - e.hhi_19) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_19)::int) >= 1000 then (case when round(e.hhi - e.hhi_19)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_19)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_19)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_19)::int::varchar end)) || ')', '')
    || '; primo mercato ' || e.componente_principale || ' con il ' || replace(printf('%.0f', e.max_component_share * 100), '.', ',') || '%'
    || coalesce(' (' || replace(printf('%.0f', e.quota_19 * 100), '.', ',') || '%' || ' nel 2019)', '') || '.'
from e where dimension = 'mercati'
union all
select 9,
    'Il ' || max(year)::int || ' è segnato da una rottura di serie ('
    || string_agg(distinct case when series_break_reason like '%CIN%' then 'CIN, locazioni non imprenditoriali'
                                when series_break_reason like '%(a)%' then 'flag Istat (a)'
                                else 'rottura di serie' end, '; ')
    || '): le variazioni dell''indice in quell''anno non sono del tutto confrontabili'
    || case when bool_or(is_provisional) then '; dati provvisori.' else '.' end
from u where dimension in ('mercati', 'mercati_esteri', 'mesi') and is_series_break having count(*) > 0
```

<Osservazioni data={oss_hhi_mercati_mesi}/>

## Comparti ricettivi

<LineChart
    data={hhi_comparti}
    x=year
    y=hhi
    series=dimensione
    xFmt="0"
    yFmt="#,##0"
    markers=true
    title="HHI su comparti ricettivi"
    seriesColors={{'Cluster ricettivi': 'serie-5', 'Alberghiero / extra-alberghiero': 'serie-6'}}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferencePoint data={rotture_comparti} x=year y=hhi label=etichetta color="negative"/>
</LineChart>

```sql oss_hhi_comparti
-- Osservazioni sull'HHI dei comparti ricettivi (ultimo anno).
with h as (select * from ${hhi}),
u as (select * from h where year = (select max(year) from h)),
e as (
    select u.*, pr.hhi as hhi_prev, b.hhi as hhi_19, b.max_component_share as quota_19, b.componente_principale as principale_19
    from u
    left join h pr on pr.dimension = u.dimension and pr.year = u.year - 1
    left join h b on b.dimension = u.dimension and b.year = 2019 and u.year > 2019
)
select 1 as ordine,
    'Cluster ricettivi: HHI ' || (case when abs(round(e.hhi)::int) >= 1000 then (case when round(e.hhi)::int < 0 then '-' else '' end) || (abs(round(e.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi)::int) % 1000)::varchar, 3, '0') else round(e.hhi)::int::varchar end) || ' nel ' || e.year::int || ' (' || (case when e.hhi < 1500 then 'bassa concentrazione' when e.hhi <= 2500 then 'concentrazione moderata' else 'alta concentrazione' end) || ')'
    || coalesce(', ' || (case when round(e.hhi - e.hhi_prev) > 0 then 'in aumento' when round(e.hhi - e.hhi_prev) < 0 then 'in calo' else 'stabile' end) || ' sull''anno prima (' || (case when round(e.hhi - e.hhi_prev) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_prev)::int) >= 1000 then (case when round(e.hhi - e.hhi_prev)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_prev)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_prev)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_prev)::int::varchar end)) || ')', '')
    || coalesce(' e ' || (case when round(e.hhi - e.hhi_19) > 0 then 'in aumento' when round(e.hhi - e.hhi_19) < 0 then 'in calo' else 'stabile' end) || ' rispetto al 2019 (' || (case when round(e.hhi - e.hhi_19) > 0 then '+' else '' end || (case when abs(round(e.hhi - e.hhi_19)::int) >= 1000 then (case when round(e.hhi - e.hhi_19)::int < 0 then '-' else '' end) || (abs(round(e.hhi - e.hhi_19)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi - e.hhi_19)::int) % 1000)::varchar, 3, '0') else round(e.hhi - e.hhi_19)::int::varchar end)) || ')', '')
    || '; primo cluster ' || e.componente_principale || ' con il ' || replace(printf('%.0f', e.max_component_share * 100), '.', ',') || '%'
    || case when e.principale_19 = e.componente_principale then ' (' || replace(printf('%.0f', e.quota_19 * 100), '.', ',') || '%' || ' nel 2019)' else '' end || '.' as testo
from e where dimension = 'comparti'
union all
select 2,
    'Alberghiero / extra-alberghiero: ' || e.componente_principale || ' al ' || replace(printf('%.0f', e.max_component_share * 100), '.', ',') || '%' || ' delle presenze nel ' || e.year::int
    || case when e.principale_19 = e.componente_principale
            then ', contro il ' || replace(printf('%.0f', e.quota_19 * 100), '.', ',') || '%' || ' nel 2019 (' || replace(printf('%+.1f', (e.max_component_share - e.quota_19) * 100), '.', ',') || ' punti)'
            else '' end
    || '; HHI ' || (case when abs(round(e.hhi)::int) >= 1000 then (case when round(e.hhi)::int < 0 then '-' else '' end) || (abs(round(e.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(e.hhi)::int) % 1000)::varchar, 3, '0') else round(e.hhi)::int::varchar end) || ' (con due soli comparti non scende sotto 5.000).'
from e where dimension = 'comparti_macro'
union all
select 9,
    'Il ' || max(year)::int || ' è segnato da una rottura di serie ('
    || string_agg(distinct case when series_break_reason like '%CIN%' then 'CIN, locazioni non imprenditoriali'
                                when series_break_reason like '%(a)%' then 'flag Istat (a)'
                                else 'rottura di serie' end, '; ')
    || '): le variazioni dell''indice in quell''anno non sono del tutto confrontabili'
    || case when bool_or(is_provisional) then '; dati provvisori.' else '.' end
from u where dimension in ('comparti', 'comparti_macro') and is_series_break having count(*) > 0
```

<Osservazioni data={oss_hhi_comparti}/>

Punti rossi: anni con rottura di serie in un componente (CIN 2025; riclassificazione 2015 e B&B 2011 per i comparti; gruppi di paesi diffusi dal 2014 per i mercati; flag Istat (a) 2023 per il comune). Area grigia: valori imputati da Istat (provincia 2009–2014). Area ocra: dati provvisori. L'HHI sui mercati è una stima per difetto: i gruppi residui di paesi contano come un solo componente.

## Dati

<DataTable data={hhi} rows=15 search=true downloadable=true sort="year desc">
    <Column id=year title="Anno" fmt="0"/>
    <Column id=dimensione title="Dimensione"/>
    <Column id=hhi title="HHI" fmt="#,##0"/>
    <Column id=n_components title="Componenti"/>
    <Column id=componente_principale title="Componente principale"/>
    <Column id=max_component_share title="Quota principale" fmt="0.0%"/>
    <Column id=series_break_reason title="Rottura di serie"/>
    <Column id=is_imputed title="Imputato"/>
    <Column id=is_provisional title="Provvisorio"/>
</DataTable>

```sql oss_hhi_dati
-- Osservazioni sulla tabella dei dati.
with u as (select * from ${hhi} where year = (select max(year) from ${hhi}) and dimension <> 'comparti_macro'),
hi as (select * from u order by hhi desc limit 1),
lo as (select * from u order by hhi asc limit 1)
select 1 as ordine,
    'Nel ' || hi.year::int || ' l''HHI più alto è quello dei ' || lower(hi.dimensione) || ' (' || (case when abs(round(hi.hhi)::int) >= 1000 then (case when round(hi.hhi)::int < 0 then '-' else '' end) || (abs(round(hi.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(hi.hhi)::int) % 1000)::varchar, 3, '0') else round(hi.hhi)::int::varchar end)
    || '), il più basso quello dei ' || lower(lo.dimensione) || ' (' || (case when abs(round(lo.hhi)::int) >= 1000 then (case when round(lo.hhi)::int < 0 then '-' else '' end) || (abs(round(lo.hhi)::int) // 1000)::varchar || '.' || lpad((abs(round(lo.hhi)::int) % 1000)::varchar, 3, '0') else round(lo.hhi)::int::varchar end) || '); alberghiero / extra-alberghiero escluso perché ha solo due comparti.' as testo
from hi, lo where hi.dimension <> lo.dimension
union all
select 2,
    'La tabella copre ' || count(distinct dimension) || case when count(distinct dimension) = 1 then ' dimensione' else ' dimensioni' end
    || ' dal ' || min(year)::int || ' al ' || max(year)::int || '; righe con rottura di serie: ' || count(*) filter (where is_series_break)
    || ', imputate: ' || count(*) filter (where is_imputed) || ', provvisorie: ' || count(*) filter (where is_provisional) || '.'
from ${hhi} having count(*) > 0
```

<Osservazioni data={oss_hhi_dati}/>

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
