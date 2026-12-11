---
title: Situazione anno in corso
sidebar_position: 1
description: Presenze mensili dell'ultimo anno disponibile a confronto con l'anno precedente.
---

```sql meta
select max(snapshot_date) as snapshot_date, any_value(fonte) as fonte
from gold.mart_monthly_nights_yoy
```

```sql anni
select
    territory_code,
    max(year) filter (where is_last_available_year) as last_year,
    max(year) filter (where is_year_before_last_available) as prev_year
from gold.mart_monthly_nights_yoy
group by territory_code
```

```sql anni_prov
select last_year from ${anni} where territory_code = '058'
```

<Alert status="warning">

**Per Roma l'ultimo anno disponibile è il <Value data={anni_prov} column=last_year fmt="0"/>**, non l'anno solare in corso: Istat pubblica i mensili provvisori 2026 solo per l'Italia, non per il Lazio né per la provincia o il comune di Roma. Il comune ha solo il totale mensile (italiani + stranieri, tutti gli esercizi) dal 2022.

</Alert>

<ButtonGroup name=territorio title="Territorio">
    <ButtonGroupItem valueLabel="Provincia di Roma" value="058" color="primary" default/>
    <ButtonGroupItem valueLabel="Comune di Roma" value="058091" color="primary"/>
</ButtonGroup>

```sql sel_anni
select * from ${anni} where territory_code = '${inputs.territorio}'
```

```sql sintesi
-- Totale annuo e variazione dalla tabella gold annuale (mercato Totale).
select v.year, v.nights, v.nights_yoy_change, v.is_series_break, v.series_break_reason, v.is_provisional
from gold.mart_annual_volumes v
join ${sel_anni} a on v.year = a.last_year
where v.territory_code = '${inputs.territorio}' and v.market_code = 'WORLD'
```

```sql mesi_crescita
select
    count(*) filter (where nights_yoy_change > 0) as mesi_su,
    count(*) as mesi,
    arg_max(month_name, nights_yoy_change) as mese_max,
    max(nights_yoy_change) as var_max,
    arg_min(month_name, nights_yoy_change) as mese_min,
    min(nights_yoy_change) as var_min
from (
    select m.*, ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][m.month::int] as month_name
    from gold.mart_monthly_nights_yoy m
    where territory_code = '${inputs.territorio}' and residence_group = 'totale'
      and accommodation_macro = 'totale' and is_last_available_year
)
```

Nel <Value data={sintesi} column=year fmt="0"/> le presenze sono state <Value data={sintesi} column=nights fmt='#,##0.0,,"mln"'/>, con una variazione di <Value data={sintesi} column=nights_yoy_change fmt="+0.0%;-0.0%"/> sull'anno precedente; sono cresciute in <Value data={mesi_crescita} column=mesi_su/> mesi su <Value data={mesi_crescita} column=mesi/> (massimo a <Value data={mesi_crescita} column=mese_max/>, <Value data={mesi_crescita} column=var_max fmt="+0.0%;-0.0%"/>; minimo a <Value data={mesi_crescita} column=mese_min/>, <Value data={mesi_crescita} column=var_min fmt="+0.0%;-0.0%"/>).

