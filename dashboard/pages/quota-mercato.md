---
title: Quota di mercato di Roma
sidebar_position: 8
description: Torta e fetta – quota di Roma sulle presenze in Italia e nella UE27 e dimensione del mercato (Eurostat, dal 2020).
---

```sql meta
select max(snapshot_date) as snapshot_date from gold.mart_rome_market_share
```

<Alert status="warning">

**Solo dati Eurostat, dal 2020.** Roma è la provincia / Città metropolitana (NUTS3 ITI43), che Eurostat pubblica solo dal 2020; gli anni precedenti non sono ricostruiti con Istat. **2025: rottura di serie (CIN)**: dal 2025 Istat include gli alloggi in affitto non imprenditoriali, sia per Roma sia per il denominatore Italia; anche il totale UE27 comprende il nuovo segmento italiano. I non residenti nella UE27 sono i non residenti nel paese della struttura: comprendono i flussi tra paesi UE, non sono il turismo extra-UE.

</Alert>

<ButtonGroup name=mercato title="Mercato">
    <ButtonGroupItem valueLabel="Non residenti in Italia" value="internazionale_italia" color="primary" default/>
    <ButtonGroupItem valueLabel="Residenti in Italia" value="domestico_italia" color="primary"/>
    <ButtonGroupItem valueLabel="Non residenti nella UE27" value="non_residenti_ue27" color="primary"/>
</ButtonGroup>

```sql q
select year, year::int::varchar as anno, market_scope, case market_scope when 'domestico_italia' then 'Residenti in Italia' when 'internazionale_italia' then 'Non residenti in Italia' else 'Non residenti nella UE27' end as mercato,
    reference_nights as presenze_mercato, market_share as quota_roma, rome_nights,
    reference_description, rome_territory_description,
    is_series_break, series_break_reason, series_note, is_provisional
from gold.mart_rome_market_share
where market_scope = coalesce(nullif('${inputs.mercato}', ''), 'internazionale_italia')
order by year
```

```sql rotture
select anno, 'CIN' as etichetta from ${q} where is_series_break
```

```sql provvisori
select min(anno) as inizio, max(anno) as fine from ${q} where is_provisional having count(*) > 0
```

```sql titolo
select any_value(mercato) || ': quota di Roma (linea) e presenze del mercato (barre)' as t from ${q}
```

## La fetta e la torta

<BarChart
    data={q}
    x=anno
    y=presenze_mercato
    y2=quota_roma
    y2SeriesType=line
    sort=false
    yFmt='#,##0.0,,"mln"'
    y2Fmt="0.0%"
    title={titolo.length ? titolo[0].t : 'Quota di Roma e presenze del mercato'}
    seriesColors={{'presenze_mercato': 'serie-grigio', 'quota_roma': 'serie-1', 'Presenze Mercato': 'serie-grigio', 'Quota Roma': 'serie-1'}}
    chartAreaHeight=280
>
    <ReferenceArea data={provvisori} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture} x=anno label=etichetta color="negative" hideValue=true/>
</BarChart>

```sql oss_quota
-- Osservazioni sulla quota di Roma nel mercato scelto.
with q as (select * from ${q}),
u as (select * from q order by year desc limit 1),
p as (select * from q where year = (select max(year) from q) - 1),
b as (select * from q where year = case when exists (select 1 from q where year = 2023) then 2023 else (select min(year) from q) end)
select 1 as ordine,
    'Nel ' || u.year::int || ' Roma ha il ' || (replace(printf('%.1f', (u.quota_roma) * 100), '.', ',') || '%') || ' delle presenze ' || case u.market_scope when 'domestico_italia' then 'dei residenti in Italia' when 'internazionale_italia' then 'dei non residenti in Italia' else 'dei non residenti nella UE27' end
    || ' (' || (replace(printf('%.1f', (p.quota_roma) * 100), '.', ',') || '%') || ' nel ' || p.year::int || ', ' || (replace(printf('%+.1f', (u.quota_roma - p.quota_roma) * 100), '.', ',') || ' punti') || '); il mercato vale '
    || (case when u.presenze_mercato >= 1e9 then replace(printf('%.2f', (u.presenze_mercato) / 1e9), '.', ',') || ' miliardi' when u.presenze_mercato >= 1e6 then replace(printf('%.1f', (u.presenze_mercato) / 1e6), '.', ',') || ' milioni' when u.presenze_mercato >= 1000 then (round(u.presenze_mercato)::bigint // 1000)::varchar || '.' || lpad((round(u.presenze_mercato)::bigint % 1000)::varchar, 3, '0') else round(u.presenze_mercato)::bigint::varchar end) || ' di presenze, ' || (replace(printf('%+.1f', (u.presenze_mercato / p.presenze_mercato - 1) * 100), '.', ',') || '%') || ' sull''anno prima.' as testo
from u, p
union all
select 2,
    'Dal ' || b.year::int || ' la quota passa da ' || (replace(printf('%.1f', (b.quota_roma) * 100), '.', ',') || '%') || ' a ' || (replace(printf('%.1f', (u.quota_roma) * 100), '.', ',') || '%') || ': presenze a Roma '
    || (replace(printf('%+.1f', (u.rome_nights / b.rome_nights - 1) * 100), '.', ',') || '%') || ', mercato ' || (replace(printf('%+.1f', (u.presenze_mercato / b.presenze_mercato - 1) * 100), '.', ',') || '%')
    || case when u.rome_nights / b.rome_nights > u.presenze_mercato / b.presenze_mercato then ' (Roma cresce più del mercato).'
            else ' (Roma cresce meno del mercato).' end
from u, b where u.year > b.year
union all
select 3,
    case when u.market_scope = 'non_residenti_ue27'
         then 'Rottura CIN nel ' || u.year::int || ' per Roma; il totale UE27 comprende il nuovo segmento italiano delle locazioni non imprenditoriali.'
         else 'Rottura CIN nel ' || u.year::int || ': Roma e il denominatore Italia includono le locazioni non imprenditoriali, quindi la variazione della quota non è omogenea.' end
from u where u.is_series_break
union all
select 4,
    'I non residenti nella UE27 comprendono i flussi tra paesi UE, non solo il turismo extra-UE.'
from u where u.market_scope = 'non_residenti_ue27'
union all
select 5, 'Dati ' || u.year::int || ' provvisori (ultimo anno pubblicato).'
from u where u.is_provisional and u.market_scope <> 'non_residenti_ue27'
```

