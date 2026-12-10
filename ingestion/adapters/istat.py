"""Adapter Istat (API SDMX di esploradati.istat.it).

TODO (subagent source-adapter):
- individuare i dataflow per: movimento dei clienti negli esercizi ricettivi (mensile e annuale,
  per comune/provincia, paese di residenza, tipologia ricettiva) e capacità degli esercizi ricettivi;
- verificare endpoint, chiavi di filtro (territorio Roma: comune 058091, provincia RM) e formato CSV;
- gestire i limiti di frequenza dell'API (pause tra le richieste, retry).
"""

from __future__ import annotations

import io

import polars as pl

from .base import RawFile, SourceAdapter

BASE_URL = "https://esploradati.istat.it/SDMXWS/rest/data"

# id dataflow -> (chiave di filtro SDMX, nome tabella bronze). Da completare dopo la verifica.
DATAFLOWS: dict[str, tuple[str, str]] = {
    # "<dataflow_id>": ("<chiave>", "<nome_tabella>"),
}


class IstatAdapter(SourceAdapter):
    source = "istat"

    def fetch(self) -> list[RawFile]:
        files = []
        for flow, (key, _table) in DATAFLOWS.items():
            url = f"{BASE_URL}/{flow}/{key}"
            resp = self.http.get(url, headers={"Accept": "application/vnd.sdmx.data+csv;version=1.0.0"})
            resp.raise_for_status()
            files.append(RawFile(name=f"{flow}.csv", url=url, content=resp.content))
        return files

    def to_bronze(self, raw: RawFile) -> dict[str, pl.DataFrame]:
        flow = raw.name.removesuffix(".csv")
        df = pl.read_csv(io.BytesIO(raw.content), infer_schema_length=10_000)
        return {DATAFLOWS[flow][1]: df}
