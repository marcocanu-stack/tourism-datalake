# Cruscotto (Evidence)

Sito statico [Evidence](https://docs.evidence.dev/) open source (`@evidence-dev/evidence` 40.1.x, template
`evidence-dev/template#legacy`). Il branch principale del template ora genera progetti "Evidence Studio"
(servizio ospitato, CLI con login): non va usato, il cruscotto deve restare un sito statico da ~€0/mese.

## Avvio in locale

Prerequisiti: Node.js ≥ 18 e le tabelle gold in `../data/gold/*.parquet` (`cd ../transform && dbt build`).

```bash
cd dashboard
npm install
npm run dev        # esegue prima `npm run sources`, poi apre http://localhost:3000
npm run build      # esegue prima `npm run sources`; sito statico in build/
npm run preview    # anteprima della build
```

Per disattivare la telemetria anonima di Evidence: `export SEND_ANONYMOUS_USAGE_STATS=no`.

## Sorgente dati

- Una sola sorgente, `sources/gold/` (DuckDB in memoria). Ogni file `.sql` legge un mart gold con
  `read_parquet(getvariable('gold_path') || '/<mart>.parquet')`. Il cruscotto legge **solo** le tabelle gold
  e non ricalcola le metriche (sono in dbt).
- `gold_path` è impostato in `sources/gold/initialize.sql`, generato da `scripts/configure-gold-source.mjs`
  (script `presources`) a partire dalla variabile d'ambiente `GOLD_DATA_PATH`:
  - non impostata → `../data/gold` (relativo a `dashboard/`);
  - produzione (R2) → per esempio `GOLD_DATA_PATH=r2://<bucket>/gold`, con `R2_ACCOUNT_ID`,
    `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` (secret DuckDB di tipo R2). Da provare in CI.
- `initialize.sql` è in `.gitignore`: in CI può contenere le credenziali R2, non va mai committato.

## Pagine

| Pagina | File | Sezione requisiti | Tabelle gold |
|---|---|---|---|
| Home e nota metodologica | `pages/index.md` | — | `mart_annual_volumes` |
| Situazione anno in corso | `pages/anno-in-corso.md` | 1 | `mart_monthly_nights_yoy`, `mart_annual_volumes` |
| Volumi e turisti | `pages/volumi.md` | 3a, 3b | `mart_annual_volumes` |
| Mercati che spiegano la crescita | `pages/crescita-mercati.md` | 3c1 | `mart_market_growth_contribution` |
| Dove dormono i turisti | `pages/strutture-ricettive.md` | 4a, 4b | `mart_accommodation_clusters`, `mart_cluster_market_specialization` |
| Concentrazione | `pages/concentrazione.md` | Altro 4 | `mart_concentration_hhi`, `mart_annual_volumes` (nomi mercati) |
| Confronto capitali | `pages/confronto-capitali.md` | Altro 3 | `mart_capitals_tourism`, `mart_capitals_air_passengers` |
| Affitti brevi | `pages/affitti-brevi.md` | Altro 2, Altro 3 | `mart_capitals_short_stay`, `mart_capitals_short_stay_monthly` |
| Quota di mercato di Roma | `pages/quota-mercato.md` | 3c2 | `mart_rome_market_share` |

## Tema

- `evidence.config.yaml`, blocco `theme` (formato di Evidence 40): valori di `THEME.md`.
- Colori fissi per entità con `seriesColors` e gli alias `serie-1` … `serie-8`, `serie-grigio` (stessi valori
  della palette, risolti in chiaro e scuro): italiani `serie-1`, stranieri `serie-2`, totale grigio;
  cluster 4-5 stelle `serie-3`, 1-3 stelle `serie-4`, locazioni `serie-5`, open-air `serie-6`, collettivo `serie-7`.
  Variazioni di segno: aumento rosso (`serie-1`), calo blu (`serie-2`), come la scala `diverging`.
  Capitali (pagine Eurostat): Roma `serie-1`, Parigi `serie-2`, Madrid `serie-3`, Berlino `serie-4`, Lisbona `serie-5`,
  Vienna `serie-6`; UE27 e riferimenti `serie-grigio`. Nel grafico delle presenze dell'ultimo anno Roma è rossa e le altre grigie.
  La mappatura è nelle query delle pagine (TODO: spostarla in un seed dbt, come chiede THEME.md).
- Caratteri (Cinzel, Source Serif 4, Inter) ospitati in locale con i pacchetti `@fontsource`, in `pages/+layout.svelte`.

## Osservazioni

Sotto ogni grafico, tabella o blocco di numeri chiave c'è un box "Osservazioni" (`components/Osservazioni.svelte`,
caricato automaticamente da Evidence come componente personalizzato). Le frasi **non sono scritte a mano**: ogni box
legge una query della pagina (`oss_*`) che restituisce le colonne `ordine` e `testo`, con i numeri già formattati
all'italiana in SQL (`printf` + `replace`). Così le frasi seguono i filtri e i dati settimanali. Regole:

- solo selezioni, confronti semplici e ordinamenti sui marts gold (le metriche restano in dbt);
- nessuna spiegazione causale: si citano solo i flag (rotture di serie, valori imputati, dati provvisori);
- una frase che non ha senso per la selezione diventa NULL (con `||` basta un valore nullo) e il box la nasconde;
  se non resta nessuna frase il box non compare;
- prima riga (`ordine` più basso) = osservazione più importante; 2–4 righe per box.

## Pagine Eurostat (confronto europeo)

- Solo tabelle gold Eurostat (`sources/gold/mart_capitals_*.sql`, `mart_rome_market_share.sql`), mai sommate a Istat.
- Territori non equivalenti: un livello alla volta (serie preferita, città, NUTS3, NUTS2, paese), mai mescolati; tabella
  dei territori con `comparison_note` / `territory_description`; nelle osservazioni ogni valore assoluto porta il territorio
  (es. "Madrid (Comunidad de Madrid)"). Madrid città (`is_excluded_from_comparison`) non compare mai nei grafici.
- Rotture: CIN 2025 per Roma e Italia (linea rossa), Lazio 2022, flag Eurostat b 2012 (NUTS2/paesi), BER 2020 (aeroporti);
  piattaforme senza Tripadvisor dal 2025 (`is_coverage_change`, linea rossa). Ultimo anno provvisorio: area ocra.
- Rapporto piattaforme / esercizi ricettivi: confronto, non quota (le due statistiche si sovrappongono).

## Annotazioni dei dati

- Rotture di serie (`is_series_break`, `series_break_reason`): linee verticali rosse (colore `negative`) con etichetta
  breve, punti rossi nella pagina Concentrazione, avvisi sotto i grafici.
- Valori imputati (`is_imputed`, `is_change_imputed`, provincia 2009–2014): area grigia.
- Dati provvisori (`is_provisional`): area ocra e nota.
- Indici che attraversano una rottura (`index_crosses_break`, `index_break_reason`): tabella sotto il grafico.
