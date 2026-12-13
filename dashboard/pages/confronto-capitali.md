---
title: Confronto capitali
sidebar_position: 6
description: Roma a confronto con Parigi, Madrid, Berlino, Lisbona e Vienna (Eurostat) – presenze, numeri indice, quota straniera, permanenza media, passeggeri aerei.
---

```sql meta
select max(snapshot_date) as snapshot_date from (
    select snapshot_date from gold.mart_capitals_tourism
    union all select snapshot_date from gold.mart_capitals_air_passengers
)
```

<Alert status="warning">

**I territori non sono equivalenti.** Eurostat pubblica le presenze per città (Urban Audit), NUTS3, NUTS2 e paese, ma i confini cambiano da capitale a capitale: Roma città è il comune, Parigi NUTS3 è il comune (dipartimento 75), Madrid NUTS3 è l'intera Comunidad, Lisbona è la greater city o l'area metropolitana. La serie preferita sceglie per ogni capitale il territorio più vicino alla città. Confrontare soprattutto variazioni e numeri indice; i valori assoluti vanno letti con la tabella dei territori.

</Alert>

<ButtonGroup name=livello title="Territorio confrontato (un livello alla volta)">
    <ButtonGroupItem valueLabel="Serie preferita" value="preferita" color="primary" default/>
    <ButtonGroupItem valueLabel="Città (Urban Audit)" value="citta" color="primary"/>
    <ButtonGroupItem valueLabel="NUTS3" value="nuts3" color="primary"/>
    <ButtonGroupItem valueLabel="NUTS2 (regioni)" value="nuts2" color="primary"/>
    <ButtonGroupItem valueLabel="Paese" value="paese" color="primary"/>
</ButtonGroup>

```sql cap
-- Un solo livello alla volta (mai mescolati). Madrid città (dato Eurostat incoerente) è sempre esclusa.
-- Colore fisso per capitale (THEME.md): Roma 1, Parigi 2, Madrid 3, Berlino 4, Lisbona 5, Vienna 6.
select t.*,
    case when level = 'paese' then territory_description else capital end as nome,
    case when level = 'paese' then territory_description
         when equivalent_to_city then capital || ' (comune)'
         else capital || ' (' || regexp_replace(regexp_replace(regexp_replace(territory_description, ' = .*$', ''), ' [(].*$', ''), ' (di|de|of) [^ ]+$', '') || ')' end as etichetta,
    case capital when 'Roma' then 'serie-1' when 'Parigi' then 'serie-2' when 'Madrid' then 'serie-3' when 'Berlino' then 'serie-4' when 'Lisbona' then 'serie-5' when 'Vienna' then 'serie-6' else 'serie-grigio' end as colore,
    case capital when 'Roma' then 1 when 'Parigi' then 2 when 'Madrid' then 3 when 'Berlino' then 4 when 'Lisbona' then 5 when 'Vienna' then 6 else 7 end as ordine_capitale
from gold.mart_capitals_tourism t
where not is_excluded_from_comparison
  and case when coalesce(nullif('${inputs.livello}', ''), 'preferita') = 'preferita' then is_preferred_comparison else level = coalesce(nullif('${inputs.livello}', ''), 'preferita') end
order by year, ordine_capitale
```

```sql colori
select distinct nome, colore from ${cap}
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${cap} where is_provisional having count(*) > 0
```

```sql rotture
select year, string_agg(distinct nome || ': ' || case when series_break_reason like 'CIN%' then 'CIN' when series_break_reason like 'Lazio%' then 'discontinuità Lazio' when series_break_reason like 'Berlino%' then 'BER' when series_break_reason like 'Flag Eurostat b%' then 'flag b' else 'rottura' end, ', ') as etichetta
from ${cap} where is_series_break group by year
```

## Territori confrontati

```sql territori
select ordine_capitale, etichetta, territory_codes,
       case when coalesce(nullif('${inputs.livello}', ''), 'preferita') = 'preferita' then comparison_note else territory_description end as nota,
       equivalent_to_city
from ${cap} where year = (select max(year) from ${cap})
order by ordine_capitale
```

