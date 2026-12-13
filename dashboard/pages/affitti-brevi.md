---
title: Affitti brevi
sidebar_position: 7
description: Notti in alloggi prenotati su piattaforme online (Airbnb, Booking, Expedia, Tripadvisor fino al 2024) nelle capitali europee, Eurostat.
---

```sql meta
select max(snapshot_date) as snapshot_date from (
    select snapshot_date from gold.mart_capitals_short_stay
    union all select snapshot_date from gold.mart_capitals_short_stay_monthly
)
```

<Alert status="info">

**Cosa misurano questi dati.** Statistiche sperimentali Eurostat dalle piattaforme Airbnb, Booking, Expedia Group e Tripadvisor: notti trascorse (ospiti × notti) in alloggi per brevi soggiorni prenotati online. Coprono solo gli alloggi di tipo NACE 55.2 (non alberghi né campeggi) e **in parte sono già contate** nelle presenze negli esercizi ricettivi: le due statistiche si sovrappongono, non vanno sommate e il loro rapporto non è una quota. **Dal 2025 Tripadvisor non contribuisce più** (3 piattaforme invece di 4): la variazione 2025 non è del tutto omogenea.

</Alert>

<ButtonGroup name=livello title="Territorio">
    <ButtonGroupItem valueLabel="Città (Urban Audit)" value="citta" color="primary" default/>
    <ButtonGroupItem valueLabel="NUTS3" value="nuts3" color="primary"/>
</ButtonGroup>

```sql pf
-- Piattaforme per capitale, un solo livello alla volta. Colore fisso per capitale (THEME.md).
select s.*,
    capital as nome,
    case when equivalent_to_city then capital || ' (comune)' else capital || ' (' || regexp_replace(regexp_replace(regexp_replace(territory_description, ' = .*$', ''), ' [(].*$', ''), ' (di|de|of) [^ ]+$', '') || ')' end as etichetta,
    case capital when 'Roma' then 'serie-1' when 'Parigi' then 'serie-2' when 'Madrid' then 'serie-3' when 'Berlino' then 'serie-4' when 'Lisbona' then 'serie-5' when 'Vienna' then 'serie-6' else 'serie-grigio' end as colore,
    case capital when 'Roma' then 1 when 'Parigi' then 2 when 'Madrid' then 3 when 'Berlino' then 4 when 'Lisbona' then 5 when 'Vienna' then 6 else 7 end as ordine_capitale,
    -- rapporto nascosto dove il denominatore è escluso dal confronto (Madrid città)
    case when is_excluded_from_comparison then null else platform_to_accommodation_ratio end as rapporto
from gold.mart_capitals_short_stay s
where level = coalesce(nullif('${inputs.livello}', ''), 'citta')
order by year, ordine_capitale
```

```sql colori
select distinct nome, colore from ${pf}
```

```sql provvisori
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${pf} where is_provisional having count(*) > 0
```

```sql copertura
select min(year) as year, 'senza Tripadvisor' as etichetta from ${pf} where is_coverage_change having count(*) > 0
```

## Notti su piattaforme

<LineChart
    data={pf}
    x=year
    y=platform_nights
    series=nome
    xFmt="0"
    yFmt='#,##0.0,,"mln"'
    markers=true
    title="Notti trascorse in alloggi prenotati su piattaforme"
    seriesColors={Object.fromEntries(colori.map(d => [d.nome, d.colore]))}
