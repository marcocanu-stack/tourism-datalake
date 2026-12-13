"""Adapter Eurostat: confronto di Roma con le capitali europee (Parigi, Madrid, Berlino, Lisbona, Vienna).

API: SDMX 2.1 di Eurostat, formato SDMX-CSV 1.0
(https://ec.europa.eu/eurostat/api/dissemination/sdmx/2.1/data/<dataset>/<chiave>?format=SDMX-CSV).
Dataset, ordine delle dimensioni e codici verificati sui DSD e sulle codelist il 2026-12-13
(dettagli e limiti in docs/fonti.md, scheda "eurostat").

Si scaricano solo le righe utili, filtrando nella chiave territori, unità e residenza:

| tabella bronze                         | dataset         | contenuto                                              |
|----------------------------------------|-----------------|--------------------------------------------------------|
| nights_nuts3_annual                    | tour_occ_nin3   | presenze per NUTS3 (dal 2020)                          |
| nights_nuts2_annual                    | tour_occ_nin2   | presenze per NUTS2 (dal 2008, serie lunga)             |
| arrivals_nuts2_annual                  | tour_occ_arn2   | arrivi per NUTS2 (per la permanenza media)             |
| nights_country_annual                  | tour_occ_ninat  | presenze per paese e UE27 (quote "torta vs fetta")     |
| arrivals_country_annual                | tour_occ_arnat  | arrivi per paese e UE27                                |
| nights_city_annual                     | tour_occ_ninc   | presenze per città (Urban Audit, dal 2020)             |
| short_stay_platforms_nuts3_annual      | tour_ce_oan3    | notti in affitti brevi via piattaforme, NUTS3 (2018→)  |
| short_stay_platforms_city_annual       | tour_ce_oarc    | notti/soggiorni/notti affittate via piattaforme, città |
| short_stay_platforms_nuts2_monthly     | tour_ce_omn12   | idem per mese, NUTS2 e paesi                           |
| air_passengers_airport_annual          | avia_paoa       | passeggeri per aeroporto, annuale                      |
| air_passengers_airport_monthly         | avia_paoa       | passeggeri per aeroporto, mensile                      |

Una richiesta per tabella (11 in tutto), distanziate di REQUEST_PAUSE_S secondi, con retry e backoff su
408/429/5xx ed errori di rete. Un 404 (dataset non disponibile) o un 400 (chiave non valida, per esempio un
codice NUTS eliminato dalla codelist) vengono registrati nel log e la tabella viene saltata senza
fermare le altre. Una risposta 200 vuota (solo intestazione) produce una tabella vuota.
"""

from __future__ import annotations

import io
import logging
import time
from dataclasses import dataclass

import httpx
import polars as pl

from .base import RawFile, SourceAdapter

log = logging.getLogger(__name__)

BASE_URL = "https://ec.europa.eu/eurostat/api/dissemination/sdmx/2.1/data"
SDMX_CSV_ACCEPT = "application/vnd.sdmx.data+csv;version=1.0.0"
START_YEAR = "2008"