<DataTable data={territori} rows=10>
    <Column id=etichetta title="Territorio"/>
    <Column id=territory_codes title="Codice Eurostat"/>
    <Column id=nota title="Cosa copre" wrap=true/>
    <Column id=equivalent_to_city title="Coincide con il comune"/>
</DataTable>

```sql madrid
select any_value(quality_note) as nota from gold.mart_capitals_tourism where is_excluded_from_comparison
```

```sql oss_territori
-- Osservazioni sulla tabella dei territori.
with u as (select * from ${cap} where year = (select max(year) from ${cap}))
select 1 as ordine,
    'Coincidono con il comune: ' || string_agg(nome, ', ' order by ordine_capitale) || '.' as testo
from u where equivalent_to_city having count(*) > 0
union all
select 2,
    'Più ampi del comune: ' || string_agg(etichetta, ', ' order by ordine_capitale) || ': i valori assoluti non sono confrontabili con quelli dei comuni.'
from u where not equivalent_to_city and level <> 'paese' having count(*) > 0
union all
select 3, 'Livello paese: si confrontano i sei paesi, non le capitali.'
from u where level = 'paese' having count(*) > 0
union all
select 4, 'Madrid città (greater city ES001C) è esclusa da tutti i grafici perché il dato Eurostat è incoerente: ' || regexp_replace(nota, '^[^:]*: ', '')
from ${madrid} where nota is not null
```

<Osservazioni data={oss_territori}/>

## Presenze nell'ultimo anno

```sql barre
select etichetta, nights, year,
    case when capital = 'Roma' then 'Roma' else 'Altri territori' end as evidenza
from ${cap} where year = (select max(year) from ${cap})
order by nights desc
```

```sql titolo_barre
select 'Presenze negli esercizi ricettivi, ' || max(year)::int
    || case when bool_or(is_provisional) then ' (provvisorio)' else '' end
    || case when bool_or(is_series_break and capital = 'Roma') then ' – Roma: rottura CIN' else '' end as t
from ${cap} where year = (select max(year) from ${cap})
```

<BarChart
    data={barre}
    x=etichetta
    y=nights
    series=evidenza
    swapXY=true
    echartsOptions={{grid: {left: 24}}}
    sort=false
    yFmt='#,##0.0,,"mln"'
    labels=true
    stackTotalLabel=false
    title={titolo_barre.length ? titolo_barre[0].t : 'Presenze negli esercizi ricettivi'}
    seriesColors={{'Roma': 'serie-1', 'Altri territori': 'serie-grigio'}}
    chartAreaHeight=240
/>

