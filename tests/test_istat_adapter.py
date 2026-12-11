"""Test offline dell'adapter Istat (nessuna richiesta di rete).

Le fixture in tests/fixtures/istat/ sono estratti delle risposte reali del 2026-12-10:
- sdmx_annuale.csv / sdmx_mensile.csv: righe dell'SDMX-CSV (provincia di Roma, ITE43);
- DCSC_Occupancy_sample.zip: stessa struttura dello ZIP Istat, con le sole righe di Roma (058091)
  e Ala di Stura (001003) per i dati comunali, e alcune provenienze per la provincia di Roma.
"""

from __future__ import annotations

import datetime as dt
from pathlib import Path

import httpx
import polars as pl
import pytest

from ingestion.adapters import base, istat

FIXTURES = Path(__file__).parent / "fixtures" / "istat"


def _raw(name: str, fixture: str) -> base.RawFile:
    return base.RawFile(name=name, url="https://example.org", content=(FIXTURES / fixture).read_bytes())


@pytest.fixture
def adapter(tmp_path, monkeypatch):
    monkeypatch.setattr(base, "DATA_ROOT", str(tmp_path))
    a = istat.IstatAdapter(snapshot_date=dt.date(2026, 12, 10))
    a.request_pause_s = 0
    a.retry_waits_s = (0, 0)
    return a


# --- costruzione delle richieste ---------------------------------------------


def test_sdmx_queries_urls():
    urls = {q.table: q.url for q in istat.SDMX_QUERIES}
    assert urls == {
        "movimento_clienti_annuale": "https://esploradati.istat.it/SDMXWS/rest/data/122_54_DF_DCSC_TUR_9/"
        "A.ITE43.AR+NI.N..551_553..ALL.ALL.ALL.TOT?startPeriod=2008",
        "movimento_clienti_mensile": "https://esploradati.istat.it/SDMXWS/rest/data/122_54_DF_DCSC_TUR_3/"
        "M.ITE43.AR+NI.N..551_553..ALL.ALL.ALL.TOT?startPeriod=2008-01",
    }


def test_sdmx_key_has_one_position_per_dimension():
    q = istat.SdmxQuery("t", "df", {"FREQ": ["A"], "REF_AREA": ["ITE43", "IT"]}, "2020")
    assert q.key.count(".") == len(istat.SDMX_DIMENSIONS) - 1
    assert q.key.startswith("A.ITE43+IT.")
    with pytest.raises(ValueError):
        _ = istat.SdmxQuery("t", "df", {"NOPE": ["x"]}, "2020").key


def _mock_http(adapter, handler):
    adapter.http = httpx.Client(transport=httpx.MockTransport(handler))


def test_fetch_sends_csv_accept_and_skips_404(adapter):
    seen = []
    csv = (FIXTURES / "sdmx_annuale.csv").read_bytes()
    zip_bytes = (FIXTURES / "DCSC_Occupancy_sample.zip").read_bytes()

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request)
        if "DCSC_TUR_3" in str(request.url):
            return httpx.Response(404, text="NoRecordsFound")
        if request.url.path.endswith(".zip"):
            return httpx.Response(200, content=zip_bytes)
        return httpx.Response(200, content=csv)

    _mock_http(adapter, handler)
    files = adapter.fetch()
    assert [f.name for f in files] == ["movimento_clienti_annuale.csv", istat.BULK_RAW_NAME]
    assert seen[0].headers["Accept"] == istat.SDMX_CSV_ACCEPT
    assert len(seen) == 3


def test_fetch_retries_on_429_then_succeeds(adapter):
    calls = {"n": 0}
    csv = (FIXTURES / "sdmx_annuale.csv").read_bytes()
    zip_bytes = (FIXTURES / "DCSC_Occupancy_sample.zip").read_bytes()

    def handler(request):
        calls["n"] += 1
        if calls["n"] == 1:
            return httpx.Response(429)
        if request.url.path.endswith(".zip"):
            return httpx.Response(200, content=zip_bytes)
        return httpx.Response(200, content=csv)

    _mock_http(adapter, handler)
    assert len(adapter.fetch()) == 3
    assert calls["n"] == 4


def test_fetch_gives_up_after_retries(adapter):
    _mock_http(adapter, lambda request: httpx.Response(503))
    with pytest.raises(RuntimeError, match="3 tentativi"):
        adapter.fetch()


def test_fetch_rejects_non_csv_response(adapter):
    _mock_http(adapter, lambda request: httpx.Response(200, text="<html>blocked</html>"))
    with pytest.raises(ValueError, match="non SDMX-CSV"):
        adapter.fetch()


# --- conversione SDMX-CSV ----------------------------------------------------


