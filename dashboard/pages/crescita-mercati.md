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
-- Opzione 0 = ultimo anno disponibile, selezionata all'avvio. In Evidence 40 un menu senza default
-- seleziona sempre l'anno più basso, e un default calcolato da una query lascia la pagina in "loading".
select 0 as value, 'Ultimo disponibile (' || printf('%d', cast(max(year) as bigint)) || ')' as label, 0 as ordine
from gold.mart_market_growth_contribution where territory_code = '${inputs.territorio}'
union all
select distinct year, printf('%d', cast(year as bigint)), 3000 - year
from gold.mart_market_growth_contribution where territory_code = '${inputs.territorio}'
```

<Dropdown data={anni} name=anno value=value label=label order=ordine title="Anno" defaultValue={0}/>

```sql anno_sel
select case when ${inputs.anno.value} = 0 then max(year) else ${inputs.anno.value} end as year
from gold.mart_market_growth_contribution where territory_code = '${inputs.territorio}'
```

```sql totale_anno
select year, any_value(total_growth_rate) as total_growth_rate,
       any_value(total_nights) as total_nights,
       bool_or(is_total_series_break) as rottura,
       string_agg(distinct series_break_reason, '; ') as motivo,
       bool_or(is_change_imputed) as imputato,
       bool_or(is_provisional) as provvisorio
from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri'
  and year = (select year from ${anno_sel})
group by year
```

```sql ita_stra_anno
select market_code, growth_contribution, market_growth_rate
from gold.mart_market_growth_contribution
where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri' and year = (select year from ${anno_sel})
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
    where territory_code = '058' and breakdown = 'mercati' and year = (select year from ${anno_sel})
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
    echartsOptions={{grid: {left: 24}}}
    sort=false
    yFmt="+0.0%;-0.0%"
    labels=true
    stackTotalLabel=false
    title="Contributo alla variazione delle presenze, {anno_sel[0]?.year ?? ''}"
    seriesColors={{'Aumento': 'serie-1', 'Calo': 'serie-2'}}
    chartAreaHeight=360
/>

```sql oss_contributi
-- Osservazioni sul contributo dei mercati nell'anno scelto (provincia).
with b as (
    select * from gold.mart_market_growth_contribution
    where territory_code = '058' and breakdown = 'mercati' and year = (select year from ${anno_sel})
),
t as (
    select max(year) as anno, any_value(total_growth_rate) as tot,
           count(*) filter (where nights_change > 0) as su, count(*) filter (where nights_change < 0) as giu, count(*) as n,
           bool_or(is_total_series_break) as rottura, string_agg(distinct series_break_reason, '; ') as motivo,
           bool_or(is_change_imputed) as imputato, bool_or(is_provisional) as provvisorio
    from b
),
top as (select * from b order by growth_contribution desc limit 1),
bot as (select * from b order by growth_contribution asc limit 1),
top3 as (
    select string_agg(market_name, ', ' order by growth_contribution desc) as nomi, sum(growth_contribution) as c, count(*) as k
    from (select * from b where growth_contribution > 0 order by growth_contribution desc limit 3)
)
select 1 as ordine,
    'Variazione delle presenze nel ' || t.anno::int || ': ' || replace(printf('%+.1f', t.tot * 100), '.', ',') || '%' || case when t.rottura then
           case when t.motivo like '%CIN%' then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
                else ', variazione non confrontabile per una rottura di serie' end else '' end
    || case when t.imputato then ', calcolata su valori imputati da Istat' else '' end
    || case when t.provvisorio then ', dati provvisori' else '' end
    || case when top.growth_contribution >= 0.0005
            then '; il contributo più alto è di ' || top.market_name || ' (' || replace(printf('%+.1f', top.growth_contribution * 100), '.', ',') || ' punti'
                 || coalesce(', presenze del mercato ' || replace(printf('%+.1f', top.market_growth_rate * 100), '.', ',') || '%', '') || ').'
            else '.' end as testo
from t, top
union all
select 2,
    case when bot.growth_contribution < 0
         then 'Il freno maggiore è ' || bot.market_name || ' (' || replace(printf('%+.1f', bot.growth_contribution * 100), '.', ',') || ' punti'
              || coalesce(', presenze ' || replace(printf('%+.1f', bot.market_growth_rate * 100), '.', ',') || '%', '') || ').'
         else 'Nessun mercato frena la crescita: il contributo più basso è di ' || bot.market_name || ' (' || replace(printf('%+.1f', bot.growth_contribution * 100), '.', ',') || ' punti' || ').' end
from bot
union all
select 3,
    'I primi tre contributi positivi (' || top3.nomi || ') valgono ' || replace(printf('%+.1f', top3.c * 100), '.', ',') || ' punti' || '.'
from top3, t where top3.k = 3 and t.tot > 0
union all
select 4,
    case when t.su = 0 then 'Presenze in calo in tutti i ' || t.n || ' mercati.'
         when t.giu = 0 then 'Presenze in crescita in tutti i ' || t.n || ' mercati.'
         else 'Presenze in crescita in ' || t.su || ' mercati su ' || t.n || ', in calo in ' || t.giu || '.' end
from t where t.n > 0
```

