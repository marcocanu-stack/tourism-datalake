---
title: Turismo a Roma
description: Cruscotto della DMO di Roma – prospettiva Marketing, performance generale.
---

```sql meta
select max(snapshot_date) as snapshot_date from gold.mart_annual_volumes
```

```sql totale
select year, nights, nights_yoy_change, arrivals, average_stay, is_provisional, is_series_break
from gold.mart_annual_volumes
where territory_code = '058' and market_code = 'WORLD'
order by year desc
limit 1
```

```sql quota_stranieri
select s.nights / t.nights as quota
from gold.mart_annual_volumes s
join gold.mart_annual_volumes t on t.year = s.year and t.territory_code = s.territory_code and t.market_code = 'WORLD'
where s.territory_code = '058' and s.market_code = 'WRL_X_ITA'
  and s.year = (select max(year) from gold.mart_annual_volumes)
```

Nel <Value data={totale} column=year fmt="0"/> la provincia di Roma ha registrato <Value data={totale} column=nights fmt='#,##0.0,,"mln"'/> di presenze (<Value data={totale} column=nights_yoy_change fmt="+0.0%;-0.0%"/> sull'anno precedente), per il <Value data={quota_stranieri} column=quota fmt="0%"/> di turisti stranieri.{#if totale.length > 0 && totale[0].is_provisional}&nbsp;Il dato è provvisorio.{/if}{#if totale.length > 0 && totale[0].is_series_break}&nbsp;La variazione attraversa una rottura di serie (vedi la nota metodologica).{/if}

<Grid cols=3>
<BigValue data={totale} value=nights title="Presenze, provincia" fmt='#,##0.0,,"mln"' comparison=nights_yoy_change comparisonFmt="+0.0%;-0.0%" comparisonTitle="sull'anno prima"/>
<BigValue data={totale} value=arrivals title="Arrivi, provincia" fmt='#,##0.0,,"mln"'/>
<BigValue data={totale} value=average_stay title="Permanenza media (notti)" fmt="0.00"/>
</Grid>

```sql oss_home
-- Osservazioni sui numeri chiave (provincia, mercato Totale). Frasi formattate in italiano; una frase
-- diventa NULL (e il box la nasconde) quando manca un valore.
with v as (
    select * from gold.mart_annual_volumes where territory_code = '058' and market_code = 'WORLD'
),
u as (select * from v order by year desc limit 1),
mx as (select year, nights from v order by nights desc, year desc limit 1),
b19 as (select * from v where year = 2019),
st as (
    select v.year, s.nights / v.nights as quota
    from v join gold.mart_annual_volumes s
      on s.territory_code = v.territory_code and s.year = v.year and s.market_code = 'WRL_X_ITA'
)
select 1 as ordine,
    'Nel ' || u.year::int || ' le presenze sono ' || replace(printf('%.1f', u.nights / 1e6), '.', ',') || ' milioni, '
    || replace(printf('%+.1f', u.nights_yoy_change * 100), '.', ',') || '% sull''anno prima'
    || case when u.is_series_break then
           case when u.series_break_reason like '%CIN%' then ', su cui pesa l''inclusione delle locazioni non imprenditoriali (CIN)'
                else ', variazione che attraversa una rottura di serie' end
       else '' end
    || case when u.is_provisional then '; dato provvisorio.' else '.' end as testo
from u
union all
select 2,
    'Presenze rispetto al 2019 (pre-Covid): ' || replace(printf('%+.1f', (u.nights / b19.nights - 1) * 100), '.', ',') || '%'
    || case when u.index_crosses_break then '; il confronto non è omogeneo perché attraversa rotture di serie.' else '.' end
from u, b19
union all
select 3,
    case when mx.year = u.year then 'È il valore più alto della serie, che parte dal ' || (select min(year)::int from v) || '.'
         else 'Il massimo della serie resta il ' || mx.year::int || ', con ' || replace(printf('%.1f', mx.nights / 1e6), '.', ',') || ' milioni di presenze.' end
from u, mx
union all
select 4,
    'Gli stranieri fanno il ' || replace(printf('%.0f', su.quota * 100), '.', ',') || '% delle presenze ('
    || replace(printf('%.0f', s19.quota * 100), '.', ',') || '% nel 2019, '
    || replace(printf('%+.1f', (su.quota - s19.quota) * 100), '.', ',') || ' punti).'
from u
join st su on su.year = u.year
join st s19 on s19.year = 2019
```

<Osservazioni data={oss_home}/>

## Sezioni

- [Situazione anno in corso](/anno-in-corso) – presenze mensili dell'ultimo anno disponibile contro l'anno prima, per italiani/stranieri e alberghiero/extra-alberghiero.
- [Volumi e turisti](/volumi) – presenze, arrivi e permanenza media annuali, numeri indice; filtri per territorio e mercato.
- [Mercati che spiegano la crescita](/crescita-mercati) – contributo di ciascun mercato alla variazione delle presenze.
- [Dove dormono i turisti](/strutture-ricettive) – presenze per cluster ricettivo, crescita cumulata, specializzazione per mercato.
- [Concentrazione](/concentrazione) – indice di Herfindahl-Hirschman su mercati, mesi e comparti.

## Nota metodologica

- **Fonte**: Istat, *Movimento dei clienti negli esercizi ricettivi* (API SDMX e file di download massivo), licenza CC BY 4.0. Le tabelle sono calcolate dal datalake del progetto (dbt); il cruscotto non ricalcola le metriche.
- **Territori**: provincia di Roma dal 2008 (con dettaglio per paese di residenza); comune di Roma dal 2014 solo italiani/stranieri e alberghiero/extra-alberghiero, mensile solo totale dal 2022. Istat non pubblica il comune per paese.
- **Formule**: permanenza media = presenze / arrivi; variazione tendenziale = mese / stesso mese anno prima − 1; contributo alla crescita = Δpresenze del mercato / presenze totali dell'anno prima; numero indice = valore / valore 2019 × 100; HHI = Σ (quota × 100)².
- **Rotture di serie** (linee rosse sui grafici): B&B separati dagli altri esercizi dal 2011; riclassificazione delle tipologie nel 2015; gruppi di paesi diffusi solo dal 2014; flag Istat (a) per il comune nel 2023; dal 2025 le locazioni includono gli alloggi non imprenditoriali (CIN), quindi extra-alberghiero e totale 2025 non sono confrontabili con gli anni prima.
- **Valori imputati** (area grigia, provincia 2009–2014): quando il dato manca Istat ripete l'ultimo anno disponibile. Le righe sono mostrate ma vanno lette con cautela.
- **Dati provvisori** (area ocra): il 2025 è provvisorio; il definitivo esce circa 14 mesi dopo la fine dell'anno.
- **Mercati**: Unione Europea e "Altri paesi europei non UE" sono aggregati Istat a composizione variabile (il Regno Unito è nell'UE fino al 2024) e non si ricostruiscono sommando i paesi. Ucraina e regioni italiane sono un dettaglio già compreso in altri mercati: non vanno sommati.
- **Colori**: italiani sempre in rosso, stranieri sempre in blu; ogni cluster e ogni mercato ha un colore fisso.

---

Fonte: Istat (CC BY 4.0). Dati aggiornati al <Value data={meta} column=snapshot_date fmt="dd/mm/yyyy"/>.
