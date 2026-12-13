"""Test offline dell'adapter Eurostat (nessuna richiesta di rete).

Le fixture in tests/fixtures/eurostat/ sono estratti delle risposte reali del 2026-12-13:
- nights_nuts3_annual.csv / nights_city_annual.csv: risposte complete (tour_occ_nin3, tour_occ_ninc);
- short_stay_platforms_nuts2_monthly.csv: righe di tour_ce_omn12 per il Lazio (ITI4), 2024 e 2026;
- air_passengers_airport_monthly.csv: righe di avia_paoa per Fiumicino 2024 e Tegel ott–dic 2020;
- fault_404.xml / fault_400.xml: SOAP Fault restituiti da Eurostat (dataset inesistente, codice non valido).
"""

from __future__ import annotations

import datetime as dt
from pathlib import Path

import httpx
import polars as pl
import pytest

from ingestion.adapters import base, eurostat

FIXTURES = Path(__file__).parent / "fixtures" / "eurostat"


def _q(table: str) -> eurostat.EurostatQuery:
    return next(q for q in eurostat.QUERIES if q.table == table)


def _raw(table: str) -> base.RawFile:
    return base.RawFile(name=f"{table}.csv", url="https://example.org",
                        content=(FIXTURES / f"{table}.csv").read_bytes())


@pytest.fixture
def adapter(tmp_path, monkeypatch):
    monkeypatch.setattr(base, "DATA_ROOT", str(tmp_path))
    a = eurostat.EurostatAdapter(snapshot_date=dt.date(2026, 12, 13))
    a.request_pause_s = 0
    a.retry_waits_s = (0, 0)
    return a


def _mock_http(adapter, handler):
    adapter.http = httpx.Client(transport=httpx.MockTransport(handler))


# --- costruzione delle richieste ---------------------------------------------


def test_query_urls():
    base_url = "https://ec.europa.eu/eurostat/api/dissemination/sdmx/2.1/data"
    assert _q("nights_nuts3_annual").url == (
        f"{base_url}/tour_occ_nin3/A.DOM+FOR+TOTAL.NR..ITI43+FR101+DE300+AT130+ES300+PT170+PT1A0+PT1B0"
        "?format=SDMX-CSV&startPeriod=2008"
    )
    assert _q("short_stay_platforms_nuts2_monthly").key == (
        "A.NGT_SP+STY+LSTY.DOM+FOR+TOTAL..NR."
        "ITI4+FR10+DE30+AT13+ES30+PT17+PT1A+PT1B+IT+FR+ES+DE+PT+AT+EU27_2020"
    )
    assert _q("air_passengers_airport_monthly").url == (
        f"{base_url}/avia_paoa/M.PAS.PAS_CRD+PAS_CRD_ARR+PAS_CRD_DEP."
        "IT_LIRF+IT_LIRA+FR_LFPG+FR_LFPO+ES_LEMD+DE_EDDB+DE_EDDT+DE_EDDI+PT_LPPT+AT_LOWW.TOTAL.TOTAL"
        "?format=SDMX-CSV&startPeriod=2008-01"
    )


def test_every_key_has_one_position_per_dimension():
    for q in eurostat.QUERIES:
        assert q.key.count(".") == len(q.dimensions) - 1, q.table
    assert len({q.table for q in eurostat.QUERIES}) == len(eurostat.QUERIES)
    with pytest.raises(ValueError):
        _ = eurostat.EurostatQuery("t", "d", ("freq", "geo"), {"nope": ["x"]}).key


def test_no_start_period():
    q = eurostat.EurostatQuery("t", "tour_occ_ninc", ("freq",), {"freq": ["A"]}, start_period=None)
    assert q.url.endswith("/tour_occ_ninc/A?format=SDMX-CSV")


# --- acquisizione ------------------------------------------------------------


