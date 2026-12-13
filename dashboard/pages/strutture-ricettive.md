---
title: Dove dormono i turisti
sidebar_position: 4
description: Presenze per cluster ricettivo, crescita cumulata, contributi e specializzazione per mercato (provincia di Roma).
---

```sql meta
select greatest(
    (select max(snapshot_date) from gold.mart_accommodation_clusters),
    (select max(snapshot_date) from gold.mart_cluster_market_specialization)
) as snapshot_date
```

<Note>Solo provincia di Roma: per il comune Istat pubblica solo alberghiero / extra-alberghiero (vedi le altre pagine).</Note>

<ButtonGroup name=residenza title="Residenza">
    <ButtonGroupItem valueLabel="Totale" value="totale" color="primary" default/>
    <ButtonGroupItem valueLabel="Italiani" value="italiani" color="primary"/>
    <ButtonGroupItem valueLabel="Stranieri" value="stranieri" color="primary"/>
</ButtonGroup>

```sql cluster
select year, cluster, accommodation_macro, nights, arrivals, average_stay, cluster_share,
       nights_index, index_crosses_break, index_break_reason, cluster_growth_rate, total_growth_rate,
       growth_contribution, is_series_break, series_break_reason, is_total_series_break,
       is_imputed, is_change_imputed, is_provisional,
       '''' || lpad((year::int % 100)::varchar, 2, '0') as anno,
       case cluster when '4-5 stelle' then 1 when '1-3 stelle' then 2 when 'locazioni' then 3
                    when 'open-air' then 4 else 5 end as ordine
from gold.mart_accommodation_clusters
where territory_code = '058' and residence_group = '${inputs.residenza}'
order by year, ordine
```

```sql ultimo
select c.year, c.cluster, c.cluster_share, c.nights_index, c.is_provisional
from ${cluster} c
where c.year = (select max(year) from ${cluster})
order by c.cluster_share desc
```

```sql sintesi
-- Anno di confronto per la crescita cumulata: ultimo anno in cui nessun indice attraversa una rottura di serie.
with confronto as (
    select max(year) as anno from ${cluster}
    where year >= 2019 and year not in (select year from ${cluster} where index_crosses_break)
)
select
    (select year from ${ultimo} limit 1) as anno,
    (select cluster from ${ultimo} order by cluster_share desc limit 1) as primo_cluster,
    (select cluster_share from ${ultimo} order by cluster_share desc limit 1) as prima_quota,
    (select cluster from ${cluster} where year = (select anno from confronto) order by nights_index desc nulls last limit 1) as cluster_crescita,
    (select nights_index from ${cluster} where year = (select anno from confronto) order by nights_index desc nulls last limit 1) as indice_crescita,
    (select anno from confronto) as anno_confronto
```

Nel <Value data={sintesi} column=anno fmt="0"/> il cluster <Value data={sintesi} column=primo_cluster/> raccoglie il <Value data={sintesi} column=prima_quota fmt="0%"/> delle presenze; fino al <Value data={sintesi} column=anno_confronto fmt="0"/> (ultimo anno con indici tutti confrontabili) il cluster cresciuto di più dal 2019 è <Value data={sintesi} column=cluster_crescita/> (indice <Value data={sintesi} column=indice_crescita fmt="0"/>, 2019 = 100).

```sql rotture
select year, '''' || lpad((year::int % 100)::varchar, 2, '0') as anno, string_agg(distinct
    case when series_break_reason like 'CIN%' then 'CIN'
         when series_break_reason like 'Riclass%' then 'riclassificazione'
         when series_break_reason like 'B&B%' then 'B&B separati'
         else 'rottura' end, ', ') as etichetta
from ${cluster}
where is_series_break
group by year, anno
```

```sql imputati
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${cluster} where is_imputed having count(*) > 0
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${cluster} where is_provisional having count(*) > 0
```

```sql imputati_cat
-- Stessi intervalli per i grafici a barre (asse per categorie: estremi = etichette degli anni).
select '''' || lpad((min(year)::int % 100)::varchar, 2, '0') as inizio, '''' || lpad((max(year)::int % 100)::varchar, 2, '0') as fine from ${cluster} where is_imputed having count(*) > 0
```

