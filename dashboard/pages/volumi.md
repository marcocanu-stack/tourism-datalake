---
title: Volumi e turisti
sidebar_position: 2
description: Presenze, arrivi e permanenza media annuali per territorio e mercato, con numeri indice.
---

<script>
    // Menu "Mercati" da mostrare: il comune ha solo italiani / stranieri.
    const menuAttivo = (inp) =>
        inp?.territorio === '058091' || !inp?.livello?.value || inp.livello.value === 'residenza' ? 'residenza' : inp.livello.value;
</script>

```sql meta
select max(snapshot_date) as snapshot_date from gold.mart_annual_volumes
```

<ButtonGroup name=territorio title="Territorio">
    <ButtonGroupItem valueLabel="Provincia di Roma (dal 2008)" value="058" color="primary" default/>
    <ButtonGroupItem valueLabel="Comune di Roma (dal 2014)" value="058091" color="primary"/>
</ButtonGroup>

```sql sintesi
select t.year, t.nights, t.nights_yoy_change, t.arrivals, t.average_stay,
       s.nights / t.nights as quota_stranieri,
       t.is_provisional, t.is_series_break, t.series_break_reason,
       (select min(year) from gold.mart_annual_volumes where territory_code = '${inputs.territorio}') as primo_anno
from gold.mart_annual_volumes t
join gold.mart_annual_volumes s on s.territory_code = t.territory_code and s.year = t.year and s.market_code = 'WRL_X_ITA'
where t.territory_code = '${inputs.territorio}' and t.market_code = 'WORLD'
order by t.year desc
limit 1
```