# --- territori ---------------------------------------------------------------
# NUTS3 (versione NUTS 2021/2024 usata da Eurostat). I territori NON sono equivalenti:
# Parigi/Berlino/Vienna = la città; Roma = provincia; Madrid = Comunidad; Lisbona = area metropolitana.
# Lisbona: PT170 (Área Metropolitana de Lisboa, NUTS 2021) fino al 2022 (presenze) / 2024 (piattaforme);
# poi NUTS 2024 la divide in PT1A0 (Grande Lisboa) + PT1B0 (Península de Setúbal).
NUTS3 = ["ITI43", "FR101", "DE300", "AT130", "ES300", "PT170", "PT1A0", "PT1B0"]
# NUTS2 corrispondenti (serie dal 2008): Lazio, Île-de-France, Berlin, Wien, Madrid, Lisboa (PT17 → PT1A/PT1B).
NUTS2 = ["ITI4", "FR10", "DE30", "AT13", "ES30", "PT17", "PT1A", "PT1B"]
COUNTRIES = ["IT", "FR", "ES", "DE", "PT", "AT", "EU27_2020"]
# Codelist CITIES (Urban Audit): <paese>001C = città (per Parigi, Madrid, Lisbona e Vienna è la "greater city").
CITIES = ["IT001C", "FR001C", "ES001C", "DE001C", "PT001C", "AT001C"]
# Codelist REP_AIRP: <paese>_<ICAO>. DE_EDDB = Schönefeld fino al 2020, poi BER; DE_EDDT = Tegel (fino al 2020);
# DE_EDDI = Tempelhof (chiuso nel 2008).
AIRPORTS = [
    "IT_LIRF", "IT_LIRA",            # Roma Fiumicino, Ciampino
    "FR_LFPG", "FR_LFPO",            # Parigi CDG, Orly
    "ES_LEMD",                       # Madrid Barajas
    "DE_EDDB", "DE_EDDT", "DE_EDDI",  # Berlino BER/Schönefeld, Tegel, Tempelhof
    "PT_LPPT",                       # Lisbona
    "AT_LOWW",                       # Vienna
]
RESIDENCE = ["DOM", "FOR", "TOTAL"]  # residenti nel paese, non residenti, totale

# --- ordine delle dimensioni dei DSD (TIME_PERIOD escluso) ------------------
DIMS_OCC = ["freq", "c_resid", "unit", "nace_r2", "geo"]
DIMS_OCC_CITY = ["freq", "c_resid", "unit", "nace_r2", "cities"]
DIMS_CE = ["freq", "indic_to", "c_resid", "unit", "geo"]
DIMS_CE_CITY = ["freq", "indic_to", "c_resid", "unit", "cities"]
DIMS_CE_MONTH = ["freq", "indic_to", "c_resid", "month", "unit", "geo"]
DIMS_AVIA = ["freq", "unit", "tra_meas", "rep_airp", "schedule", "tra_cov"]


@dataclass(frozen=True)
class EurostatQuery:
    """Una richiesta SDMX: dataset, dimensioni del DSD in ordine, filtri (lista vuota = tutti), periodo iniziale."""

    table: str
    dataset: str
    dimensions: tuple[str, ...]
    filters: dict[str, list[str]]
    start_period: str | None = START_YEAR

    @property
    def key(self) -> str:
        unknown = set(self.filters) - set(self.dimensions)
        if unknown:
            raise ValueError(f"Dimensioni sconosciute per {self.dataset}: {sorted(unknown)}")
        return ".".join("+".join(self.filters.get(d, [])) for d in self.dimensions)

    @property
    def url(self) -> str:
        url = f"{BASE_URL}/{self.dataset}/{self.key}?format=SDMX-CSV"
        if self.start_period:
            url += f"&startPeriod={self.start_period}"
        return url

    @property
    def raw_name(self) -> str:
        return f"{self.table}.csv"


def _occ(table: str, dataset: str, geo: list[str]) -> EurostatQuery:
    return EurostatQuery(
        table, dataset, tuple(DIMS_OCC),
        {"freq": ["A"], "c_resid": RESIDENCE, "unit": ["NR"], "geo": geo},
    )