def test_to_bronze_sdmx_annual(adapter):
    out = adapter.to_bronze(_raw("movimento_clienti_annuale.csv", "sdmx_annuale.csv"))
    df = out["movimento_clienti_annuale"]
    assert df.schema["ref_area"] == pl.String
    assert df.schema["obs_value"] == pl.Int64
    assert df.schema["year"] == pl.Int32
    assert df["month"].is_null().all()
    assert set(df["freq"]) == {"A"}

    def value(year, dt_, type_, country):
        return df.filter(
            (pl.col("year") == year) & (pl.col("data_type") == dt_)
            & (pl.col("type_accommodation") == type_) & (pl.col("country_res_guests") == country)
        )["obs_value"].item()

    # presenze provincia di Roma 2024: totale = italiani + stranieri
    assert value(2024, "NI", "ALL", "WORLD") == 47_220_329
    assert value(2024, "NI", "ALL", "IT") + value(2024, "NI", "ALL", "WRL_X_ITA") == 47_220_329
    # osservazione mancante: valore nullo, stato "-"
    missing = df.filter(pl.col("country_res_guests") == "AME_N_OTH")
    assert missing["obs_value"].is_null().all() and set(missing["obs_status"]) == {"-"}


def test_to_bronze_sdmx_monthly(adapter):
    df = adapter.to_bronze(_raw("movimento_clienti_mensile.csv", "sdmx_mensile.csv"))["movimento_clienti_mensile"]
    assert set(df["freq"]) == {"M"}
    assert df.schema["month"] == pl.Int8
    assert sorted(df["time_period"].unique()) == ["2015-12", "2024-01", "2024-02"]
    # prima del 2016 Istat non pubblica il totale mensile WORLD: solo IT e WRL_X_ITA
    assert set(df.filter(pl.col("year") == 2015)["country_res_guests"]) == {"IT", "WRL_X_ITA"}
    assert df.filter(pl.col("time_period") == "2024-01")["month"].unique().to_list() == [1]


def test_to_bronze_unknown_file(adapter):
    with pytest.raises(ValueError):
        adapter.to_bronze(base.RawFile(name="altro.csv", url="", content=b""))


# --- conversione ZIP (Excel comunali e provinciali) --------------------------


@pytest.fixture
def bulk(adapter):
    return adapter.to_bronze(_raw(istat.BULK_RAW_NAME, "DCSC_Occupancy_sample.zip"))


def test_bulk_tables(bulk):
    assert set(bulk) == {istat.T_COM_ANNUALE, istat.T_COM_MENSILE, istat.T_PROV_PAESE_TIPO}


def test_municipal_annual(bulk):
    df = bulk[istat.T_COM_ANNUALE]
    assert df.schema["municipality_code"] == pl.String
    assert df.schema["obs_value"] == pl.Int64
    assert set(df["municipality_code"]) == {"058091", "001003"}
    roma = df.filter((pl.col("municipality_code") == "058091") & (pl.col("year") == 2024))
    assert roma.height == 18  # 2 misure × 3 tipologie × 3 residenze

    def v(type_, res):
        return roma.filter(
            (pl.col("data_type") == "NI") & (pl.col("type_accommodation") == type_)
            & (pl.col("country_res_guests") == res)
        )["obs_value"].item()

    assert v("ALL", "WORLD") == 42_705_319
    assert v("ALL", "IT") == 11_405_303
    assert v("HOTELLIKE", "WORLD") + v("OTHER", "WORLD") == v("ALL", "WORLD")
    # flag (f) = rottura di serie 2025 (locazioni non imprenditoriali)
    assert set(df.filter(pl.col("year") == 2025)["flag"]) == {"(f)"}
    # dati oscurati per segreto statistico: valore nullo, stato "(*)"
    hidden = df.filter(pl.col("obs_status") == "(*)")
    assert hidden.height > 0 and hidden["obs_value"].is_null().all()


def test_municipal_monthly(bulk):
    df = bulk[istat.T_COM_MENSILE]
    roma = df.filter((pl.col("municipality_code") == "058091") & (pl.col("year") == 2024))
    assert roma.height == 24
    assert roma.filter(pl.col("time_period") == "2024-01")["month"].unique().to_list() == [1]
    total = roma.filter(pl.col("data_type") == "NI")["obs_value"].sum()
    assert total == 42_705_319  # = presenze annuali del foglio annuale


def test_provincial_by_residence(bulk):
    df = bulk[istat.T_PROV_PAESE_TIPO]
    assert set(df["province_code"]) == {"058"}
    assert set(df["type_accommodation"]) == set(istat.PROVINCIAL_TYPE_LABELS.values())
    ni = df.filter(pl.col("data_type") == "NI")

    def v(res, type_="ALL"):
        return ni.filter((pl.col("residence_code") == res) & (pl.col("type_accommodation") == type_))[
            "obs_value"
        ].item()

    assert v("000") == 47_220_329  # coincide con l'SDMX (ITE43, ALL, WORLD, 2024)
    assert v("888") + v("999") == v("000")  # estero + Italia = totale
    assert v("400") == 7_590_281  # Stati Uniti
    parts = [c for c in istat.PROVINCIAL_TYPE_LABELS.values() if c != "ALL"]
    assert sum(v("000", c) for c in parts) == v("000")


def test_excel_header_change_is_detected():
    with pytest.raises(ValueError, match="non riconosciuta"):
        istat._lookup(istat.MUNICIPAL_TYPE_LABELS, "Esercizi glamping / Glamping", "tipologia")