def test_fetch_sends_csv_accept_and_skips_404_and_400(adapter):
    seen = []
    csv = (FIXTURES / "nights_nuts3_annual.csv").read_bytes()

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request)
        if "/tour_occ_arn2/" in str(request.url):
            return httpx.Response(404, content=(FIXTURES / "fault_404.xml").read_bytes())
        if "/tour_ce_oarc/" in str(request.url):
            return httpx.Response(400, content=(FIXTURES / "fault_400.xml").read_bytes())
        return httpx.Response(200, content=csv)

    _mock_http(adapter, handler)
    files = adapter.fetch()
    assert len(seen) == len(eurostat.QUERIES)
    assert seen[0].headers["Accept"] == eurostat.SDMX_CSV_ACCEPT
    names = [f.name for f in files]
    assert "arrivals_nuts2_annual.csv" not in names
    assert "short_stay_platforms_city_annual.csv" not in names
    assert len(names) == len(eurostat.QUERIES) - 2
    assert [s["status"] for s in adapter.skipped] == [404, 400]
    assert "ERR_NOT_FOUND_2" in adapter.skipped[0]["detail"]
    assert "GEO=ITE43" in adapter.skipped[1]["detail"]


def test_fetch_retries_on_429_then_succeeds(adapter):
    calls = {"n": 0}
    csv = (FIXTURES / "nights_nuts3_annual.csv").read_bytes()

    def handler(request):
        calls["n"] += 1
        if calls["n"] in (1, 2):
            return httpx.Response(429 if calls["n"] == 1 else 503)
        return httpx.Response(200, content=csv)

    _mock_http(adapter, handler)
    assert len(adapter.fetch()) == len(eurostat.QUERIES)
    assert calls["n"] == len(eurostat.QUERIES) + 2


def test_fetch_gives_up_after_retries(adapter):
    _mock_http(adapter, lambda request: httpx.Response(503))
    with pytest.raises(RuntimeError, match="3 tentativi"):
        adapter.fetch()


def test_fetch_rejects_non_csv_response(adapter):
    _mock_http(adapter, lambda request: httpx.Response(200, text="<html>maintenance</html>"))
    with pytest.raises(ValueError, match="non SDMX-CSV"):
        adapter.fetch()


def test_run_writes_bronze_and_skips_unchanged(adapter, tmp_path):
    def handler(request):
        table = next(q.table for q in eurostat.QUERIES if q.url == str(request.url))
        path = FIXTURES / f"{table}.csv"
        if not path.exists():
            return httpx.Response(404, content=(FIXTURES / "fault_404.xml").read_bytes())
        return httpx.Response(200, content=path.read_bytes())

    _mock_http(adapter, handler)
    summary = adapter.run()
    updated = {f["name"] for f in summary["files"] if f["status"] == "updated"}
    assert "nights_nuts3_annual.csv" in updated
    out = tmp_path / "bronze" / "eurostat" / "nights_nuts3_annual" / "snapshot_date=2026-12-13" / "data.parquet"
    df = pl.read_parquet(out)
    assert set(df["fonte"]) == {"eurostat"}
    assert len(summary["skipped"]) == len(eurostat.QUERIES) - 4  # tavole senza fixture

    adapter.skipped = []
    again = adapter.run()
    assert {f["status"] for f in again["files"]} == {"unchanged"}


# --- conversione -------------------------------------------------------------