```sql provvisori_cat
select '''' || lpad((min(year)::int % 100)::varchar, 2, '0') as inizio, '''' || lpad((max(year)::int % 100)::varchar, 2, '0') as fine from ${cluster} where is_provisional having count(*) > 0
```

## Presenze per cluster ricettivo

<BarChart
    data={cluster}
    x=anno
    y=nights
    series=cluster
    sort=false
    yFmt='#,##0.0,,"mln"'
    title="Presenze per cluster"
    seriesColors={{'4-5 stelle': 'serie-3', '1-3 stelle': 'serie-4', 'locazioni': 'serie-5', 'open-air': 'serie-6', 'collettivo': 'serie-7'}}
>
    <ReferenceArea data={imputati_cat} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori_cat} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=anno label=etichetta color="negative" hideValue=true/>
</BarChart>

```sql oss_cluster
-- Osservazioni sulle presenze per cluster (residenza scelta).
with c as (select * from ${cluster}),
u as (select * from c where year = (select max(year) from c)),
b19 as (select * from c where year = 2019),
d as (
    select u.cluster, u.cluster_share - b.cluster_share as dq, u.is_series_break, u.series_break_reason
    from u join b19 b on b.cluster = u.cluster
),
top as (select * from u order by cluster_share desc limit 1),
gain as (select * from d order by dq desc limit 1),
loss as (select * from d order by dq asc limit 1),
cr as (select * from u where cluster_growth_rate is not null order by cluster_growth_rate desc limit 1),
tot as (
    select sum(nights) as n, any_value(total_growth_rate) as g, bool_or(is_total_series_break) as rottura,
           bool_or(is_total_series_break and series_break_reason like '%CIN%') as cin, bool_or(is_provisional) as provv
    from u
)
select 1 as ordine,
    'Nel ' || top.year::int || ' il primo cluster è ' || top.cluster || ' con il ' || replace(printf('%.0f', top.cluster_share * 100), '.', ',') || '%' || ' delle presenze; il totale è '
    || (case when tot.n >= 1e6 then replace(printf('%.1f', tot.n / 1e6), '.', ',') || ' milioni' when tot.n >= 1000 then (round(tot.n)::bigint // 1000)::varchar || '.' || lpad((round(tot.n)::bigint % 1000)::varchar, 3, '0') else round(tot.n)::bigint::varchar end) || ', ' || replace(printf('%+.1f', tot.g * 100), '.', ',') || '%' || ' sull''anno prima'
    || case when tot.rottura then case when tot.cin then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)' else ', con una rottura di serie' end else '' end
    || case when tot.provv then '; dati provvisori.' else '.' end as testo
from top, tot
union all
select 2,
    'Dal 2019 guadagna più quota ' || gain.cluster || ' (' || replace(printf('%+.1f', gain.dq * 100), '.', ',') || ' punti' || case when gain.is_series_break and gain.series_break_reason like '%CIN%' then ', comprende l''effetto CIN sulle locazioni' when gain.is_series_break then ', con una rottura di serie' else '' end || '), ne perde di più '
    || loss.cluster || ' (' || replace(printf('%+.1f', loss.dq * 100), '.', ',') || ' punti' || ').'
from gain, loss, top where gain.cluster <> loss.cluster and top.year > 2019
union all
select 3,
    'Crescita più alta sull''anno prima: ' || cr.cluster || ' (' || replace(printf('%+.1f', cr.cluster_growth_rate * 100), '.', ',') || '%' || case when cr.is_series_break and cr.series_break_reason like '%CIN%' then ', comprende l''effetto CIN sulle locazioni' when cr.is_series_break then ', con una rottura di serie' else '' end || ').'
from cr
```

<Osservazioni data={oss_cluster}/>

Cluster: 4-5 stelle; 1-3 stelle (comprese le RTA); locazioni (alloggi in affitto e B&B); open-air (campeggi e villaggi); collettivo (agriturismi, ostelli, case per ferie, altri esercizi). Prima del 2011 i B&B sono nel cluster collettivo; dal 2025 le locazioni includono gli alloggi non imprenditoriali (CIN).

## Crescita cumulata (2019 = 100)