```sql oss_presenze
-- Osservazioni sulle presenze dell'ultimo anno (con il territorio di ogni capitale).
with u as (select * from ${cap} where year = (select max(year) from ${cap})),
r as (select *, row_number() over (order by nights desc) as rk, count(*) over () as n from u),
roma as (select * from r where capital = 'Roma'),
primo as (select * from r where rk = 1),
altri as (select * from u where capital <> 'Roma' and nights_yoy_change is not null),
hi as (select * from altri order by nights_yoy_change desc limit 1),
lo as (select * from altri order by nights_yoy_change asc limit 1)
select 1 as ordine,
    'Nel ' || roma.year::int || ' ' || roma.etichetta || ' registra ' || (case when roma.nights >= 1e9 then replace(printf('%.2f', (roma.nights) / 1e9), '.', ',') || ' miliardi di' when roma.nights >= 1e6 then replace(printf('%.1f', (roma.nights) / 1e6), '.', ',') || ' milioni di' when roma.nights >= 1000 then (round(roma.nights)::bigint // 1000)::varchar || '.' || lpad((round(roma.nights)::bigint % 1000)::varchar, 3, '0') else round(roma.nights)::bigint::varchar end) || ' presenze: '
    || case when roma.rk = 1 then 'il valore più alto tra i ' || roma.n || ' territori confrontati'
            else roma.rk || 'º posto su ' || roma.n || '; primo ' || primo.etichetta || ' con ' || (case when primo.nights >= 1e9 then replace(printf('%.2f', (primo.nights) / 1e9), '.', ',') || ' miliardi' when primo.nights >= 1e6 then replace(printf('%.1f', (primo.nights) / 1e6), '.', ',') || ' milioni' when primo.nights >= 1000 then (round(primo.nights)::bigint // 1000)::varchar || '.' || lpad((round(primo.nights)::bigint % 1000)::varchar, 3, '0') else round(primo.nights)::bigint::varchar end) end
    || '.' as testo
from roma, primo
union all
select 2,
    roma.nome || ': ' || (replace(printf('%+.1f', (roma.nights_yoy_change) * 100), '.', ',') || '%') || ' sull''anno prima'
    || case when roma.is_series_break and roma.series_break_reason like 'CIN%' then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
            when roma.is_series_break then ', con una rottura di serie' else '' end
    || '; tra gli altri territori la variazione più alta è di ' || hi.nome || ' (' || (replace(printf('%+.1f', (hi.nights_yoy_change) * 100), '.', ',') || '%') || '), la più bassa di '
    || lo.nome || ' (' || (replace(printf('%+.1f', (lo.nights_yoy_change) * 100), '.', ',') || '%') || ').'
from roma, hi, lo where hi.nome <> lo.nome
union all
select 3,
    'Territori più ampi del comune: ' || string_agg(etichetta, ', ' order by ordine_capitale) || '; il confronto dei valori assoluti va letto con cautela.'
from u where not equivalent_to_city and level <> 'paese' having count(*) > 0
union all
select 4, 'Dati ' || max(year)::int || ' provvisori (ultimo anno pubblicato da Eurostat).'
from u where is_provisional having count(*) > 0
```

<Osservazioni data={oss_presenze}/>

## Crescita cumulata delle presenze

```sql base_indice
select 'Numero indice delle presenze (' || min(index_base_year)::int || ' = 100)' as t, min(index_base_year)::int as base from ${cap}
```

<LineChart
    data={cap}
    x=year
    y=nights_index
    series=nome
    xFmt="0"
    yFmt="0"
    markers=true
    title={base_indice.length ? base_indice[0].t : 'Numero indice delle presenze'}
    seriesColors={Object.fromEntries(colori.map(d => [d.nome, d.colore]))}
>
    <ReferenceLine y=100 color="base-content-muted"/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_indice
-- Osservazioni sui numeri indice (stesso livello e stessa base per tutte le capitali).
with c as (select * from ${cap} where nights_index is not null),
u as (select * from c where year = (select max(year) from c)),
b as (select min(index_base_year)::int as base from c),
ok as (select * from u where not index_crosses_break),
hi as (select * from ok order by nights_index desc limit 1),
lo as (select * from ok order by nights_index asc limit 1)
select 1 as ordine,
    'Nel ' || hi.year::int || ', tra i territori con indice confrontabile, la crescita più alta dal ' || b.base || ' è di ' || hi.nome
    || ' (' || printf('%.0f', (hi.nights_index)) || '), la più bassa di ' || lo.nome || ' (' || printf('%.0f', (lo.nights_index)) || ').' as testo
from hi, lo, b where hi.nome <> lo.nome and hi.year > b.base
union all
select 2,
    'Indice non confrontabile nel ' || max(u.year)::int || ' per ' || string_agg(u.nome || ' (' || printf('%.0f', (u.nights_index)) || ')', ', ')
    || ': tra la base e l''ultimo anno cade una rottura di serie ('
    || (select string_agg(distinct case when x.series_break_reason like 'CIN%' then 'CIN' when x.series_break_reason like 'Lazio%' then 'discontinuità Lazio' when x.series_break_reason like 'Berlino%' then 'BER' when x.series_break_reason like 'Flag Eurostat b%' then 'flag b' else 'rottura' end || ' ' || x.year::int, ', ')
        from c x, b where x.is_series_break and x.year > b.base and x.capital in (select capital from u where index_crosses_break)) || ').'
from u where u.index_crosses_break having count(*) > 0
union all
select 3,
    'Sopra il livello ' || b.base || ': ' || count(*) filter (where ok.nights_index > 100) || ' territori confrontabili su ' || count(*) || '.'