def test_nights_nuts3_schema_and_istat_reconciliation(adapter):
    df = adapter.to_bronze(_raw("nights_nuts3_annual"))["nights_nuts3_annual"]
    assert df.schema["geo"] == pl.String
    assert df.schema["obs_value"] == pl.Int64
    assert df.schema["year"] == pl.Int32
    assert df.schema["month"] == pl.Int8
    assert df.schema["last_update"] == pl.Datetime("us")
    assert df["month"].is_null().all()
    assert df.columns[:7] == ["dataflow", "last_update", "freq", "c_resid", "unit", "nace_r2", "geo"]

    def v(geo, year, res):
        return df.filter((pl.col("geo") == geo) & (pl.col("year") == year) & (pl.col("c_resid") == res))[
            "obs_value"
        ].item()

    # totali di controllo Istat, provincia di Roma (ITE43 in Istat = ITI43 in Eurostat)
    assert (v("ITI43", 2024, "TOTAL"), v("ITI43", 2024, "DOM"), v("ITI43", 2024, "FOR")) == (
        47_220_329, 13_345_736, 33_874_593)
    assert (v("ITI43", 2025, "TOTAL"), v("ITI43", 2025, "DOM"), v("ITI43", 2025, "FOR")) == (
        56_002_908, 13_320_563, 42_682_345)
    # cambio di codice di Lisbona: PT170 fino al 2022, poi PT1A0 + PT1B0
    years = df.group_by("geo").agg(pl.col("year").min().alias("lo"), pl.col("year").max().alias("hi"))
    spans = {r["geo"]: (r["lo"], r["hi"]) for r in years.iter_rows(named=True)}
    assert spans["PT170"] == (2020, 2022) and spans["PT1A0"] == (2023, 2025)
    # flag di osservazione conservati (Parigi 2020–2021 stimati)
    assert set(df.filter(pl.col("obs_flag").is_not_null())["obs_flag"]) == {"e"}
    assert set(df.filter(pl.col("obs_flag") == "e")["geo"]) == {"FR101"}


def test_nights_city(adapter):
    df = adapter.to_bronze(_raw("nights_city_annual"))["nights_city_annual"]
    assert set(df["cities"]) == set(eurostat.CITIES)
    roma = df.filter((pl.col("cities") == "IT001C") & (pl.col("year") == 2024) & (pl.col("c_resid") == "TOTAL"))
    assert roma["obs_value"].item() == 42_705_319  # = Istat, comune di Roma 058091


def test_short_stay_monthly_month_dimension(adapter):
    df = adapter.to_bronze(_raw("short_stay_platforms_nuts2_monthly"))["short_stay_platforms_nuts2_monthly"]
    assert "month_code" in df.columns and df.schema["month"] == pl.Int8
    y24 = df.filter(pl.col("year") == 2024)
    total = y24.filter(pl.col("month_code") == "TOTAL")
    assert total["month"].is_null().all()
    assert y24.filter(pl.col("month").is_not_null())["obs_value"].sum() == total["obs_value"].item()
    assert sorted(df.filter(pl.col("year") == 2026)["month"].unique().to_list()) == [1, 2, 3]


def test_air_passengers_monthly(adapter):
    df = adapter.to_bronze(_raw("air_passengers_airport_monthly"))["air_passengers_airport_monthly"]
    assert set(df["freq"]) == {"M"}
    lirf = df.filter((pl.col("rep_airp") == "IT_LIRF") & (pl.col("year") == 2024))
    assert lirf.height == 12 and lirf["month"].sort().to_list() == list(range(1, 13))
    assert lirf["obs_value"].sum() == 48_680_785  # = totale annuale avia_paoa 2024
    assert df.filter(pl.col("rep_airp") == "DE_EDDT")["time_period"].max() == "2020-12"


def test_parse_empty_response(adapter):
    header = b"DATAFLOW,LAST UPDATE,freq,c_resid,unit,nace_r2,geo,TIME_PERIOD,OBS_VALUE,OBS_FLAG,CONF_STATUS\n"
    raw = base.RawFile(name="nights_nuts3_annual.csv", url="", content=header)
    df = adapter.to_bronze(raw)["nights_nuts3_annual"]
    assert df.height == 0 and df.schema["obs_value"] == pl.Int64


def test_parse_rejects_wrong_dataflow_and_missing_columns():
    q = _q("nights_city_annual")
    nuts3 = (FIXTURES / "nights_nuts3_annual.csv").read_bytes()
    with pytest.raises(ValueError, match="mancanti"):
        eurostat.parse_sdmx_csv(nuts3, q)  # manca la dimensione `cities`
    q2 = eurostat.EurostatQuery("x", "tour_occ_nin2", q.dimensions[:4] + ("geo",), {})
    with pytest.raises(ValueError, match="Dataflow inattesi"):
        eurostat.parse_sdmx_csv(nuts3, q2)


def test_to_bronze_unknown_file(adapter):
    with pytest.raises(ValueError):
        adapter.to_bronze(base.RawFile(name="altro.csv", url="", content=b""))
