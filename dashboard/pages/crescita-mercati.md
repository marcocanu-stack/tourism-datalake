---
title: Mercati che spiegano la crescita
sidebar_position: 3
description: Contributo di italiani, stranieri e singoli mercati alla variazione annua delle presenze.
---

```sql meta
select max(snapshot_date) as snapshot_date from gold.mart_market_growth_contribution
```

<ButtonGroup name=territorio title="Territorio">
    <ButtonGroupItem valueLabel="Provincia di Roma" value="058" color="primary" default/>
    <ButtonGroupItem valueLabel="Comune di Roma" value="058091" color="primary"/>
</ButtonGroup>

```sql anni
select distinct year from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}'
order by year desc
```

<Dropdown data={anni} name=anno value=year title="Anno"/>

```sql totale_anno
select year, any_value(total_growth_rate) as total_growth_rate,
       any_value(total_nights) as total_nights,
       bool_or(is_total_series_break) as rottura,
       string_agg(distinct series_break_reason, '; ') as motivo,
       bool_or(is_change_imputed) as imputato,
       bool_or(is_provisional) as provvisorio
from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri'
  and year = ${inputs.anno.value}
group by year
```

```sql ita_stra_anno
select market_code, growth_contribution, market_growth_rate
from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri' and year = ${inputs.anno.value}
```

```sql contributo_stranieri
select growth_contribution, market_growth_rate from ${ita_stra_anno} where market_code = 'WRL_X_ITA'
```

```sql contributo_italiani
select growth_contribution, market_growth_rate from ${ita_stra_anno} where market_code = 'IT'
```

Nel <Value data={totale_anno} column=year fmt="0"/> le presenze sono variate del <Value data={totale_anno} column=total_growth_rate fmt="+0.0%;-0.0%"/>: gli stranieri hanno contribuito con <Value data={contributo_stranieri} column=growth_contribution fmt="+0.0%;-0.0%"/>, gli italiani con <Value data={contributo_italiani} column=growth_contribution fmt="+0.0%;-0.0%"/>.

{#if totale_anno.length > 0 && totale_anno[0].rottura}
<Alert status="warning">

**Variazione non confrontabile**: nell'anno scelto una rottura di serie tocca almeno un componente del totale (<Value data={totale_anno} column=motivo/>).

</Alert>
{/if}

{#if totale_anno.length > 0 && totale_anno[0].imputato}
<Alert status="warning">

**Valori imputati**: la variazione usa dati che Istat ha replicato dall'anno precedente (provincia 2009–2014). Il contributo non è una misura reale della crescita.

</Alert>
{/if}

{#if totale_anno.length > 0 && totale_anno[0].provvisorio}
<Note>Dati provvisori per l'anno scelto.</Note>
{/if}

## Contributo alla crescita per mercato

Contributo = variazione delle presenze del mercato / presenze totali dell'anno prima; la somma dei contributi è la variazione totale. Barre rosse: aumento; barre blu: calo.

{#if inputs.territorio === '058'}

```sql contributi_mercati
-- Primi 10 mercati per contributo assoluto; gli altri in "Altri mercati" (regola del tema: max 8-10 barre leggibili).
with base as (
    select market_name, growth_contribution, market_growth_rate, nights_change,
           row_number() over (order by abs(growth_contribution) desc) as rango
    from gold.mart_market_growth_contribution
    where territory_code = '058' and breakdown = 'mercati' and year = ${inputs.anno.value}
)
select
    case when rango <= 10 then market_name else 'Altri mercati' end as mercato,
    sum(growth_contribution) as contributo,
    sum(nights_change) as variazione_presenze
from base
group by 1
order by case when mercato = 'Altri mercati' then 1 else 0 end, contributo desc
```

```sql contributi_segno
select mercato, contributo, variazione_presenze,
       case when contributo >= 0 then 'Aumento' else 'Calo' end as segno
from ${contributi_mercati}
```

<BarChart
    data={contributi_segno}
    x=mercato
    y=contributo
    series=segno
    swapXY=true
    sort=false
    yFmt="+0.0%;-0.0%"
    labels=true
    stackTotalLabel=false
    title="Contributo alla variazione delle presenze, {inputs.anno.value}"
    seriesColors={{'Aumento': 'serie-1', 'Calo': 'serie-2'}}
    chartAreaHeight=360
/>

<Note>Provincia di Roma, Italia + 47 paesi esteri + 9 gruppi residui Istat. Per il comune Istat non pubblica il dettaglio per paese.</Note>

{:else}

<Note>Comune di Roma: Istat pubblica solo italiani e stranieri, nessun dettaglio per paese. Per i singoli mercati scegliere la provincia.</Note>

{/if}

## Italiani e stranieri nel tempo

```sql storico
select year, year::int::varchar as anno,
       case market_code when 'IT' then 'Italiani' else 'Stranieri' end as residenza,
       growth_contribution, nights, total_growth_rate,
       is_total_series_break, is_change_imputed, is_provisional
from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri'
order by year
```

```sql totale_storico
select year, any_value(total_growth_rate) as total_growth_rate from ${storico} group by year order by year
```

```sql rotture
select distinct year, anno from ${storico} where is_total_series_break
```

```sql imputati_cat
select min(year)::int::varchar as inizio, max(year)::int::varchar as fine from ${storico} where is_change_imputed having count(*) > 0
```

```sql provvisori_cat
select min(year)::int::varchar as inizio, max(year)::int::varchar as fine from ${storico} where is_provisional having count(*) > 0
```

```sql imputati
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${storico} where is_change_imputed having count(*) > 0
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${storico} where is_provisional having count(*) > 0
```

<BarChart
    data={storico}
    x=anno
    y=growth_contribution
    series=residenza
    sort=false
    yFmt="+0%;-0%"
    title="Contributo di italiani e stranieri alla variazione annua delle presenze"
    seriesColors={{'Italiani': 'serie-1', 'Stranieri': 'serie-2'}}
>
    <ReferenceArea data={imputati_cat} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori_cat} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=anno color="negative" hideValue=true/>
</BarChart>

<LineChart
    data={storico}
    x=year
    y=nights
    series=residenza
    xFmt="0"
    yFmt='#,##0.0,,"mln"'
    markers=true
    title="Presenze di italiani e stranieri"
    seriesColors={{'Italiani': 'serie-1', 'Stranieri': 'serie-2'}}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year color="negative"/>
</LineChart>

Linee rosse: anni con rottura di serie nel totale (variazione non confrontabile). Area grigia: variazioni calcolate su valori imputati. Area ocra: dati provvisori.

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
