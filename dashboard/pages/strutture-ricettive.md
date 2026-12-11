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
       year::int::varchar as anno,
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
select year, year::int::varchar as anno, string_agg(distinct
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
select min(year)::int::varchar as inizio, max(year)::int::varchar as fine from ${cluster} where is_imputed having count(*) > 0
```

```sql provvisori_cat
select min(year)::int::varchar as inizio, max(year)::int::varchar as fine from ${cluster} where is_provisional having count(*) > 0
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
select distinct year::int::varchar as anno from ${cluster} where is_total_series_break and year >= 2016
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

La somma dei contributi è la variazione totale. Dal 2016 per evitare la riclassificazione del 2015 e i valori imputati 2009–2014. La linea rossa segna il 2025: il contributo delle locazioni comprende l'effetto CIN e non è crescita reale.

## Specializzazione dei comparti per mercato

```sql anni_spec
select distinct year from gold.mart_cluster_market_specialization order by year desc
```

<Dropdown data={anni_spec} name=anno_spec value=year title="Anno"/>

<Dropdown name=mercati_spec title="Mercati" defaultValue="paesi">
    <DropdownOption value="paesi" valueLabel="Italiani, stranieri e primi 20 paesi esteri"/>
    <DropdownOption value="regioni" valueLabel="Regioni italiane di residenza (dettaglio)"/>
</Dropdown>

```sql spec
with base as (
    select *,
        row_number() over (partition by accommodation_group order by market_total_nights desc) as rango
    from gold.mart_cluster_market_specialization
    where territory_code = '058' and year = ${inputs.anno_spec.value}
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

Nel {inputs.anno_spec.value} la specializzazione più forte è di <Value data={spec_top} column=market_name/> nel comparto <Value data={spec_top} column=accommodation_group/>: la sua quota nel comparto è <Value data={spec_top} column=specialization_index fmt="0.0"/> volte la sua quota sul totale delle presenze.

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

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