QUERIES: list[EurostatQuery] = [
    _occ("nights_nuts3_annual", "tour_occ_nin3", NUTS3),
    _occ("nights_nuts2_annual", "tour_occ_nin2", NUTS2),
    _occ("arrivals_nuts2_annual", "tour_occ_arn2", NUTS2),
    _occ("nights_country_annual", "tour_occ_ninat", COUNTRIES),
    _occ("arrivals_country_annual", "tour_occ_arnat", COUNTRIES),
    EurostatQuery(
        "nights_city_annual", "tour_occ_ninc", tuple(DIMS_OCC_CITY),
        {"freq": ["A"], "c_resid": RESIDENCE, "unit": ["NR"], "cities": CITIES},
    ),
    EurostatQuery(
        "short_stay_platforms_nuts3_annual", "tour_ce_oan3", tuple(DIMS_CE),
        {"freq": ["A"], "indic_to": ["NGT_SP"], "c_resid": RESIDENCE, "unit": ["NR"],
         "geo": NUTS3 + COUNTRIES},
    ),
    EurostatQuery(
        "short_stay_platforms_city_annual", "tour_ce_oarc", tuple(DIMS_CE_CITY),
        {"freq": ["A"], "indic_to": ["NGT_SP", "STY", "LSTY"], "c_resid": RESIDENCE, "unit": ["NR"],
         "cities": CITIES},
    ),
    EurostatQuery(
        "short_stay_platforms_nuts2_monthly", "tour_ce_omn12", tuple(DIMS_CE_MONTH),
        {"freq": ["A"], "indic_to": ["NGT_SP", "STY", "LSTY"], "c_resid": RESIDENCE, "unit": ["NR"],
         "geo": NUTS2 + COUNTRIES},
    ),
    EurostatQuery(
        "air_passengers_airport_annual", "avia_paoa", tuple(DIMS_AVIA),
        {"freq": ["A"], "unit": ["PAS"], "tra_meas": ["PAS_CRD", "PAS_CRD_ARR", "PAS_CRD_DEP"],
         "rep_airp": AIRPORTS, "schedule": ["TOTAL"], "tra_cov": ["TOTAL"]},
    ),
    EurostatQuery(
        "air_passengers_airport_monthly", "avia_paoa", tuple(DIMS_AVIA),
        {"freq": ["M"], "unit": ["PAS"], "tra_meas": ["PAS_CRD", "PAS_CRD_ARR", "PAS_CRD_DEP"],
         "rep_airp": AIRPORTS, "schedule": ["TOTAL"], "tra_cov": ["TOTAL"]},
        start_period=f"{START_YEAR}-01",
    ),
]

QUERIES_BY_RAW_NAME = {q.raw_name: q for q in QUERIES}


class EurostatAdapter(SourceAdapter):
    source = "eurostat"

    # pausa tra due richieste consecutive (secondi) e attese di backoff per i retry
    request_pause_s: float = 3.0
    retry_waits_s: tuple[float, ...] = (10.0, 30.0, 90.0)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._last_request_at: float | None = None
        self.skipped: list[dict] = []  # tabelle saltate (404/400), per il riepilogo

    # --- acquisizione ------------------------------------------------------
    def fetch(self) -> list[RawFile]:
        files: list[RawFile] = []
        for q in QUERIES:
            content = self._get(q)
            if content is None:
                continue
            if not content.lstrip(b"\xef\xbb\xbf").startswith(b"DATAFLOW,"):
                raise ValueError(f"Risposta inattesa (non SDMX-CSV) da {q.url}: {content[:200]!r}")
            files.append(RawFile(name=q.raw_name, url=q.url, content=content))
        return files

    def run(self) -> dict:
        summary = super().run()
        summary["skipped"] = self.skipped
        return summary

    def _wait_turn(self) -> None:
        if self._last_request_at is not None:
            remaining = self.request_pause_s - (time.monotonic() - self._last_request_at)
            if remaining > 0:
                time.sleep(remaining)
        self._last_request_at = time.monotonic()

    def _get(self, q: EurostatQuery) -> bytes | None:
        """GET con pausa e retry. None (tabella saltata) se Eurostat risponde 404 o 400."""
        attempts = len(self.retry_waits_s) + 1
        for attempt in range(attempts):
            self._wait_turn()
            try:
                resp = self.http.get(q.url, headers={"Accept": SDMX_CSV_ACCEPT})
            except httpx.TransportError as exc:
                error = f"errore di rete: {exc!r}"
            else:
                if resp.status_code in (400, 404):
                    level = logging.WARNING if resp.status_code == 404 else logging.ERROR
                    log.log(level, "Eurostat: %s saltata (HTTP %s %s) %s",
                            q.table, resp.status_code, _fault(resp.text), q.url)
                    self.skipped.append({"table": q.table, "status": resp.status_code,
                                         "detail": _fault(resp.text)})
                    return None
                if resp.status_code < 400:
                    return resp.content
                if resp.status_code not in (408, 429) and resp.status_code < 500:
                    resp.raise_for_status()
                error = f"HTTP {resp.status_code}"
            if attempt == attempts - 1:
                raise RuntimeError(f"Eurostat: richiesta fallita dopo {attempts} tentativi ({error}): {q.url}")
            wait = self.retry_waits_s[attempt]
            log.warning("Eurostat: %s su %s, nuovo tentativo tra %.0f s", error, q.url, wait)
            time.sleep(wait)
        return None  # non raggiungibile

    # --- conversione -------------------------------------------------------
    def to_bronze(self, raw: RawFile) -> dict[str, pl.DataFrame]:
        q = QUERIES_BY_RAW_NAME.get(raw.name)
        if q is None:
            raise ValueError(f"File grezzo Eurostat non riconosciuto: {raw.name}")
        return {q.table: parse_sdmx_csv(raw.content, q)}