<Osservazioni data={oss_quota}/>

## Le tre quote a confronto

```sql tutte
select year, case market_scope when 'domestico_italia' then 'Residenti in Italia' when 'internazionale_italia' then 'Non residenti in Italia' else 'Non residenti nella UE27' end as mercato, market_share, is_series_break, is_provisional
from gold.mart_rome_market_share order by year
```

```sql provvisori_tutte
select min(year) - 0.5 as inizio, max(year) + 0.5 as fine from ${tutte} where is_provisional having count(*) > 0
```

```sql rotture_tutte
select distinct year, 'CIN' as etichetta from ${tutte} where is_series_break
```

<LineChart
    data={tutte}
    x=year
    y=market_share
    series=mercato
    xFmt="0"
    yFmt="0.0%"
    markers=true
    title="Quota di Roma sulle presenze, per mercato"
    seriesColors={{'Residenti in Italia': 'serie-1', 'Non residenti in Italia': 'serie-2', 'Non residenti nella UE27': 'serie-grigio'}}
>
    <ReferenceArea data={provvisori_tutte} xMin=inizio xMax=fine label="provv." color="warning" opacity=0.3/>
    <ReferenceLine data={rotture_tutte} x=year label=etichetta color="negative" hideValue=true/>
</LineChart>

```sql oss_tutte
-- Osservazioni sulle tre quote.
with t as (select *, case market_scope when 'domestico_italia' then 'dei residenti in Italia' when 'internazionale_italia' then 'dei non residenti in Italia' else 'dei non residenti nella UE27' end as mercato from gold.mart_rome_market_share),
u as (select * from t where year = (select max(year) from t)),
b as (select * from t where year = 2023),
d as (select u.mercato, u.market_share - b.market_share as dq from u join b on b.market_scope = u.market_scope),
hi as (select * from d order by dq desc limit 1),
lo as (select * from d order by dq asc limit 1)
select 1 as ordine,
    'Nel ' || max(u.year)::int || ' la quota di Roma è ' || string_agg((replace(printf('%.1f', (u.market_share) * 100), '.', ',') || '%') || ' ' || u.mercato, ', ' order by u.market_share desc) || '.' as testo
from u
union all
select 2,
    'Dal 2023 cresce di più la quota ' || hi.mercato || ' (' || (replace(printf('%+.1f', (hi.dq) * 100), '.', ',') || ' punti') || ')'
    || case when lo.dq < 0 then '; cala quella ' || lo.mercato || ' (' || (replace(printf('%+.1f', (lo.dq) * 100), '.', ',') || ' punti') || ').' else '; la variazione più bassa è quella ' || lo.mercato || ' (' || (replace(printf('%+.1f', (lo.dq) * 100), '.', ',') || ' punti') || ').' end
from hi, lo where hi.mercato <> lo.mercato
union all
select 3, 'Il ' || max(year)::int || ' ha la rottura CIN per Roma e per l''Italia: le variazioni delle quote in quell''anno non sono omogenee.'
from u where is_series_break having count(*) > 0
```

<Osservazioni data={oss_tutte}/>

---

Quota di mercato = presenze di Roma (provincia, NUTS3 ITI43) del mercato / presenze del mercato nell'area di riferimento, negli esercizi ricettivi (I551-I553). Barre: dimensione del mercato; linea: quota di Roma. Linea rossa: rottura di serie (CIN 2025). Area ocra: dati provvisori.

Fonte: Eurostat (CC BY 4.0), tour_occ_nin3, tour_occ_ninat. Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