<LineChart
    data={cluster}
    x=year
    y=nights_index
    series=cluster
    xFmt="0"
    yFmt="0"
    markers=true
    title="Numero indice delle presenze per cluster"
    seriesColors={{'4-5 stelle': 'serie-3', '1-3 stelle': 'serie-4', 'locazioni': 'serie-5', 'open-air': 'serie-6', 'collettivo': 'serie-7'}}
>
    <ReferenceLine y=100 color="base-content-muted"/>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_indice_cluster
-- Osservazioni sulla crescita cumulata (indice 2019 = 100).
with c as (select * from ${cluster} where nights_index is not null),
u as (select * from c where year = (select max(year) from c)),
conf as (
    select max(year) as anno from ${cluster}
    where year > 2019 and year not in (select year from ${cluster} where index_crosses_break)
),
uc as (select * from u where not index_crosses_break),
hi as (select * from uc order by nights_index desc limit 1),
lo as (select * from uc order by nights_index asc limit 1),
nb as (select string_agg(cluster, ', ') as nomi, count(*) as k from u where index_crosses_break),
cc as (select c.* from c, conf where c.year = conf.anno order by c.nights_index desc limit 1),
ultimo as (select max(year) as anno from c)
select 1 as ordine,
    'Nel ' || hi.year::int || ' ' || (select count(*) from uc where nights_index > 100) || ' cluster confrontabili su '
    || (select count(*) from uc) || ' sono sopra il livello 2019; indice più alto: ' || hi.cluster || ' (' || printf('%.0f', hi.nights_index)
    || '), più basso: ' || lo.cluster || ' (' || printf('%.0f', lo.nights_index) || ').' as testo
from hi, lo where hi.year > 2019
union all
select 2,
    'Indice non confrontabile nel ' || (select anno from ultimo)::int || ' per: ' || nb.nomi || ' (rottura di serie dopo il 2019).'
from nb where nb.k > 0
union all
select 3,
    'Nell''ultimo anno con tutti gli indici confrontabili (' || cc.year::int || ') il cluster cresciuto di più dal 2019 è '
    || cc.cluster || ' (' || printf('%.0f', cc.nights_index) || ').'