>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={copertura} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_notti
-- Osservazioni sulle notti su piattaforme (ultimo anno).
with u as (select * from ${pf} where year = (select max(year) from ${pf})),
r as (select *, row_number() over (order by platform_nights desc) as rk, count(*) over () as n from u),
roma as (select * from r where capital = 'Roma'),
primo as (select * from r where rk = 1),
altri as (select * from u where capital <> 'Roma' and platform_nights_yoy_change is not null),
hi as (select * from altri order by platform_nights_yoy_change desc limit 1),
lo as (select * from altri order by platform_nights_yoy_change asc limit 1),
r19 as (select * from ${pf} where capital = 'Roma' and year = 2019)
select 1 as ordine,
    'Nel ' || roma.year::int || ' ' || roma.etichetta || ' ha ' || (case when roma.platform_nights >= 1e9 then replace(printf('%.2f', (roma.platform_nights) / 1e9), '.', ',') || ' miliardi di' when roma.platform_nights >= 1e6 then replace(printf('%.1f', (roma.platform_nights) / 1e6), '.', ',') || ' milioni di' when roma.platform_nights >= 1000 then (round(roma.platform_nights)::bigint // 1000)::varchar || '.' || lpad((round(roma.platform_nights)::bigint % 1000)::varchar, 3, '0') else round(roma.platform_nights)::bigint::varchar end) || ' notti su piattaforme, '
    || (replace(printf('%+.1f', (roma.platform_nights_yoy_change) * 100), '.', ',') || '%') || ' sull''anno prima'
    || case when roma.rk = 1 then ': il valore più alto tra le capitali.' else '; ' || roma.rk || 'º posto su ' || roma.n || ', primo ' || primo.etichetta || ', ' || (case when primo.platform_nights >= 1e9 then replace(printf('%.2f', (primo.platform_nights) / 1e9), '.', ',') || ' miliardi' when primo.platform_nights >= 1e6 then replace(printf('%.1f', (primo.platform_nights) / 1e6), '.', ',') || ' milioni' when primo.platform_nights >= 1000 then (round(primo.platform_nights)::bigint // 1000)::varchar || '.' || lpad((round(primo.platform_nights)::bigint % 1000)::varchar, 3, '0') else round(primo.platform_nights)::bigint::varchar end) || '.' end as testo
from roma, primo
union all
select 2,
    'Tra le altre capitali la variazione più alta è di ' || hi.nome || ' (' || (replace(printf('%+.1f', (hi.platform_nights_yoy_change) * 100), '.', ',') || '%') || '), la più bassa di '
    || lo.nome || ' (' || (replace(printf('%+.1f', (lo.platform_nights_yoy_change) * 100), '.', ',') || '%') || ')'
    || case when bool_or(u.is_coverage_change) then '; dal 2025 i dati escludono Tripadvisor, quindi la variazione non è del tutto omogenea.' else '.' end
from hi, lo, u where hi.nome <> lo.nome group by hi.nome, hi.platform_nights_yoy_change, lo.nome, lo.platform_nights_yoy_change
union all
select 3,
    'Roma rispetto al 2019 (pre-Covid): ' || (replace(printf('%+.1f', (roma.platform_nights / r19.platform_nights - 1) * 100), '.', ',') || '%')
    || case when roma.is_coverage_change then ' (dati ' || roma.year::int || ' senza Tripadvisor).' else '.' end
from roma, r19 where roma.year > 2019
union all
select 4,
    'Territori più ampi del comune: ' || string_agg(etichetta, ', ' order by ordine_capitale) || '; i valori assoluti vanno letti con cautela.'
from u where not equivalent_to_city having count(*) > 0
```

<Osservazioni data={oss_notti}/>

## Piattaforme rispetto agli esercizi ricettivi

```sql rapporti
select etichetta, nome, rapporto, year from ${pf}
where year = (select max(year) from ${pf}) and rapporto is not null
order by rapporto desc
```

<BarChart
    data={rapporti}
    x=nome
    y=rapporto
    series=nome
    sort=false
    yFmt="0.00"
    labels=true
    legend=false
    title="Notti su piattaforme per ogni presenza negli esercizi ricettivi, ultimo anno"
    seriesColors={Object.fromEntries(colori.map(d => [d.nome, d.colore]))}
/>

<Note>Rapporto = notti su piattaforme / presenze negli esercizi ricettivi della stessa area (tutti gli esercizi, I551-I553), calcolato dal 2020. Non è una quota: una parte delle notti su piattaforme è già compresa nelle presenze. Per Madrid città il rapporto non è mostrato (il dato delle presenze è escluso dal confronto). Per Roma il denominatore 2025 include le locazioni non imprenditoriali (CIN).</Note>

```sql oss_rapporti
-- Osservazioni sul rapporto piattaforme / esercizi ricettivi.
with c as (select * from ${pf} where rapporto is not null),
u as (select * from c where year = (select max(year) from c)),
hi as (select * from u order by rapporto desc limit 1),
lo as (select * from u order by rapporto asc limit 1),
roma as (select * from u where capital = 'Roma'),
rp as (select * from c where capital = 'Roma' and year = (select max(year) from c) - 1)
select 1 as ordine,
    'Nel ' || hi.year::int || ' il rapporto più alto è di ' || hi.nome || ' (' || replace(printf('%.2f', (hi.rapporto)), '.', ',') || ' notti su piattaforme per presenza), il più basso di '
    || lo.nome || ' (' || replace(printf('%.2f', (lo.rapporto)), '.', ',') || ').' as testo
from hi, lo where hi.nome <> lo.nome
union all
select 2,
    roma.etichetta || ': ' || replace(printf('%.2f', (roma.rapporto)), '.', ',') || ' nel ' || roma.year::int || ', contro ' || replace(printf('%.2f', (rp.rapporto)), '.', ',') || ' l''anno prima'
    || case when roma.is_accommodation_series_break then '; il denominatore ' || roma.year::int || ' include le locazioni non imprenditoriali (CIN).' else '.' end
from roma, rp
union all
select 3, 'Madrid città non ha il rapporto: le sue presenze Eurostat sono escluse dal confronto.'
from ${pf} where capital = 'Madrid' and is_excluded_from_comparison having count(*) > 0
```

<Osservazioni data={oss_rapporti}/>

## Quota straniera sulle piattaforme

<LineChart
    data={pf}
    x=year
    y=platform_foreign_share
    series=nome
    xFmt="0"
    yFmt="0%"
    markers=true
    title="Notti di non residenti sul totale delle notti su piattaforme"
    seriesColors={Object.fromEntries(colori.map(d => [d.nome, d.colore]))}
>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={copertura} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_stranieri
-- Osservazioni sulla quota straniera delle piattaforme.
with c as (select * from ${pf} where platform_foreign_share is not null),
u as (select * from c where year = (select max(year) from c)),
hi as (select * from u order by platform_foreign_share desc limit 1),
lo as (select * from u order by platform_foreign_share asc limit 1),
roma as (select * from u where capital = 'Roma'),
r19 as (select * from c where capital = 'Roma' and year = 2019)
select 1 as ordine,
    'Nel ' || hi.year::int || ' quota straniera più alta: ' || hi.nome || ', ' || (replace(printf('%.0f', (hi.platform_foreign_share) * 100), '.', ',') || '%') || '; più bassa: '
    || lo.nome || ', ' || (replace(printf('%.0f', (lo.platform_foreign_share) * 100), '.', ',') || '%') || '.' as testo
from hi, lo where hi.nome <> lo.nome
union all
select 2,
    'Roma: ' || (replace(printf('%.0f', (roma.platform_foreign_share) * 100), '.', ',') || '%') || ' nel ' || roma.year::int || ', contro ' || (replace(printf('%.0f', (r19.platform_foreign_share) * 100), '.', ',') || '%') || ' nel 2019 ('
    || (replace(printf('%+.1f', (roma.platform_foreign_share - r19.platform_foreign_share) * 100), '.', ',') || ' punti') || ').'
from roma, r19
```

<Osservazioni data={oss_stranieri}/>

## Stagionalità mensile (regioni NUTS2)

```sql mensile
select m.*, capital as nome, case capital when 'Roma' then 'serie-1' when 'Parigi' then 'serie-2' when 'Madrid' then 'serie-3' when 'Berlino' then 'serie-4' when 'Lisbona' then 'serie-5' when 'Vienna' then 'serie-6' else 'serie-grigio' end as colore, make_date(year::int, month::int, 1) as data
from gold.mart_capitals_short_stay_monthly m
where level = 'nuts2' and year >= 2023
order by data
```

```sql colori_m
select distinct nome, colore from ${mensile}
```

<LineChart
    data={mensile}
    x=data
    y=platform_nights
    series=nome
    xFmt="mmm yy"
    yFmt='#,##0.0,,"mln"'
    title="Notti su piattaforme per mese, regioni NUTS2 (dal 2023)"
    seriesColors={Object.fromEntries(colori_m.map(d => [d.nome, d.colore]))}
/>

<Note>Eurostat non pubblica il dettaglio mensile per città e NUTS3: qui le regioni NUTS2 (Lazio, Île-de-France, Comunidad de Madrid, Berlino, area metropolitana di Lisbona, Vienna), che per Roma, Parigi e Madrid sono molto più ampie della città.</Note>

```sql oss_mensile
-- Osservazioni sulla stagionalità: ultimo anno completo (12 mesi per tutte le regioni) e ultimo mese.
with m as (
    select *, capital as nome from gold.mart_capitals_short_stay_monthly where level = 'nuts2'
),
compl as (select year from m group by year having count(*) = 12 * (select count(distinct capital) from m)),
ac as (select max(year) as anno from compl),
y as (select m.* from m, ac where m.year = ac.anno),
pk as (select nome, arg_max(month, platform_nights) as mese_max, arg_min(month, platform_nights) as mese_min,
              max(platform_nights) / min(platform_nights) as rapporto from y group by nome),
roma as (select * from pk where nome = 'Roma'),
ul as (select * from m where capital = 'Roma' order by year desc, month desc limit 1)
select 1 as ordine,
    'Nel ' || (select anno from ac)::int || ' nel Lazio il mese con più notti su piattaforme è ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][roma.mese_max::int]
    || ', il più debole ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][roma.mese_min::int] || ' (il mese di punta vale ' || replace(printf('%.1f', (roma.rapporto)), '.', ',') || ' volte il più debole).' as testo
from roma
union all
select 2,
    'Mese di punta nelle altre regioni: ' || string_agg(nome || ' ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][mese_max::int], ', ' order by nome) || '.'
from pk where nome <> 'Roma' having count(*) > 0
union all
select 3,
    'Ultimo mese disponibile, ' || ['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'][ul.month::int] || ' ' || ul.year::int || ': Lazio ' || (case when ul.platform_nights >= 1e9 then replace(printf('%.2f', (ul.platform_nights) / 1e9), '.', ',') || ' miliardi di' when ul.platform_nights >= 1e6 then replace(printf('%.1f', (ul.platform_nights) / 1e6), '.', ',') || ' milioni di' when ul.platform_nights >= 1000 then (round(ul.platform_nights)::bigint // 1000)::varchar || '.' || lpad((round(ul.platform_nights)::bigint % 1000)::varchar, 3, '0') else round(ul.platform_nights)::bigint::varchar end) || ' notti, '
    || (replace(printf('%+.1f', (ul.platform_nights_yoy_change) * 100), '.', ',') || '%') || ' sullo stesso mese dell''anno prima'
    || case when ul.is_coverage_change then ' (dal 2025 senza Tripadvisor).' else '.' end
from ul
```

<Osservazioni data={oss_mensile}/>

---

Notti su piattaforme: statistiche sperimentali Eurostat (accordi con Airbnb, Booking, Expedia Group e, fino al 2024, Tripadvisor). Linea rossa: dal 2025 i dati non comprendono Tripadvisor. Area ocra: ultimo anno, provvisorio. Le città Urban Audit di Parigi, Madrid e Lisbona sono greater city, più ampie del comune; Madrid NUTS3 è l'intera Comunidad.

Fonte: Eurostat (CC BY 4.0), tour_ce_oarc, tour_ce_oan3, tour_ce_omn12, tour_occ_ninc, tour_occ_nin3. Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
