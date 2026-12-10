"""Verifica la logica comune degli adapter: salvataggio raw, bronze e salto dei file invariati."""

import datetime as dt

import polars as pl

from ingestion.adapters import base


class FakeAdapter(base.SourceAdapter):
    source = "fake"
    payload = b"anno,presenze\n2025,100\n"

    def fetch(self):
        return [base.RawFile(name="dati.csv", url="https://example.org/dati.csv", content=self.payload)]

    def to_bronze(self, raw):
        return {"presenze": pl.DataFrame({"anno": [2025], "presenze": [100]})}


def test_run_writes_raw_and_bronze_then_skips_unchanged(tmp_path, monkeypatch):
    monkeypatch.setattr(base, "DATA_ROOT", str(tmp_path))
    day = dt.date(2026, 12, 9)

    first = FakeAdapter(snapshot_date=day).run()
    assert first["files"][0]["status"] == "updated"
    assert (tmp_path / "raw/source=fake/date=2026-12-09/dati.csv").exists()

    bronze = pl.read_parquet(tmp_path / "bronze/fake/presenze/snapshot_date=2026-12-09/data.parquet")
    assert bronze["fonte"].to_list() == ["fake"]
    assert bronze["snapshot_date"].to_list() == [day]

    second = FakeAdapter(snapshot_date=day).run()
    assert second["files"][0]["status"] == "unchanged"