from ok, b group by b.base having count(*) > 1
```

<Osservazioni data={oss_indice}/>

## Quota delle presenze straniere

<LineChart
    data={cap}
    x=year
    y=foreign_share
    series=nome
    xFmt="0"
    yFmt="0%"
    markers=true
    title="Presenze di non residenti sul totale"
    seriesColors={Object.fromEntries(colori.map(d => [d.nome, d.colore]))}
>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_stranieri
-- Osservazioni sulla quota straniera.
with c as (select * from ${cap} where foreign_share is not null),
u as (select * from c where year = (select max(year) from c)),
b as (select min(index_base_year)::int as base from c),
d as (
    select u.*, p.foreign_share as quota_base,
           exists (select 1 from c x where x.capital = u.capital and x.is_series_break and x.year > b.base) as rottura
    from u, b join c p on p.year = b.base
    where p.capital = u.capital
),
hi as (select * from u order by foreign_share desc limit 1),
lo as (select * from u order by foreign_share asc limit 1),
roma as (select * from d where capital = 'Roma'),
su as (select * from d order by foreign_share - quota_base desc limit 1)
select 1 as ordine,
    'Nel ' || hi.year::int || ' quota straniera più alta: ' || hi.etichetta || ', ' || (replace(printf('%.0f', (hi.foreign_share) * 100), '.', ',') || '%') || '; più bassa: '
    || lo.etichetta || ', ' || (replace(printf('%.0f', (lo.foreign_share) * 100), '.', ',') || '%') || '.' as testo
from hi, lo where hi.nome <> lo.nome
union all
select 2,
    roma.nome || ': ' || (replace(printf('%.0f', (roma.foreign_share) * 100), '.', ',') || '%') || ' nel ' || roma.year::int || ', contro ' || (replace(printf('%.0f', (roma.quota_base) * 100), '.', ',') || '%') || ' nel ' || b.base
    || ' (' || (replace(printf('%+.1f', (roma.foreign_share - roma.quota_base) * 100), '.', ',') || ' punti') || ')'
    || case when roma.rottura then '; nel periodo cade la rottura CIN.' else '.' end
from roma, b where roma.year > b.base
union all
select 3,
    'Aumento più forte dal ' || b.base || ': ' || su.nome || ' (' || (replace(printf('%+.1f', (su.foreign_share - su.quota_base) * 100), '.', ',') || ' punti')
    || case when su.rottura then ', periodo con rottura di serie' else '' end || ').'
from su, b where su.year > b.base
```

<Osservazioni data={oss_stranieri}/>

## Permanenza media

```sql perm
-- Arrivi solo per NUTS2 e paese: con gli altri livelli si mostrano le NUTS2.
select t.*,
    case when level = 'paese' then territory_description else capital end as nome,
    case when level = 'paese' then territory_description
         else capital || ' (' || regexp_replace(regexp_replace(regexp_replace(territory_description, ' = .*$', ''), ' [(].*$', ''), ' (di|de|of) [^ ]+$', '') || ')' end as etichetta,
    case capital when 'Roma' then 'serie-1' when 'Parigi' then 'serie-2' when 'Madrid' then 'serie-3' when 'Berlino' then 'serie-4' when 'Lisbona' then 'serie-5' when 'Vienna' then 'serie-6' else 'serie-grigio' end as colore
from gold.mart_capitals_tourism t
where level = case when coalesce(nullif('${inputs.livello}', ''), 'preferita') = 'paese' then 'paese' else 'nuts2' end
  and average_stay is not null
order by year
```

```sql colori_perm
select distinct nome, colore from ${perm}
```

```sql rotture_perm
select year, string_agg(distinct nome || ': ' || case when series_break_reason like 'CIN%' then 'CIN' when series_break_reason like 'Lazio%' then 'discontinuità Lazio' when series_break_reason like 'Berlino%' then 'BER' when series_break_reason like 'Flag Eurostat b%' then 'flag b' else 'rottura' end, ', ') as etichetta
from ${perm} where is_series_break and year >= 2015 group by year
```