from cc, ultimo where cc.year <> ultimo.anno
```

<Osservazioni data={oss_indice_cluster}/>

```sql indici_non_confrontabili
select cluster, string_agg(year::int::varchar, ', ' order by year) as anni, any_value(index_break_reason) as esempio_motivo
from ${cluster}
where index_crosses_break
group by cluster
order by cluster
```

{#if indici_non_confrontabili.length > 0}
<Note>

**Indice non confrontabile** quando tra il 2019 e l'anno della riga cade una rottura di serie del cluster: tutti gli anni prima del 2015 (riclassificazione) e le locazioni nel 2025 (CIN).

<DataTable data={indici_non_confrontabili} rows=10>
    <Column id=cluster title="Cluster"/>
    <Column id=anni title="Anni non confrontabili"/>
</DataTable>

</Note>
{/if}

## Contributo dei cluster alla crescita

```sql contributi
select * from ${cluster} where year >= 2016
```

```sql rotture_totale
select distinct '''' || lpad((year::int % 100)::varchar, 2, '0') as anno from ${cluster} where is_total_series_break and year >= 2016
```

<BarChart
    data={contributi}
    x=anno
    y=growth_contribution
    series=cluster
    sort=false
    yFmt="+0%;-0%"
    title="Contributo di ciascun cluster alla variazione annua delle presenze (dal 2016)"
    seriesColors={{'4-5 stelle': 'serie-3', '1-3 stelle': 'serie-4', 'locazioni': 'serie-5', 'open-air': 'serie-6', 'collettivo': 'serie-7'}}
>
    <ReferenceArea data={provvisori_cat} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture_totale} x=anno color="negative" hideValue=true/>
</BarChart>

```sql oss_contributi_cluster
-- Osservazioni sul contributo dei cluster alla variazione annua.
with c as (select * from ${contributi} where growth_contribution is not null),
ua as (select max(year) as anno from c),
u as (select c.* from c, ua where c.year = ua.anno),
top as (select * from u order by growth_contribution desc limit 1),
topok as (select * from u where not is_series_break order by growth_contribution desc limit 1),
p as (select c.* from c, ua where c.year = ua.anno - 1),
ptop as (select * from p order by growth_contribution desc limit 1)
select 1 as ordine,
    'Nel ' || top.year::int || ' (variazione totale ' || replace(printf('%+.1f', top.total_growth_rate * 100), '.', ',') || '%' || ') il contributo maggiore è di ' || top.cluster
    || ' (' || replace(printf('%+.1f', top.growth_contribution * 100), '.', ',') || ' punti' || case when top.is_series_break and top.series_break_reason like '%CIN%' then ', comprende l''effetto CIN sulle locazioni' when top.is_series_break then ', con una rottura di serie' else '' end || ').' as testo
from top
union all
select 2,
    case when topok.growth_contribution < 0 then 'I cluster senza rottura di serie sono tutti in calo; il calo minore è di ' else 'Tra i cluster senza rottura di serie il contributo maggiore è di ' end || topok.cluster || ' (' || replace(printf('%+.1f', topok.growth_contribution * 100), '.', ',') || ' punti' || ').'
from topok, top where top.is_series_break and topok.cluster <> top.cluster
union all
select 3,
    'Nel ' || ptop.year::int || ' (variazione totale ' || replace(printf('%+.1f', ptop.total_growth_rate * 100), '.', ',') || '%' || ') il contributo maggiore era di ' || ptop.cluster
    || ' (' || replace(printf('%+.1f', ptop.growth_contribution * 100), '.', ',') || ' punti' || ').'
from ptop
```

<Osservazioni data={oss_contributi_cluster}/>

La somma dei contributi è la variazione totale. Dal 2016 per evitare la riclassificazione del 2015 e i valori imputati 2009–2014. La linea rossa segna il 2025: il contributo delle locazioni comprende l'effetto CIN e non è crescita reale.

## Specializzazione dei comparti per mercato

```sql anni_spec
-- Opzione 0 = ultimo anno disponibile, selezionata all'avvio (vedi crescita-mercati.md).
select 0 as value, 'Ultimo disponibile (' || printf('%d', cast(max(year) as bigint)) || ')' as label, 0 as ordine
from gold.mart_cluster_market_specialization
union all
select distinct year, printf('%d', cast(year as bigint)), 3000 - year from gold.mart_cluster_market_specialization
```

<Dropdown data={anni_spec} name=anno_spec value=value label=label order=ordine title="Anno" defaultValue={0}/>

```sql anno_spec_sel
select case when ${inputs.anno_spec.value} = 0 then max(year) else ${inputs.anno_spec.value} end as year
from gold.mart_cluster_market_specialization
```

<Dropdown name=mercati_spec title="Mercati" defaultValue="paesi">
    <DropdownOption value="paesi" valueLabel="Italiani, stranieri e primi 20 paesi esteri"/>
    <DropdownOption value="regioni" valueLabel="Regioni italiane di residenza (dettaglio)"/>
</Dropdown>

```sql spec
with base as (
    select *,
        row_number() over (partition by accommodation_group order by market_total_nights desc) as rango
    from gold.mart_cluster_market_specialization
    where territory_code = '058' and year = (select year from ${anno_spec_sel})
      and market_code <> 'WORLD'
      and case when '${inputs.mercati_spec.value}' = 'regioni' then market_level = 'regione_dettaglio'
               else market_level in ('aggregato', 'paese') end
)
select market_name, accommodation_group, specialization_index, market_share_in_group, group_share_in_market,
       market_total_nights, has_suppressed_value, is_series_break, series_break_reason, is_provisional,
       case accommodation_group when '4-5 stelle' then 1 when '1-3 stelle' then 2 when 'alloggi in affitto' then 3
            when 'altri extra-alberghieri' then 4 else 5 end as ordine_gruppo
from base
where market_level <> 'paese' or rango <= 20
order by market_total_nights desc, ordine_gruppo
```

```sql spec_top
select market_name, accommodation_group, specialization_index from ${spec}
where specialization_index is not null and market_name not in ('Italia', 'Totale paesi esteri')
order by specialization_index desc limit 1
```

Nel <Value data={anno_spec_sel} column=year fmt="0"/> la specializzazione più forte è di <Value data={spec_top} column=market_name/> nel comparto <Value data={spec_top} column=accommodation_group/>: la sua quota nel comparto è <Value data={spec_top} column=specialization_index fmt="0.0"/> volte la sua quota sul totale delle presenze.

<Heatmap
    data={spec}
    x=accommodation_group
    y=market_name
    value=specialization_index
    valueFmt="0.00"
    xSort=ordine_gruppo
    ySort=market_total_nights
    ySortOrder=desc
    colorScale=diverging
    min=0
    max=2
    title="Indice di specializzazione (1 = in linea con la media; sopra 1 = mercato sovrarappresentato)"
    cellHeight=24
/>

<Note>

Scala divergente: blu = mercato sottorappresentato nel comparto, rosso = sovrarappresentato; valori sopra 2 hanno il colore pieno. Fonte: file provinciale Istat per provenienza (dal 2019), unico dato che incrocia paese e tipologia, con 5 gruppi: **non coincidono con i cluster** sopra ("alloggi in affitto" non comprende i B&B, "altri extra-alberghieri" unisce agriturismi, B&B e altri esercizi). Le regioni italiane sono un dettaglio di "Italia": non sommarle agli altri mercati.

</Note>

```sql spec_flag
select bool_or(is_series_break) as rottura, any_value(series_break_reason) filter (where is_series_break) as motivo,
       bool_or(is_provisional) as provvisorio, bool_or(has_suppressed_value) as oscurati
from ${spec}
```

{#if spec_flag.length > 0 && spec_flag[0].rottura}
<Alert status="warning">

**Rottura di serie (CIN)** nell'anno scelto: gli alloggi in affitto comprendono le locazioni non imprenditoriali, quindi cambia anche il totale di ciascun mercato e la specializzazione degli altri comparti non è confrontabile con gli anni precedenti.

</Alert>
{/if}

{#if spec_flag.length > 0 && spec_flag[0].provvisorio}
<Note>Dati provvisori per l'anno scelto.</Note>
{/if}

{#if spec_flag.length > 0 && spec_flag[0].oscurati}
<Note>Alcuni valori sono oscurati da Istat per segreto statistico: la specializzazione di quei comparti è calcolata su dati incompleti.</Note>
{/if}

```sql oss_spec
-- Osservazioni sulla specializzazione (anno e mercati scelti).
with x as (select * from ${spec} where specialization_index is not null),
f as (select * from ${spec_flag}),
top as (select * from x where market_name not in ('Italia', 'Totale paesi esteri') order by specialization_index desc limit 1),
bot as (select * from x where market_name not in ('Italia', 'Totale paesi esteri') order by specialization_index asc limit 1),
ita_hi as (select * from x where market_name = 'Italia' order by specialization_index desc limit 1),
ita_lo as (select * from x where market_name = 'Italia' order by specialization_index asc limit 1),
est_hi as (select * from x where market_name = 'Totale paesi esteri' order by specialization_index desc limit 1)
select 1 as ordine,
    'Specializzazione più forte: ' || top.market_name || ' nel comparto ' || top.accommodation_group || ' (indice '
    || replace(printf('%.2f', top.specialization_index), '.', ',') || ')'
    || case when f.rottura then '; anno con rottura di serie (CIN), non confrontabile con i precedenti' else '' end
    || case when f.provvisorio then '; dati provvisori.' else '.' end as testo
from top, f
union all
select 2,
    'Più sottorappresentato: ' || bot.market_name || ' nel comparto ' || bot.accommodation_group || ' (' || replace(printf('%.2f', bot.specialization_index), '.', ',') || ').'
from bot, top where bot.market_name <> top.market_name or bot.accommodation_group <> top.accommodation_group
union all
select 3,
    'Italiani: più presenti in ' || ita_hi.accommodation_group || ' (' || replace(printf('%.2f', ita_hi.specialization_index), '.', ',') || '), meno in '
    || ita_lo.accommodation_group || ' (' || replace(printf('%.2f', ita_lo.specialization_index), '.', ',') || ').'
from ita_hi, ita_lo
union all
select 4,
    'Stranieri nel complesso: più presenti in ' || est_hi.accommodation_group || ' (' || replace(printf('%.2f', est_hi.specialization_index), '.', ',') || ').'
from est_hi
```

<Osservazioni data={oss_spec}/>


---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