def _fault(text: str) -> str:
    """Messaggio leggibile dal SOAP Fault di Eurostat (o inizio del corpo)."""
    start = text.find("<faultstring>")
    if start >= 0:
        end = text.find("</faultstring>", start)
        return text[start + len("<faultstring>"):end].strip()
    return text[:150].strip()


def parse_sdmx_csv(content: bytes, q: EurostatQuery) -> pl.DataFrame:
    """SDMX-CSV Eurostat → DataFrame tipizzato.

    Colonne: dataflow, last_update (Datetime), <dimensioni del DSD> (String), time_period (String),
    year (Int32), month (Int8, nullo per i dati annuali), obs_value (Int64: tutte le misure scaricate
    sono conteggi), obs_flag (String, flag Eurostat), conf_status (String).
    Per tour_ce_omn12 la dimensione `month` (M01–M12, TOTAL) diventa `month_code` e `month` è il numero.
    """
    df = pl.read_csv(io.BytesIO(content), infer_schema=False, encoding="utf8-lossy")
    df = df.rename({c: c.strip().lower().replace(" ", "_") for c in df.columns})
    dims = list(q.dimensions)
    required = ["dataflow", *dims, "time_period", "obs_value"]
    missing = [c for c in required if c not in df.columns]
    if missing:
        raise ValueError(f"Colonne SDMX mancanti in {q.dataset}: {missing}")
    for col in ("last_update", "obs_flag", "conf_status"):
        if col not in df.columns:
            df = df.with_columns(pl.lit(None, dtype=pl.String).alias(col))

    if df.height:
        flows = set(df["dataflow"].str.extract(r":([A-Za-z0-9_$]+)\(", 1).str.to_lowercase())
        if flows != {q.dataset.lower()}:
            raise ValueError(f"Dataflow inattesi in {q.raw_name}: {flows}")

    if "month" in dims:
        df = df.rename({"month": "month_code"})
        dims = ["month_code" if d == "month" else d for d in dims]
        month = (
            pl.when(pl.col("month_code").str.contains(r"^M\d{2}$"))
            .then(pl.col("month_code").str.slice(1, 2).cast(pl.Int8))
            .otherwise(None)
        )
    else:
        period = pl.col("time_period")
        month = (
            pl.when(period.str.contains(r"^\d{4}-\d{2}$"))
            .then(period.str.slice(5, 2).cast(pl.Int8))
            .otherwise(None)
        )

    value = pl.col("obs_value").str.strip_chars().replace("", None).cast(pl.Float64)
    fractional = df.filter((value.is_not_null()) & (value != value.round(0)))
    if fractional.height:
        raise ValueError(f"Valori non interi in {q.dataset}: {fractional['obs_value'].head(5).to_list()}")

    df = df.with_columns(
        pl.col("last_update").str.strip_chars().str.strptime(pl.Datetime, "%d/%m/%y %H:%M:%S", strict=False),
        pl.col("time_period").str.slice(0, 4).cast(pl.Int32).alias("year"),
        month.cast(pl.Int8).alias("month"),
        value.cast(pl.Int64).alias("obs_value"),
        pl.col("obs_flag").str.strip_chars().replace("", None),
        pl.col("conf_status").str.strip_chars().replace("", None),
    )
    cols = ["dataflow", "last_update", *dims, "time_period", "year", "month",
            "obs_value", "obs_flag", "conf_status"]
    return df.select(cols)
