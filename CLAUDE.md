# Tourism Datalake – istruzioni per gli agenti

## Il progetto
Piattaforma dati per il cruscotto BI della Destination Management Organization (DMO) di Roma.
Sostituisce il flusso manuale attuale (Google Sheets + Datawrapper).
Fase 1: prospettiva "Marketing – performance generale" (volumi, mercati, settore ricettivo,
capacità, spesa dei turisti stranieri, confronto tra città, indici di concentrazione).

Documento di architettura: https://claude.ai/artifact/F65E4AyfFjpuGggCQcPbuB
Requisiti di dettaglio: `docs/requisiti.md`.

## Decisioni prese (non rimetterle in discussione senza chiedere)
- Costo di esercizio ~€0/mese. Niente warehouse sempre accesi, niente Airflow/Snowflake/Databricks.
- Orchestrazione: GitHub Actions con cron (`.github/workflows/pipeline.yml`).
- Storage: Cloudflare R2 (S3-compatible). In locale si usa `./data/`.
  Provvisorio (dal 2026-12-11): R2 non è ancora configurato; la CI rigenera i dati da zero nel runner
  (target dbt `local`), quindi gli snapshot storici non si conservano tra un'esecuzione e l'altra.
- Livelli: `raw` (file originali, immutabili) → `bronze` (Parquet) → `silver` (pulito) → `gold` (tabelle per i cruscotti).
- Trasformazioni: dbt-core + dbt-duckdb (`transform/`).
- Cruscotto: sito statico Evidence (`dashboard/`). Metabase solo più avanti, se servirà self-service.
- Pilot: pagina web pubblica e navigabile, filtri su tutte le viste, tema "Roma" (`dashboard/THEME.md`).
  Privata dietro Cloudflare Access fino alla conferma del cliente, poi pubblica.
  Provvisorio (dal 2026-12-11, da rivalutare): pubblicata su GitHub Pages, quindi PUBBLICA
  (`https://<utente>.github.io/tourism-datalake/`). Scelta dell'utente in attesa di Cloudflare.
- Fase 1: SOLO fonti pubbliche (Istat, Eurostat, Banca d'Italia, ENAC / Aeroporti di Roma, Roma Capitale CKAN).
  STR, OAG, City Alliance: non usarli finché non sono verificate le licenze.
- Google Sheets: solo input manuale strutturato (stime, classificazioni). Nessun calcolo nei fogli.
- Datawrapper: fuori dal pilot (piano Free senza tema personalizzato). Non scrivere integrazioni Datawrapper.

## Struttura del repository
- `ingestion/` – un adapter Python per ogni fonte (`ingestion/adapters/<fonte>.py`), eseguito da `ingestion/run.py`.
- `transform/` – progetto dbt: `models/staging` (uno per fonte), `models/intermediate`, `models/marts` (tabelle gold).
- `transform/seeds/` – tabelle di riferimento (territori, mercati, cluster ricettivi).
- `dashboard/` – sito Evidence.
- `docs/` – requisiti e note sulle fonti.

## Regole
- Ogni adapter scrive i file grezzi in `raw/source=<fonte>/date=<AAAA-MM-GG>/` senza modificarli,
  e salta il download se hash o ETag non sono cambiati.
- Ogni riga di dati porta le colonne `fonte` e `snapshot_date`. Non sommare mai dati di fonti diverse.
- Le metriche si calcolano solo in dbt, nei modelli `marts`. Formule di riferimento in `docs/requisiti.md`.
- Ogni modello dbt ha test (`not_null`, `unique`, `accepted_values` dove ha senso) e una descrizione.
- Le rotture di serie (es. introduzione del CIN per le locazioni) vanno segnalate con colonne flag, non nascoste.
- Nomi di tabelle e colonne in inglese, snake_case. Documentazione e commenti per l'utente in italiano.
- Mai committare credenziali: usare variabili d'ambiente (`.env` in locale, secrets di GitHub in CI).

## Comandi
- Installazione: `uv sync` (oppure `pip install -e .`)
- Acquisizione: `python -m ingestion.run --source istat` (o `--all`)
- Trasformazioni: `cd transform && dbt build`
- Test Python: `pytest`
- Cruscotto: `cd dashboard && npm run dev`

## Come lavorare
- Per compiti grandi, proponi prima un piano.
- Usa i subagent in `.claude/agents/` per il lavoro specializzato; la skill `add-source` per aggiungere una fonte.
- Prima di dire che un lavoro è finito: esegui test Python e `dbt build`, e riporta l'esito.