Nel <Value data={sintesi} column=year fmt="0"/> le presenze sono state <Value data={sintesi} column=nights fmt='#,##0.0,,"mln"'/> (<Value data={sintesi} column=nights_yoy_change fmt="+0.0%;-0.0%"/> sull'anno prima) per <Value data={sintesi} column=arrivals fmt='#,##0.0,,"mln"'/> di arrivi: ogni turista si ferma in media <Value data={sintesi} column=average_stay fmt="0.0"/> notti e gli stranieri fanno il <Value data={sintesi} column=quota_stranieri fmt="0%"/> delle presenze.

## Scelta del mercato

{#if inputs.territorio === '058'}

<Dropdown name=livello title="Livello del mercato" defaultValue="residenza">
    <DropdownOption value="residenza" valueLabel="Italiani / Stranieri"/>
    <DropdownOption value="paese" valueLabel="Singoli paesi esteri"/>
    <DropdownOption value="gruppo" valueLabel="Gruppi residui di paesi (Istat)"/>
    <DropdownOption value="aggregato_variabile" valueLabel="Unione Europea / Europa non UE (aggregati Istat)"/>
    <DropdownOption value="regione_dettaglio" valueLabel="Regioni italiane di residenza (dal 2019)"/>
    <DropdownOption value="paese_dettaglio" valueLabel="Ucraina (dettaglio, dal 2019)"/>
</Dropdown>

{:else}

<Note>Comune di Roma: Istat pubblica solo il totale, italiani e stranieri (nessun dettaglio per paese a livello comunale).</Note>

{/if}

```sql mercati_livello
-- Mercati disponibili per il territorio e il livello scelti (un solo livello alla volta: niente somme tra padri e figli).
-- Colore fisso per mercato: Italiani slot 1, Stranieri slot 2, Totale grigio; per gli altri livelli
-- i primi 8 mercati per presenze 2019 (anno base) prendono gli slot 1-8, gli altri il grigio.
with base as (
    select market_code, market_name, market_level,
           max(nights) filter (where year = 2019) as presenze_2019,
           max(nights) filter (where year = (select max(year) from gold.mart_annual_volumes)) as presenze_ultimo
    from gold.mart_annual_volumes
    where territory_code = '${inputs.territorio}'
      and case
            when '${inputs.territorio}' = '058091' or '${inputs.livello.value}' in ('residenza', '') then market_code in ('WORLD', 'IT', 'WRL_X_ITA')
            when '${inputs.livello.value}' = 'aggregato_variabile' then market_code in ('EU', 'EUR_NEU')
            else market_level = '${inputs.livello.value}'
          end
    group by all
)
select *,
    case
        when market_code = 'IT' then 'serie-1'
        when market_code = 'WRL_X_ITA' then 'serie-2'
        when market_code = 'WORLD' then 'serie-grigio'
        when row_number() over (order by presenze_2019 desc nulls last) <= 8
            then 'serie-' || row_number() over (order by presenze_2019 desc nulls last)
        else 'serie-grigio'
    end as colore,
    row_number() over (order by presenze_ultimo desc nulls last) as rango_ultimo
from base
order by presenze_ultimo desc nulls last
```

```sql mercati_menu
-- Opzioni dei menu "Mercati", uno per livello (elenchi fissi della provincia; per il comune vale il menu
-- italiani / stranieri, con gli stessi mercati). Ordinati per presenze dell'ultimo anno.
with v as (
    select market_code, market_name, market_level,
           max(nights) filter (where year = (select max(year) from gold.mart_annual_volumes)) as presenze_ultimo
    from gold.mart_annual_volumes where territory_code = '058'
    group by all
)
select 'residenza' as menu, * from v where market_code in ('WORLD', 'IT', 'WRL_X_ITA')
union all
select 'aggregato_variabile', * from v where market_code in ('EU', 'EUR_NEU')
union all
select market_level, * from v where market_level in ('paese', 'gruppo', 'regione_dettaglio', 'paese_dettaglio')
```

<!-- Un menu per livello, tutti montati e uno solo visibile: ognuno ha un elenco fisso e conserva la propria
     scelta, così al cambio di livello non resta la selezione del livello precedente (con un solo menu
     a opzioni variabili Evidence la conserva). Tutti selezionati all'avvio: un defaultValue calcolato da
     un'altra query lascia la pagina in "loading". La query `serie` mostra comunque al massimo 8 mercati,
     i primi per presenze dell'ultimo anno. -->
<div style:display={menuAttivo(inputs) === 'residenza' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'residenza'" name=mercati_residenza value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>
<div style:display={menuAttivo(inputs) === 'paese' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'paese'" name=mercati_paese value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>
<div style:display={menuAttivo(inputs) === 'gruppo' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'gruppo'" name=mercati_gruppo value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>
<div style:display={menuAttivo(inputs) === 'aggregato_variabile' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'aggregato_variabile'" name=mercati_aggregato_variabile value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>
<div style:display={menuAttivo(inputs) === 'regione_dettaglio' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'regione_dettaglio'" name=mercati_regione_dettaglio value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>
<div style:display={menuAttivo(inputs) === 'paese_dettaglio' ? null : 'none'}>
<Dropdown data={mercati_menu} where="menu = 'paese_dettaglio'" name=mercati_paese_dettaglio value=market_name order="presenze_ultimo desc" title="Mercati (max 8)" multiple=true selectAllByDefault=true/>
</div>

```sql mercati_scelti
-- Mercati scelti nel menu del livello attivo.
select market_code, market_name, rango_ultimo from ${mercati_livello}
where case
    when '${inputs.territorio}' = '058091' or '${inputs.livello.value}' in ('residenza', '') then market_name in ${inputs.mercati_residenza.value}
    when '${inputs.livello.value}' = 'paese' then market_name in ${inputs.mercati_paese.value}
    when '${inputs.livello.value}' = 'gruppo' then market_name in ${inputs.mercati_gruppo.value}
    when '${inputs.livello.value}' = 'aggregato_variabile' then market_name in ${inputs.mercati_aggregato_variabile.value}
    when '${inputs.livello.value}' = 'regione_dettaglio' then market_name in ${inputs.mercati_regione_dettaglio.value}
    when '${inputs.livello.value}' = 'paese_dettaglio' then market_name in ${inputs.mercati_paese_dettaglio.value}
    else false
  end
```

{#if inputs.territorio === '058' && inputs.livello.value === 'aggregato_variabile'}
<Alert status="warning">

**Aggregati a composizione variabile.** L'Unione Europea Istat comprende il Regno Unito fino al 2024 (e la Croazia dal 2013); "Altri paesi europei non UE" ha la differenza opposta. Le serie hanno salti di composizione e non si possono confrontare con la somma dei singoli paesi.

</Alert>
{/if}

{#if inputs.territorio === '058' && (inputs.livello.value === 'regione_dettaglio' || inputs.livello.value === 'paese_dettaglio')}
<Alert status="info">

**Dettaglio dal file provinciale (dal 2019).** Le regioni di residenza sono già comprese in "Italia", l'Ucraina in "Altri paesi europei" (nel 2019–2023 coincide con il gruppo): non vanno sommate agli altri mercati.

</Alert>
{/if}

```sql serie
select v.year, v.market_name, v.market_code, v.nights, v.arrivals, v.average_stay,
       v.nights_yoy_change, v.arrivals_yoy_change,
       v.nights_index, v.arrivals_index, v.average_stay_index, v.index_crosses_break, v.index_break_reason,
       v.is_series_break, v.series_break_reason, v.is_imputed, v.is_provisional
from gold.mart_annual_volumes v
where v.territory_code = '${inputs.territorio}'
  and v.market_code in (
      -- al massimo 8 serie (regola del tema): i primi 8 scelti per presenze dell'ultimo anno
      select market_code from ${mercati_scelti}
      order by rango_ultimo limit 8
  )
order by v.year
```

```sql colori
select market_name, colore from ${mercati_livello}
```

```sql rotture
-- Anni con rottura di serie nei mercati scelti (linee verticali).
select year, string_agg(distinct
    case when series_break_reason like 'CIN%' then 'CIN'
         when series_break_reason like 'Riclass%' then 'riclassificazione'
         when series_break_reason like 'Gruppo%' then 'gruppi dal 2014'
         when series_break_reason like '%(a)%' then 'flag (a)'
         else 'rottura' end, ', ') as etichetta
from ${serie}
where is_series_break
group by year
```

```sql imputati
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${serie} where is_imputed having count(*) > 0
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${serie} where is_provisional having count(*) > 0
```

## Presenze

<LineChart
    data={serie}
    x=year
    y=nights
    series=market_name
    xFmt="0"
    yFmt='#,##0.0,,"mln"'
    markers=true
    title="Presenze annuali"
    seriesColors={Object.fromEntries(colori.map(d => [d.market_name, d.colore]))}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_presenze
-- Osservazioni sul grafico delle presenze (mercati scelti; il primo per presenze dell'ultimo anno fa da riferimento).
with s as (select * from ${serie}),
u as (select * from s where year = (select max(year) from s)),
-- mercati commentati: quelli scelti, senza il Totale se c'è almeno un altro mercato
cand as (
    select * from u where market_code <> 'WORLD'
    union all
    select * from u where market_code = 'WORLD' and not exists (select 1 from u where market_code <> 'WORLD')
),
lead as (select * from cand order by nights desc nulls last limit 1),
n as (select count(*) filter (where nights_yoy_change is not null) as n_var, count(*) filter (where average_stay is not null) as n_stay from cand),
cr as (select * from cand where nights_yoy_change is not null order by nights_yoy_change desc limit 1),
cl as (select * from cand where nights_yoy_change is not null order by nights_yoy_change asc limit 1),
mx as (
    select s.year, s.nights from s join lead on s.market_code = lead.market_code
    where s.nights is not null order by s.nights desc, s.year desc limit 1
)
select 1 as ordine,
    'Nel ' || lead.year::int || ' le presenze di ' || lead.market_name || ' sono ' || (case when lead.nights >= 1e6 then replace(printf('%.1f', lead.nights / 1e6), '.', ',') || ' milioni' when lead.nights >= 1000 then (round(lead.nights)::bigint // 1000)::varchar || '.' || lpad((round(lead.nights)::bigint % 1000)::varchar, 3, '0') else round(lead.nights)::bigint::varchar end) || ', '
    || replace(printf('%+.1f', lead.nights_yoy_change * 100), '.', ',') || '%' || ' sull''anno prima' || case when lead.is_series_break then
           case when lead.series_break_reason like '%CIN%' then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
                when lead.series_break_reason like '%(a)%' then ', con la discontinuità segnalata dal flag Istat (a)'
                else ', attraversando una rottura di serie' end else '' end
    || case when lead.is_provisional then '; dato provvisorio.' else '.' end as testo
from lead
union all
select 2,
    'Tra i mercati scelti la crescita più alta nel ' || cr.year::int || ' è di ' || cr.market_name || ' (' || replace(printf('%+.1f', cr.nights_yoy_change * 100), '.', ',') || '%' || '), '
    || case when cl.nights_yoy_change < 0 then 'il calo più forte di ' else 'la più bassa di ' end
    || cl.market_name || ' (' || replace(printf('%+.1f', cl.nights_yoy_change * 100), '.', ',') || '%' || ').'
from cr, cl, n where n.n_var >= 2
union all
select 3,
    case when mx.year = lead.year then 'Per ' || lead.market_name || ' è il valore più alto della serie.'
         else 'Per ' || lead.market_name || ' il massimo della serie resta il ' || mx.year::int || ' (' || (case when mx.nights >= 1e6 then replace(printf('%.1f', mx.nights / 1e6), '.', ',') || ' milioni' when mx.nights >= 1000 then (round(mx.nights)::bigint // 1000)::varchar || '.' || lpad((round(mx.nights)::bigint % 1000)::varchar, 3, '0') else round(mx.nights)::bigint::varchar end) || ').' end
from lead, mx
union all
select 4,
    'Presenze di ' || lead.market_name || ' rispetto al 2019 (pre-Covid): ' || replace(printf('%+.1f', (lead.nights_index / 100 - 1) * 100), '.', ',') || '%'
    || case when lead.index_crosses_break then '; confronto non omogeneo (rotture di serie nel periodo).' else '.' end
from lead where lead.nights_index is not null and lead.year > 2019
```

<Osservazioni data={oss_presenze}/>

## Turisti (arrivi) e permanenza media

<Grid cols=2>

<LineChart
    data={serie}
    x=year
    y=arrivals
    series=market_name
    xFmt="0"
    yFmt='#,##0.0,,"mln"'
    title="Arrivi"
    seriesColors={Object.fromEntries(colori.map(d => [d.market_name, d.colore]))}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year color="negative"/>
</LineChart>

<LineChart
    data={serie}
    x=year
    y=average_stay
    series=market_name
    xFmt="0"
    yFmt="0.0"
    title="Permanenza media (notti)"
    seriesColors={Object.fromEntries(colori.map(d => [d.market_name, d.colore]))}
>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year color="negative"/>
</LineChart>

</Grid>

```sql oss_arrivi
-- Osservazioni su arrivi e permanenza media (mercati scelti, ultimo anno).
with s as (select * from ${serie}),
u as (select * from s where year = (select max(year) from s)),
-- mercati commentati: quelli scelti, senza il Totale se c'è almeno un altro mercato
cand as (
    select * from u where market_code <> 'WORLD'
    union all
    select * from u where market_code = 'WORLD' and not exists (select 1 from u where market_code <> 'WORLD')
),
lead as (select * from cand order by nights desc nulls last limit 1),
n as (select count(*) filter (where nights_yoy_change is not null) as n_var, count(*) filter (where average_stay is not null) as n_stay from cand),
lg as (select * from cand where average_stay is not null order by average_stay desc limit 1),
br as (select * from cand where average_stay is not null order by average_stay asc limit 1),
b19 as (select s.* from s join lead on s.market_code = lead.market_code where s.year = 2019)
select 1 as ordine,
    'Arrivi di ' || lead.market_name || ' nel ' || lead.year::int || ': ' || (case when lead.arrivals >= 1e6 then replace(printf('%.1f', lead.arrivals / 1e6), '.', ',') || ' milioni' when lead.arrivals >= 1000 then (round(lead.arrivals)::bigint // 1000)::varchar || '.' || lpad((round(lead.arrivals)::bigint % 1000)::varchar, 3, '0') else round(lead.arrivals)::bigint::varchar end) || ', '
    || replace(printf('%+.1f', lead.arrivals_yoy_change * 100), '.', ',') || '%' || ' sull''anno prima' || case when lead.is_series_break then
           case when lead.series_break_reason like '%CIN%' then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
                when lead.series_break_reason like '%(a)%' then ', con la discontinuità segnalata dal flag Istat (a)'
                else ', attraversando una rottura di serie' end else '' end || '.' as testo
from lead
union all
select 2,
    'Permanenza media di ' || lead.market_name || ': ' || replace(printf('%.1f', lead.average_stay), '.', ',') || ' notti, contro '
    || replace(printf('%.1f', b19.average_stay), '.', ',') || ' nel 2019' || case when lead.index_crosses_break then ' (confronto non omogeneo).' else '.' end
from lead, b19 where lead.year > 2019
union all
select 3,
    'Permanenza più lunga tra i mercati scelti: ' || lg.market_name || ' (' || replace(printf('%.1f', lg.average_stay), '.', ',') || ' notti); più breve: '
    || br.market_name || ' (' || replace(printf('%.1f', br.average_stay), '.', ',') || ').'
from lg, br, n where n.n_stay >= 2 and lg.market_code <> br.market_code
```

<Osservazioni data={oss_arrivi}/>

## Numeri indice: turisti e permanenza (2019 = 100)

```sql scelta_indice
select market_code, market_name from ${mercati_scelti} order by rango_ultimo
```

<!-- Valore = codice del mercato (nessun apostrofo, es. "Stati Uniti d'America", che romperebbe le query). -->
<Dropdown data={scelta_indice} name=mercato_indice value=market_code label=market_name title="Mercato"/>

```sql indici
select year, metrica, valore, index_crosses_break
from (
    select year, index_crosses_break, nights_index as "Presenze", arrivals_index as "Turisti (arrivi)", average_stay_index as "Permanenza media"
    from ${serie}
    where market_code = '${inputs.mercato_indice.value}'
) unpivot (valore for metrica in ("Presenze", "Turisti (arrivi)", "Permanenza media"))
order by year
```

```sql indici_rotture
select distinct year, index_break_reason from ${serie}
where market_code = '${inputs.mercato_indice.value}' and index_crosses_break
order by year
```

<LineChart
    data={indici}
    x=year
    y=valore
    series=metrica
    xFmt="0"
    yFmt="0"
    markers=true
    title="Numeri indice, {inputs.mercato_indice.label}"
    seriesColors={{'Presenze': 'serie-3', 'Turisti (arrivi)': 'serie-4', 'Permanenza media': 'serie-5'}}
>
    <ReferenceLine y=100 color="base-content-muted" label="2019"/>
    <ReferenceArea data={imputati} xMin=inizio xMax=fine label="imputati" color="base-content-muted" opacity=0.25/>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=year color="negative"/>
</LineChart>

```sql oss_indici
-- Osservazioni sui numeri indice del mercato scelto nel menu.
with m as (select * from ${serie} where market_code = '${inputs.mercato_indice.value}' and nights_index is not null),
u as (select * from m order by year desc limit 1),
mx as (select * from m order by nights_index desc, year desc limit 1)
select 1 as ordine,
    'Nel ' || u.year::int || ' per ' || u.market_name || ': presenze a ' || printf('%.0f', u.nights_index) || ', arrivi a '
    || printf('%.0f', u.arrivals_index) || ', permanenza media a ' || printf('%.0f', u.average_stay_index) || ' (2019 = 100)'
    || case when u.index_crosses_break then '; indici non confrontabili per le rotture di serie dopo il 2019.' else '.' end as testo
from u where u.year > 2019
union all
select 2,
    case when u.arrivals_index > u.nights_index then 'Gli arrivi sono cresciuti più delle presenze: la permanenza media è più breve che nel 2019.'
         when u.arrivals_index < u.nights_index then 'Le presenze sono cresciute più degli arrivi: la permanenza media è più lunga che nel 2019.'
         else 'Arrivi e presenze hanno lo stesso indice: permanenza media invariata rispetto al 2019.' end
from u where u.year > 2019 and u.arrivals_index is not null
union all
select 3,
    'Indice delle presenze più alto nel ' || mx.year::int || ' (' || printf('%.0f', mx.nights_index) || ')'
    || case when mx.index_crosses_break then ', anno non confrontabile con il 2019.' else '.' end
from mx
```

<Osservazioni data={oss_indici}/>

{#if indici_rotture.length > 0}
<Note>

**Indice non confrontabile** negli anni in cui tra il 2019 e l'anno considerato cade una rottura di serie:

<DataTable data={indici_rotture} rows=20>
    <Column id=year title="Anno" fmt="0"/>
    <Column id=index_break_reason title="Rotture attraversate"/>
</DataTable>

</Note>
{/if}

## Dati

<DataTable data={serie} rows=15 search=true downloadable=true>
    <Column id=year title="Anno" fmt="0"/>
    <Column id=market_name title="Mercato"/>
    <Column id=nights title="Presenze" fmt="#,##0"/>
    <Column id=arrivals title="Arrivi" fmt="#,##0"/>
    <Column id=average_stay title="Permanenza media" fmt="0.00"/>
    <Column id=nights_index title="Indice presenze" fmt="0.0"/>
    <Column id=is_series_break title="Rottura di serie"/>
    <Column id=is_imputed title="Imputato"/>
    <Column id=is_provisional title="Provvisorio"/>
</DataTable>

```sql oss_dati
-- Osservazioni sulla tabella: copertura e righe con avvertenze.
select 1 as ordine,
    'La tabella ha ' || count(*) || ' righe: ' || count(distinct market_code) || case when count(distinct market_code) = 1 then ' mercato' else ' mercati' end || ' dal ' || min(year)::int || ' al ' || max(year)::int || '.' as testo
from ${serie} having count(*) > 0
union all
select 2,
    'Righe con rottura di serie: ' || count(*) || case when count(distinct year) = 1 then ' (anno ' else ' (anni ' end || string_agg(distinct year::int::varchar, ', ' order by year::int::varchar) || ').'
from ${serie} where is_series_break having count(*) > 0
union all
select 3,
    'Righe con valori imputati da Istat: ' || count(*) || ' (' || min(year)::int || '–' || max(year)::int || ').'
from ${serie} where is_imputed having count(*) > 0
union all
select 4,
    'Righe provvisorie: ' || count(*) || case when count(distinct year) = 1 then ' (anno ' else ' (anni ' end || string_agg(distinct year::int::varchar, ', ') || ').'
from ${serie} where is_provisional having count(*) > 0
```

<Osservazioni data={oss_dati}/>

Linee rosse: rotture di serie. Area grigia: valori imputati da Istat (provincia 2009–2014, ripetono l'ultimo anno disponibile). Area ocra: dati provvisori. I colori dei mercati sono fissi: italiani rosso, stranieri blu, totale grigio; per paesi e gruppi i primi 8 mercati per presenze 2019 hanno un colore proprio, gli altri sono grigi.

---

Fonte: Istat, movimento dei clienti negli esercizi ricettivi (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