```sql provvisori_perm
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${perm} where is_provisional having count(*) > 0
```

```sql perm_15
select * from ${perm} where year >= 2015
```

{#if inputs.livello !== 'nuts2' && inputs.livello !== 'paese'}
<Note>Eurostat non pubblica gli arrivi per città e NUTS3: la permanenza media (presenze / arrivi) qui è quella delle regioni NUTS2 (Lazio, Île-de-France, Comunidad de Madrid, Berlino, area metropolitana di Lisbona, Vienna), anche con gli altri livelli scelti.</Note>
{/if}

<LineChart
    data={perm_15}
    x=year
    y=average_stay
    series=nome
    xFmt="0"
    yFmt="0.0"
    markers=true
    title="Permanenza media (notti), dal 2015"
    seriesColors={Object.fromEntries(colori_perm.map(d => [d.nome, d.colore]))}
>
    <ReferenceArea data={provvisori_perm} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture_perm} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_perm
-- Osservazioni sulla permanenza media (NUTS2 o paese).
with u as (select * from ${perm} where year = (select max(year) from ${perm})),
hi as (select * from u order by average_stay desc limit 1),
lo as (select * from u order by average_stay asc limit 1),
roma as (select * from u where capital = 'Roma'),
r19 as (select * from ${perm} where capital = 'Roma' and year = 2019),
rb as (select string_agg(year::int || ' ' || case when series_break_reason like 'CIN%' then 'CIN' when series_break_reason like 'Lazio%' then 'discontinuità Lazio' when series_break_reason like 'Berlino%' then 'BER' when series_break_reason like 'Flag Eurostat b%' then 'flag b' else 'rottura' end, ', ' order by year) as l from ${perm} where capital = 'Roma' and is_series_break and year > 2019)
select 1 as ordine,
    'Nel ' || hi.year::int || ' permanenza più lunga: ' || hi.etichetta || ', ' || replace(printf('%.1f', (hi.average_stay)), '.', ',') || ' notti; più breve: '
    || lo.etichetta || ', ' || replace(printf('%.1f', (lo.average_stay)), '.', ',') || '.' as testo
from hi, lo where hi.nome <> lo.nome
union all
select 2,
    roma.etichetta || ': ' || replace(printf('%.1f', (roma.average_stay)), '.', ',') || ' notti, contro ' || replace(printf('%.1f', (r19.average_stay)), '.', ',') || ' nel 2019'
    || coalesce('; confronto non omogeneo per le rotture di serie (' || rb.l || ').', '.')
from roma, r19, rb
union all
select 3, 'I territori NUTS2 non sono equivalenti: Lazio, Île-de-France e Comunidad de Madrid sono regioni, Berlino e Vienna le città.'
from u where level = 'nuts2' having count(*) > 0
```

<Osservazioni data={oss_perm}/>

## Passeggeri aerei

<ButtonGroup name=periodo title="Periodo">
    <ButtonGroupItem valueLabel="Annuale (dal 2008)" value="anno" color="primary" default/>
    <ButtonGroupItem valueLabel="Mensile (dal 2023)" value="mese" color="primary"/>
</ButtonGroup>

```sql aerei
-- Passeggeri trasportati (arrivi + partenze), aeroporti della capitale sommati. Indice: 2019 = 100
-- (mensile: stesso mese del 2019). Mensile dal 2023 per leggibilità.
select a.*, capital as nome, case capital when 'Roma' then 'serie-1' when 'Parigi' then 'serie-2' when 'Madrid' then 'serie-3' when 'Berlino' then 'serie-4' when 'Lisbona' then 'serie-5' when 'Vienna' then 'serie-6' else 'serie-grigio' end as colore,
    make_date(year::int, coalesce(month, 1)::int, 1) as data
from gold.mart_capitals_air_passengers a
where period_type = coalesce(nullif('${inputs.periodo}', ''), 'anno')
  and (period_type = 'anno' or year >= 2023)
