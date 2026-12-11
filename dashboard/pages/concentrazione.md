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

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