<Osservazioni data={oss_contributi}/>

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

```sql oss_storico_contributi
-- Osservazioni sul contributo di italiani e stranieri nel tempo (anni senza valori imputati per i confronti).
with a as (
    select year, any_value(total_growth_rate) as tot,
           max(growth_contribution) filter (where residenza = 'Stranieri') as c_stra,
           max(growth_contribution) filter (where residenza = 'Italiani') as c_ita,
           bool_or(is_total_series_break) as rottura, bool_or(is_change_imputed) as imputato, bool_or(is_provisional) as provvisorio
    from ${storico} group by year
),
mot as (
    select year, string_agg(distinct series_break_reason, '; ') as motivo
    from gold.mart_market_growth_contribution
    where territory_code = '${inputs.territorio}' and breakdown = 'italiani_stranieri' and is_series_break
    group by year
),
u as (select a.*, mot.motivo from a left join mot using (year) order by year desc limit 1),
ok as (select * from a where not imputato),
hi as (select * from ok order by tot desc limit 1),
lo as (select * from ok order by tot asc limit 1)
select 1 as ordine,
    'Nel ' || u.year::int || ' la variazione totale è ' || replace(printf('%+.1f', u.tot * 100), '.', ',') || '%' || ': stranieri ' || replace(printf('%+.1f', u.c_stra * 100), '.', ',') || ' punti'
    || ', italiani ' || replace(printf('%+.1f', u.c_ita * 100), '.', ',') || ' punti' || case when u.rottura then
           case when u.motivo like '%CIN%' then '; sulla variazione pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
                else '; variazione non confrontabile per una rottura di serie' end else '' end
    || case when u.imputato then '; calcolata su valori imputati da Istat' else '' end
    || case when u.provvisorio then '; dati provvisori' else '' end || '.' as testo
from u
union all
select 2,
    'Dal ' || min(year)::int || ' gli stranieri danno il contributo maggiore in ' || count(*) filter (where c_stra > c_ita)
    || ' anni su ' || count(*)
    || case when exists (select 1 from a where imputato) then ' (anni senza valori imputati).' else '.' end
from ok having count(*) > 1
union all
select 3,
    'Variazione totale più alta nel ' || hi.year::int || ' (' || replace(printf('%+.0f', hi.tot * 100), '.', ',') || '%' || case when hi.rottura then ', rottura di serie' else '' end
    || '), più bassa nel ' || lo.year::int || ' (' || replace(printf('%+.0f', lo.tot * 100), '.', ',') || '%' || case when lo.rottura then ', rottura di serie' else '' end || ').'
from hi, lo where hi.year <> lo.year
```

<Osservazioni data={oss_storico_contributi}/>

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

```sql oss_presenze_residenza
-- Osservazioni sulle presenze di italiani e stranieri.
with a as (
    select year,
           max(nights) filter (where residenza = 'Stranieri') as stra,
           max(nights) filter (where residenza = 'Italiani') as ita,
           bool_or(is_total_series_break) as rottura
    from ${storico} group by year
),
u as (select * from a order by year desc limit 1),
p as (select * from a order by year asc limit 1),
b19 as (select * from a where year = 2019),
rot as (select count(*) as n from a where year > 2019 and rottura),
ms as (select year from a order by stra desc limit 1),
mi as (select year from a order by ita desc limit 1)
select 1 as ordine,
    'Gli stranieri fanno il ' || replace(printf('%.0f', u.stra / (u.stra + u.ita) * 100), '.', ',') || '%' || ' delle presenze nel ' || u.year::int
    || ', contro il ' || replace(printf('%.0f', b19.stra / (b19.stra + b19.ita) * 100), '.', ',') || '%' || ' nel 2019 e il ' || replace(printf('%.0f', p.stra / (p.stra + p.ita) * 100), '.', ',') || '%'
    || ' nel ' || p.year::int || '.' as testo
from u, p, b19
union all
select 2,
    'Rispetto al 2019 (pre-Covid): stranieri ' || replace(printf('%+.1f', (u.stra / b19.stra - 1) * 100), '.', ',') || '%' || ', italiani ' || replace(printf('%+.1f', (u.ita / b19.ita - 1) * 100), '.', ',') || '%'
    || case when rot.n > 0 then '; confronto non omogeneo (rotture di serie dopo il 2019).' else '.' end
from u, b19, rot where u.year > 2019
union all
select 3,
    'Massimo della serie: stranieri nel ' || ms.year::int || ', italiani nel ' || mi.year::int || '.'
from ms, mi
```

<Osservazioni data={oss_presenze_residenza}/>

Linee rosse: anni con rottura di serie nel totale (variazione non confrontabile). Area grigia: variazioni calcolate su valori imputati. Area ocra: dati provvisori.

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