order by data
```

```sql colori_aerei
select distinct nome, colore from ${aerei}
```

```sql rotture_aerei
select year, 'Berlino: BER' as etichetta from ${aerei} where is_series_break and period_type = 'anno'
```

```sql provvisori_aerei
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${aerei} where is_provisional and period_type = 'anno' having count(*) > 0
```

```sql var_ultimo_anno
select nome, passengers_yoy_change, year from ${aerei}
where period_type = 'anno' and year = (select max(year) from ${aerei})
order by passengers_yoy_change desc
```

{#if inputs.periodo === 'mese'}

<LineChart
    data={aerei}
    x=data
    y=passengers_index
    series=nome
    xFmt="mmm yy"
    yFmt="0"
    title="Indice dei passeggeri (stesso mese 2019 = 100)"
    seriesColors={Object.fromEntries(colori_aerei.map(d => [d.nome, d.colore]))}
>
    <ReferenceLine y=100 color="base-content-muted"/>
</LineChart>

<LineChart
    data={aerei}
    x=data
    y=passengers_yoy_change
    series=nome
    xFmt="mmm yy"
    yFmt="+0%;-0%"
    title="Variazione sullo stesso mese dell'anno prima"
    seriesColors={Object.fromEntries(colori_aerei.map(d => [d.nome, d.colore]))}
/>


{:else}

<LineChart
    data={aerei}
    x=year
    y=passengers_index
    series=nome
    xFmt="0"
    yFmt="0"
    title="Indice dei passeggeri (2019 = 100)"
    seriesColors={Object.fromEntries(colori_aerei.map(d => [d.nome, d.colore]))}
>
    <ReferenceLine y=100 color="base-content-muted"/>
    <ReferenceArea data={provvisori_aerei} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture_aerei} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

<BarChart
    data={var_ultimo_anno}
    x=nome
    y=passengers_yoy_change
    series=nome
    sort=false
    yFmt="+0.0%;-0.0%"
    labels=true
    title="Variazione annua dei passeggeri, ultimo anno"
    seriesColors={Object.fromEntries(colori_aerei.map(d => [d.nome, d.colore]))}
    legend=false
/>


{/if}

```sql oss_aerei
-- Osservazioni sui passeggeri (annuale o mensile, secondo il periodo scelto).
with a as (select * from ${aerei}),
ann as (select * from a where period_type = 'anno'),
ua as (select * from ann where year = (select max(year) from ann)),
roma_a as (select * from ua where capital = 'Roma'),
hi as (select * from ua order by passengers_index desc limit 1),
lo as (select * from ua order by passengers_index asc limit 1),
gy as (select * from ua order by passengers_yoy_change desc limit 1),
ly as (select * from ua order by passengers_yoy_change asc limit 1),
men as (select * from a where period_type = 'mese'),
ultimi as (select capital, max(data) as ultimo from men group by capital),
roma_m as (select m.* from men m join ultimi u on u.capital = m.capital and u.ultimo = m.data where m.capital = 'Roma'),
comune as (select min(ultimo) as d from ultimi),
mc as (select m.* from men m, comune where m.data = comune.d and m.passengers_index is not null),
mhi as (select * from mc order by passengers_index desc limit 1),
mlo as (select * from mc order by passengers_index asc limit 1)
select 1 as ordine,
    'Nel ' || roma_a.year::int || ' gli ' || roma_a.territory_description || ' hanno avuto ' || (case when roma_a.passengers >= 1e9 then replace(printf('%.2f', (roma_a.passengers) / 1e9), '.', ',') || ' miliardi di' when roma_a.passengers >= 1e6 then replace(printf('%.1f', (roma_a.passengers) / 1e6), '.', ',') || ' milioni di' when roma_a.passengers >= 1000 then (round(roma_a.passengers)::bigint // 1000)::varchar || '.' || lpad((round(roma_a.passengers)::bigint % 1000)::varchar, 3, '0') else round(roma_a.passengers)::bigint::varchar end) || ' passeggeri, '
    || (replace(printf('%+.1f', (roma_a.passengers_yoy_change) * 100), '.', ',') || '%') || ' sull''anno prima; indice ' || printf('%.0f', (roma_a.passengers_index)) || ' (2019 = 100)'
    || case when roma_a.is_provisional then '; dato provvisorio.' else '.' end as testo
from roma_a
union all
select 2,
    'Sopra il livello 2019: ' || (select count(*) from ua where passengers_index > 100) || ' capitali su ' || (select count(*) from ua)
    || '; indice più alto ' || hi.nome || ' (' || printf('%.0f', (hi.passengers_index)) || '), più basso ' || lo.nome || ' (' || printf('%.0f', (lo.passengers_index)) || ').'
from hi, lo
union all
select 3,
    'Crescita più alta sull''anno prima: ' || gy.nome || ' (' || (replace(printf('%+.1f', (gy.passengers_yoy_change) * 100), '.', ',') || '%') || '), più bassa: ' || ly.nome
    || ' (' || (replace(printf('%+.1f', (ly.passengers_yoy_change) * 100), '.', ',') || '%') || ').'
from gy, ly where gy.nome <> ly.nome
union all
select 4, 'Berlino: rottura di serie nel 2020 (apertura di BER, chiusura di Tegel); il totale della città, che somma gli aeroporti, resta confrontabile.'
from ann where capital = 'Berlino' and is_series_break having count(*) > 0
union all
select 1,
    'Ultimo mese per Roma, ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][roma_m.month::int] || ' ' || roma_m.year::int || ': ' || (case when roma_m.passengers >= 1e9 then replace(printf('%.2f', (roma_m.passengers) / 1e9), '.', ',') || ' miliardi di' when roma_m.passengers >= 1e6 then replace(printf('%.1f', (roma_m.passengers) / 1e6), '.', ',') || ' milioni di' when roma_m.passengers >= 1000 then (round(roma_m.passengers)::bigint // 1000)::varchar || '.' || lpad((round(roma_m.passengers)::bigint % 1000)::varchar, 3, '0') else round(roma_m.passengers)::bigint::varchar end) || ' passeggeri, '
    || (replace(printf('%+.1f', (roma_m.passengers_yoy_change) * 100), '.', ',') || '%') || ' sullo stesso mese dell''anno prima, indice ' || printf('%.0f', (roma_m.passengers_index)) || ' (stesso mese 2019 = 100).'
from roma_m
union all
select 2,
    'Ultimo mese disponibile per tutte le capitali, ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][month(mhi.data)::int] || ' ' || year(mhi.data)::int || ': indice più alto '
    || mhi.nome || ' (' || printf('%.0f', (mhi.passengers_index)) || '), più basso ' || mlo.nome || ' (' || printf('%.0f', (mlo.passengers_index)) || ').'
from mhi, mlo where mhi.nome <> mlo.nome
union all
select 3,
    'L''ultimo mese pubblicato cambia da paese a paese: ' || string_agg(capital || ' ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][month(ultimo)::int] || ' ' || year(ultimo)::int, ', ' order by ultimo, capital) || '.'
from ultimi having count(*) > 0
```

<Osservazioni data={oss_aerei}/>

<Note>Passeggeri trasportati (arrivi + partenze, voli nazionali e internazionali) negli aeroporti della capitale: Roma Fiumicino + Ciampino, Parigi Charles de Gaulle + Orly, Berlino Schönefeld/BER + Tegel (fino al 2020), Madrid-Barajas, Lisbona, Vienna-Schwechat. Linea rossa: rottura di serie (BER 2020); area ocra: ultimo anno, provvisorio.</Note>

---

Linee rosse sui grafici delle presenze: rotture di serie (Roma 2025: dal 2025 Istat include le locazioni non imprenditoriali, CIN; Lazio 2022; flag Eurostat b nel 2012 per NUTS2 e paesi). Area ocra: ultimo anno pubblicato, provvisorio. I valori Eurostat possono differire dalle statistiche nazionali o cittadine (per esempio Vienna 2025 −2,9% rispetto a Statistik Austria), mentre le variazioni sono confrontabili.

Fonte: Eurostat (CC BY 4.0), tour_occ_ninc, tour_occ_nin3, tour_occ_nin2, tour_occ_arn2, tour_occ_ninat, tour_occ_arnat, avia_paoa. Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
