"""Adapter Eurostat (API SDMX 2.1, formato SDMX-CSV).

TODO (subagent source-adapter):
- verificare i codici dei dataset da usare (presenze NUTS3, città, affitti brevi, presenze per paese di residenza);
- verificare endpoint e parametri dell'API sulla documentazione Eurostat;
- definire filtri (paesi, NUTS, periodo) per limitare il volume scaricato.
"""

from __future__ import annotations

import io

import polars as pl

from .base import RawFile, SourceAdapter

BASE_URL = "https://ec.europa.eu/eurostat/api/dissemination/sdmx/2.1/data"

# codice dataset -> nome tabella bronze. Da completare dopo la verifica.
DATASETS: dict[str, str] = {
    # "<codice_dataset>": "<nome_tabella>",
}


class EurostatAdapter(SourceAdapter):
    source = "eurostat"

    def fetch(self) -> list[RawFile]:
        files = []
        for code in DATASETS:
            url = f"{BASE_URL}/{code}?format=SDMX-CSV"
            resp = self.http.get(url)
            resp.raise_for_status()
            files.append(RawFile(name=f"{code}.csv", url=url, content=resp.content))
        return files

    def to_bronze(self, raw: RawFile) -> dict[str, pl.DataFrame]:
        code = raw.name.removesuffix(".csv")
        df = pl.read_csv(io.BytesIO(raw.content), infer_schema_length=10_000)
        return {DATASETS[code]: df}