{#if sintesi.length > 0 && sintesi[0].is_series_break}
<Alert status="warning">

**Rottura di serie nel <Value data={sintesi} column=year fmt="0"/>**: <Value data={sintesi} column=series_break_reason/>. Il confronto con l'anno precedente non è omogeneo, soprattutto per l'extra-alberghiero.

</Alert>
{/if}

{#if sintesi.length > 0 && sintesi[0].is_provisional}
<Note>I dati del <Value data={sintesi} column=year fmt="0"/> sono provvisori (Istat pubblica il dato definitivo circa 14 mesi dopo la fine dell'anno).</Note>
{/if}

## Presenze mensili: ultimo anno e anno precedente

{#if inputs.territorio === '058'}

<ButtonGroup name=residenza title="Residenza">
    <ButtonGroupItem valueLabel="Totale" value="totale" color="primary" default/>
    <ButtonGroupItem valueLabel="Italiani" value="italiani" color="primary"/>
    <ButtonGroupItem valueLabel="Stranieri" value="stranieri" color="primary"/>
</ButtonGroup>

<ButtonGroup name=comparto title="Comparto">
    <ButtonGroupItem valueLabel="Tutti gli esercizi" value="totale" color="primary" default/>
    <ButtonGroupItem valueLabel="Alberghiero" value="alberghiero" color="primary"/>
    <ButtonGroupItem valueLabel="Extra-alberghiero" value="extra-alberghiero" color="primary"/>
</ButtonGroup>

{:else}

<Note>Comune di Roma: Istat pubblica solo il totale mensile (italiani + stranieri, tutti gli esercizi), dal 2022.</Note>

{/if}

```sql confronto
select
    m.month,
    ['Gen','Feb','Mar','Apr','Mag','Giu','Lug','Ago','Set','Ott','Nov','Dic'][m.month::int] as mese,
    case when m.is_last_available_year then 'Ultimo anno (' || m.year::int || ')'
         else 'Anno precedente (' || m.year::int || ')' end as anno,
    m.nights,
    m.nights_yoy_change,
    m.is_series_break,
    m.series_break_reason,
    m.is_provisional
from gold.mart_monthly_nights_yoy m
where m.territory_code = '${inputs.territorio}'
  and m.residence_group = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.residenza}', ''), 'totale') end
  and m.accommodation_macro = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.comparto}', ''), 'totale') end
  and (m.is_last_available_year or m.is_year_before_last_available)
order by m.month, m.year
```

```sql colori_anni
select
    'Ultimo anno (' || last_year::int || ')' as ultimo,
    'Anno precedente (' || prev_year::int || ')' as precedente
from ${sel_anni}
```

<LineChart
    data={confronto}
    x=mese
    y=nights
    series=anno
    sort=false
    yFmt='#,##0.0,,"mln"'
    markers=true
    title="Presenze per mese"
    seriesColors={colori_anni.length ? {[colori_anni[0].ultimo]: 'serie-1', [colori_anni[0].precedente]: 'serie-grigio'} : undefined}
    chartAreaHeight=260
/>

```sql rotture_confronto
select distinct series_break_reason
from ${confronto}
where is_series_break and anno like 'Ultimo%'
```

{#if rotture_confronto.length > 0}
<Note>

**Rottura di serie nell'ultimo anno**: <Value data={rotture_confronto} column=series_break_reason/>. La variazione rispetto all'anno precedente non è confrontabile.

</Note>
{/if}

## Variazione tendenziale per residenza e comparto

```sql variazioni
select
    m.month,
    ['Gen','Feb','Mar','Apr','Mag','Giu','Lug','Ago','Set','Ott','Nov','Dic'][m.month::int] as mese,
    case m.residence_group when 'italiani' then 'Italiani' when 'stranieri' then 'Stranieri' else 'Totale' end as residenza,
    m.accommodation_macro,
    m.nights_yoy_change,
    m.is_series_break
from gold.mart_monthly_nights_yoy m
where m.territory_code = '${inputs.territorio}' and m.is_last_available_year
order by m.month, residenza
```

```sql var_alb
select * from ${variazioni} where accommodation_macro = 'alberghiero' and residenza <> 'Totale'
```

```sql var_extra
select * from ${variazioni} where accommodation_macro = 'extra-alberghiero' and residenza <> 'Totale'
```

{#if inputs.territorio === '058'}

Variazione delle presenze rispetto allo stesso mese dell'anno precedente. Italiani in rosso, stranieri in blu.

<Grid cols=2>

<BarChart
    data={var_alb}
    x=mese
    y=nights_yoy_change
    series=residenza
    type=grouped
    sort=false
    yFmt="+0%;-0%"
    title="Alberghiero"
    seriesColors={{'Italiani': 'serie-1', 'Stranieri': 'serie-2'}}
/>

<BarChart
    data={var_extra}
    x=mese
    y=nights_yoy_change
    series=residenza
    type=grouped
    sort=false
    yFmt="+0%;-0%"
    title="Extra-alberghiero"
    seriesColors={{'Italiani': 'serie-1', 'Stranieri': 'serie-2'}}
/>

</Grid>

```sql rotture_variazioni
select accommodation_macro, string_agg(distinct residenza, ', ') as residenze
from ${variazioni}
where is_series_break and residenza <> 'Totale'
group by 1
```

{#if rotture_variazioni.length > 0}
<Note>

**Rottura di serie (CIN)**: dal gennaio 2025 l'extra-alberghiero comprende anche gli alloggi in affitto non imprenditoriali, quindi la variazione dell'extra-alberghiero (e del totale) sul 2024 non misura una crescita omogenea. L'alberghiero resta confrontabile.

</Note>
{/if}

{:else}

<BarChart
    data={variazioni}
    x=mese
    y=nights_yoy_change
    sort=false
    yFmt="+0%;-0%"
    title="Totale esercizi"
    fillColor="serie-1"
/>

{/if}

## Serie storica della variazione tendenziale

```sql storico
select
    make_date(m.year::int, m.month::int, 1) as mese,
    m.nights_yoy_change,
    m.year
from gold.mart_monthly_nights_yoy m
where m.territory_code = '${inputs.territorio}'
  and m.residence_group = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.residenza}', ''), 'totale') end
  and m.accommodation_macro = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.comparto}', ''), 'totale') end
  and m.nights_yoy_change is not null
  and m.year >= 2016
order by mese
```

```sql annotazioni_storico
-- Una riga per rottura di serie (primo mese dell'anno) e per il blocco provvisorio.
select make_date(year::int, 1, 1) as mese,
       year::int || ': ' || case
           when series_break_reason like 'CIN%' then 'CIN (locazioni)'
           when series_break_reason like 'Riclass%' then 'riclassificazione'
           when series_break_reason like '%(a)%' then 'flag Istat (a)'
           else 'rottura di serie' end as etichetta
from gold.mart_monthly_nights_yoy
where territory_code = '${inputs.territorio}'
  and residence_group = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.residenza}', ''), 'totale') end
  and accommodation_macro = case when '${inputs.territorio}' = '058091' then 'totale' else coalesce(nullif('${inputs.comparto}', ''), 'totale') end
  and is_series_break and year >= 2016
group by year, series_break_reason
```

```sql provvisori_storico
select make_date(min(year)::int, 1, 1) as inizio, make_date(max(year)::int, 12, 1) as fine
from gold.mart_monthly_nights_yoy
where territory_code = '${inputs.territorio}' and is_provisional
having count(*) > 0
```

<LineChart
    data={storico}
    x=mese
    y=nights_yoy_change
    yFmt="+0%;-0%"
    title="Variazione tendenziale mensile delle presenze"
    seriesColors={{'nights_yoy_change': 'serie-1'}}
    lineColor="serie-1"
    chartAreaHeight=240
    yMin=-1
    yMax=1
>
    <ReferenceArea data={provvisori_storico} xMin=inizio xMax=fine label="provvisorio" color="warning" opacity=0.3/>
    <ReferenceLine data={annotazioni_storico} x=mese label=etichetta color="negative" hideValue=true/>
</LineChart>

Asse limitato tra −100% e +100%: nel 2021–2022 il recupero dopo la pandemia porta le variazioni oltre il +1.000% (valori nella tabella scaricabile del grafico). Linee rosse: rotture di serie. Area ocra: dati provvisori.

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
