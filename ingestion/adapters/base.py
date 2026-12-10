"""Classe base per gli adapter di acquisizione.

Ogni adapter:
1. scarica i file originali e li salva immutati nel livello raw,
   saltando il download se il contenuto non è cambiato (hash SHA-256);
2. li converte in Parquet nel livello bronze, con le colonne `fonte` e `snapshot_date`.

Lo storage è locale (`./data`) oppure R2/S3 se è impostata DATA_ROOT=s3://bucket.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import logging
import os
from abc import ABC, abstractmethod
from dataclasses import dataclass

import fsspec
import httpx
import polars as pl

log = logging.getLogger(__name__)

DATA_ROOT = os.environ.get("DATA_ROOT", "./data")


def storage_options() -> dict:
    """Credenziali per R2/S3 lette dall'ambiente (vuote in locale)."""
    if not DATA_ROOT.startswith("s3://"):
        return {}
    return {
        "key": os.environ["R2_ACCESS_KEY_ID"],
        "secret": os.environ["R2_SECRET_ACCESS_KEY"],
        "client_kwargs": {"endpoint_url": os.environ["R2_ENDPOINT_URL"]},
    }


@dataclass
class RawFile:
    name: str      # nome del file salvato, es. "presenze_mensili.csv"
    url: str       # URL di origine
    content: bytes


class SourceAdapter(ABC):
    """Da estendere per ogni fonte. Implementare `fetch` e `to_bronze`."""

    source: str  # identificativo breve, es. "istat"

    def __init__(self, snapshot_date: dt.date | None = None):
        self.snapshot_date = snapshot_date or dt.date.today()
        self.fs, _ = fsspec.core.url_to_fs(DATA_ROOT, **storage_options())
        self.http = httpx.Client(timeout=120, follow_redirects=True)

    # --- da implementare -------------------------------------------------
    @abstractmethod
    def fetch(self) -> list[RawFile]:
        """Scarica i file originali dalla fonte."""

    @abstractmethod
    def to_bronze(self, raw: RawFile) -> dict[str, pl.DataFrame]:
        """Converte un file grezzo in una o più tabelle {nome_tabella: DataFrame}."""

    # --- logica comune ---------------------------------------------------
    def _path(self, *parts: str) -> str:
        return "/".join([DATA_ROOT.rstrip("/"), *parts])

    def _hash_index_path(self) -> str:
        return self._path("raw", f"source={self.source}", "_hashes.json")

    def _load_hashes(self) -> dict[str, str]:
        path = self._hash_index_path()
        if not self.fs.exists(path):
            return {}
        with self.fs.open(path, "r") as f:
            return json.load(f)

    def _save_hashes(self, hashes: dict[str, str]) -> None:
        self.fs.makedirs(self._path("raw", f"source={self.source}"), exist_ok=True)
        with self.fs.open(self._hash_index_path(), "w") as f:
            json.dump(hashes, f, indent=2)

    def run(self) -> dict:
        """Esegue acquisizione + conversione. Restituisce un riepilogo per il log delle esecuzioni."""
        date = self.snapshot_date.isoformat()
        hashes = self._load_hashes()
        summary = {"source": self.source, "snapshot_date": date, "files": []}

        for raw in self.fetch():
            digest = hashlib.sha256(raw.content).hexdigest()
            if hashes.get(raw.name) == digest:
                log.info("%s/%s invariato, salto", self.source, raw.name)
                summary["files"].append({"name": raw.name, "status": "unchanged"})
                continue

            raw_dir = self._path("raw", f"source={self.source}", f"date={date}")
            self.fs.makedirs(raw_dir, exist_ok=True)
            with self.fs.open(f"{raw_dir}/{raw.name}", "wb") as f:
                f.write(raw.content)

            rows = 0
            for table, df in self.to_bronze(raw).items():
                df = df.with_columns(
                    pl.lit(self.source).alias("fonte"),
                    pl.lit(self.snapshot_date).alias("snapshot_date"),
                )
                out_dir = self._path("bronze", self.source, table, f"snapshot_date={date}")
                self.fs.makedirs(out_dir, exist_ok=True)
                with self.fs.open(f"{out_dir}/data.parquet", "wb") as f:
                    df.write_parquet(f)
                rows += df.height

            hashes[raw.name] = digest
            summary["files"].append({"name": raw.name, "status": "updated", "rows": rows})

        self._save_hashes(hashes)
        return summary
