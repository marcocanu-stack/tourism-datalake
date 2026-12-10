# Tourism Datalake

Piattaforma dati per il cruscotto turistico della DMO di Roma: acquisizione automatica da fonti pubbliche,
trasformazioni con dbt + DuckDB, cruscotto statico con Evidence. Costo di esercizio ~€0/mese.

## Avvio rapido

```bash
cp .env.example .env
uv sync --extra dev        # oppure: pip install -e ".[dev]"
uv run pytest
uv run python -m ingestion.run --all
cd transform && uv run dbt build --profiles-dir .
```

## Struttura

| Cartella | Contenuto |
|---|---|
| `ingestion/` | Un adapter per fonte; scrive `data/raw` e `data/bronze` |
| `transform/` | Progetto dbt: staging → intermediate → marts (gold) |
| `dashboard/` | Sito Evidence |
| `docs/` | Requisiti del cliente e schede delle fonti |
| `.claude/` | Istruzioni, subagent e skill per lavorare con Claude Code |

## Lavorare con gli agenti

Aprire la cartella in VS Code con l'estensione Claude Code. Il contesto del progetto è in `CLAUDE.md`.
Subagent disponibili: `source-adapter`, `dbt-modeler`, `data-quality-reviewer`, `dashboard-builder`.
Per aggiungere una fonte: chiedere "aggiungi la fonte X" (skill `add-source`).
