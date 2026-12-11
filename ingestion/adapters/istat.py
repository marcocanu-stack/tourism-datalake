"""Adapter Istat: movimento dei clienti negli esercizi ricettivi (arrivi e presenze).

Fonti (verificate il 2026-12-10 su esploradati.istat.it):

1. API SDMX 2.1 (https://esploradati.istat.it/SDMXWS/rest), DSD `IT1:DCSC_TUR(1.0)`,
   livello provinciale (provincia di Roma = REF_AREA `ITE43`, codice NUTS 2010 usato da Istat
   nella codelist CL_ITTER107; il NUTS 2021 sarebbe ITI43 ma non è presente nella codelist).
   - annuale: dataflow `122_54_DF_DCSC_TUR_9` ("Paese di origine - prov"), FREQ=A;
   - mensile: dataflow `122_54_DF_DCSC_TUR_3` ("... per tipo di esercizio - mensili"), FREQ=M.
   I dati per comune NON sono nell'API SDMX (per il comune 058091 il DSD contiene solo la capacità).

2. File di download massivo collegato al dataflow `DF_BULK_DCSC_OCCUPCOLLE`
   (annotazione ATTACHED_DATA_FILES): uno ZIP con tre Excel, da cui si leggono
   - dati comunali annuali (2014→) per residenti/non residenti × alberghiero/extra-alberghiero;
   - dati comunali mensili (ultimi 4 anni), solo totale esercizi;
   - dati provinciali per paese/regione di provenienza × tipologia ricettiva raggruppata (2019→).

Limiti di frequenza: l'API Istat blocca l'IP (anche per 1–2 giorni) oltre ~5 richieste/minuto.
L'adapter fa 3 richieste in tutto, distanziate di REQUEST_PAUSE_S secondi, con retry e backoff.
Le risposte 404 ("NoRecordsFound") vengono registrate nel log e saltate senza far fallire il resto.
"""

from __future__ import annotations

import io
import logging
import re
import time
import zipfile
from dataclasses import dataclass

import fastexcel
import httpx
import polars as pl

from .base import RawFile, SourceAdapter

log = logging.getLogger(__name__)

SDMX_BASE_URL = "https://esploradati.istat.it/SDMXWS/rest/data"
SDMX_CSV_ACCEPT = "application/vnd.sdmx.data+csv;version=1.0.0"
BULK_ZIP_URL = (
    "https://esploradati.istat.it/databrowser/DWL/Servizi/"
    "DCSC_Occupancy_in_collective_accommodation.zip"
)

# Territori (codelist CL_ITTER107). ITE43 = provincia / Città metropolitana di Roma.
REF_AREAS = ["ITE43"]

# Ordine delle dimensioni del DSD DCSC_TUR (posizioni 1–11, TIME_PERIOD a parte).
SDMX_DIMENSIONS = [
    "FREQ",
    "REF_AREA",
    "DATA_TYPE",
    "ADJUSTMENT",
    "TYPE_ACCOMMODATION",
    "ECON_ACTIVITY_NACE_2007",
    "COUNTRY_RES_GUESTS",
    "LOCALITY_TYPE",
    "URBANIZ_DEGREE",
    "COASTAL_AREA",
    "SIZE_BY_NUMBER_ROOMS",
]


@dataclass(frozen=True)
class SdmxQuery:
    """Una richiesta SDMX: dataflow, filtri per dimensione (lista vuota = tutti) e periodo iniziale."""

    table: str
    dataflow: str
    filters: dict[str, list[str]]
    start_period: str

    @property
    def key(self) -> str:
        unknown = set(self.filters) - set(SDMX_DIMENSIONS)
        if unknown:
            raise ValueError(f"Dimensioni sconosciute nel filtro: {sorted(unknown)}")
        return ".".join("+".join(self.filters.get(dim, [])) for dim in SDMX_DIMENSIONS)

    @property
    def url(self) -> str:
        return f"{SDMX_BASE_URL}/{self.dataflow}/{self.key}?startPeriod={self.start_period}"

    @property
    def raw_name(self) -> str:
        return f"{self.table}.csv"


# Filtri comuni: dati grezzi (N), divisione Ateco 551_553 (totale esercizi ricettivi),
# nessuna disaggregazione per tipo di località, urbanizzazione, costa, dimensione.
_COMMON = {
    "REF_AREA": REF_AREAS,
    "DATA_TYPE": ["AR", "NI"],  # AR = arrivi, NI = presenze
    "ADJUSTMENT": ["N"],
    "ECON_ACTIVITY_NACE_2007": ["551_553"],
    "LOCALITY_TYPE": ["ALL"],
    "URBANIZ_DEGREE": ["ALL"],
    "COASTAL_AREA": ["ALL"],
    "SIZE_BY_NUMBER_ROOMS": ["TOT"],
}

SDMX_QUERIES = [
    SdmxQuery(
        table="movimento_clienti_annuale",
        dataflow="122_54_DF_DCSC_TUR_9",
        filters={"FREQ": ["A"], **_COMMON},
        start_period="2008",
    ),
    SdmxQuery(
        table="movimento_clienti_mensile",
        dataflow="122_54_DF_DCSC_TUR_3",
        filters={"FREQ": ["M"], **_COMMON},
        start_period="2008-01",
    ),
]

BULK_RAW_NAME = "DCSC_Occupancy_in_collective_accommodation.zip"

# Tabelle bronze prodotte dallo ZIP
T_COM_ANNUALE = "movimento_clienti_comunale_annuale"
T_COM_MENSILE = "movimento_clienti_comunale_mensile"
T_PROV_PAESE_TIPO = "movimento_clienti_provinciale_paese_tipologia"


class IstatAdapter(SourceAdapter):
    source = "istat"

    # pausa tra due richieste consecutive (secondi) e attese di backoff per i retry
    request_pause_s: float = 20.0
    retry_waits_s: tuple[float, ...] = (60.0, 180.0, 600.0)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._last_request_at: float | None = None

    # --- acquisizione ------------------------------------------------------
    def fetch(self) -> list[RawFile]:
        files: list[RawFile] = []
        for q in SDMX_QUERIES:
            content = self._get(q.url, headers={"Accept": SDMX_CSV_ACCEPT})
            if content is None:
                continue
            if not content.lstrip(b"\xef\xbb\xbf").startswith(b"DATAFLOW,"):
                raise ValueError(f"Risposta inattesa (non SDMX-CSV) da {q.url}: {content[:200]!r}")
            files.append(RawFile(name=q.raw_name, url=q.url, content=content))

        content = self._get(BULK_ZIP_URL)
        if content is not None:
            if not zipfile.is_zipfile(io.BytesIO(content)):
                raise ValueError(f"Il file scaricato da {BULK_ZIP_URL} non è uno ZIP")
            files.append(RawFile(name=BULK_RAW_NAME, url=BULK_ZIP_URL, content=content))
        return files

    def _wait_turn(self) -> None:
        if self._last_request_at is not None:
            remaining = self.request_pause_s - (time.monotonic() - self._last_request_at)
            if remaining > 0:
                time.sleep(remaining)
        self._last_request_at = time.monotonic()

    def _get(self, url: str, headers: dict | None = None) -> bytes | None:
        """GET con pausa tra richieste e retry con backoff. None se la fonte risponde 404."""
        attempts = len(self.retry_waits_s) + 1
        for attempt in range(attempts):
            self._wait_turn()
            try:
                resp = self.http.get(url, headers=headers or {})
            except httpx.TransportError as exc:
                error = f"errore di rete: {exc!r}"
            else:
                if resp.status_code == 404:
                    log.warning("Istat: nessun dato (404 %s) per %s", resp.text[:100].strip(), url)
                    return None
                if resp.status_code < 400:
                    return resp.content
                if resp.status_code not in (408, 413, 429) and resp.status_code < 500:
                    resp.raise_for_status()
                error = f"HTTP {resp.status_code}"
            if attempt == attempts - 1:
                raise RuntimeError(f"Istat: richiesta fallita dopo {attempts} tentativi ({error}): {url}")
            wait = self.retry_waits_s[attempt]
            log.warning("Istat: %s su %s, nuovo tentativo tra %.0f s", error, url, wait)
            time.sleep(wait)
        return None  # non raggiungibile

    # --- conversione -------------------------------------------------------
    def to_bronze(self, raw: RawFile) -> dict[str, pl.DataFrame]:
        if raw.name == BULK_RAW_NAME:
            return parse_bulk_zip(raw.content)
        for q in SDMX_QUERIES:
            if raw.name == q.raw_name:
                return {q.table: parse_sdmx_csv(raw.content)}
        raise ValueError(f"File grezzo Istat non riconosciuto: {raw.name}")


# =============================================================================
# SDMX-CSV
# =============================================================================


def parse_sdmx_csv(content: bytes) -> pl.DataFrame:
    """SDMX-CSV → DataFrame tipizzato. Tutti i codici restano stringhe; obs_value è Int64."""
    df = pl.read_csv(io.BytesIO(content), infer_schema=False, encoding="utf8-lossy")
    df = df.rename({c: c.strip().lower() for c in df.columns})
    required = ["dataflow", *(d.lower() for d in SDMX_DIMENSIONS), "time_period", "obs_value"]
    missing = [c for c in required if c not in df.columns]
    if missing:
        raise ValueError(f"Colonne SDMX mancanti: {missing}")

    period = pl.col("time_period")
    df = df.with_columns(
        pl.col("obs_value").str.strip_chars().replace("", None).cast(pl.Float64).cast(pl.Int64),
        period.str.slice(0, 4).cast(pl.Int32).alias("year"),
        pl.when(period.str.contains(r"^\d{4}-\d{2}$"))
        .then(period.str.slice(5, 2).cast(pl.Int8))
        .otherwise(None)
        .alias("month"),
    )
    if "obs_status" not in df.columns:
        df = df.with_columns(pl.lit(None, dtype=pl.String).alias("obs_status"))
    first = [*required[:-2], "time_period", "year", "month", "obs_value", "obs_status"]
    return df.select(first + [c for c in df.columns if c not in first])


# =============================================================================
# ZIP con gli Excel comunali e provinciali
# =============================================================================

# Etichette delle intestazioni Excel → codici coerenti con le codelist SDMX
# (CL_TIPO_DATO7, CL_TIPO_ALLOGGIO2, CL_ISO). Un'etichetta non riconosciuta fa fallire
# la conversione: meglio un errore esplicito che colonne attribuite male.
DATA_TYPE_LABELS = {"arrivi": "AR", "presenze": "NI"}
RESIDENCE_LABELS = {"residenti": "IT", "non residenti": "WRL_X_ITA", "totale": "WORLD"}
MUNICIPAL_TYPE_LABELS = {
    "totale esercizi": "ALL",
    "esercizi alberghieri": "HOTELLIKE",
    "esercizi extra-alberghieri": "OTHER",
}
# Tipologie raggruppate del file provinciale (vedi legenda nel file).
# "Altri esercizi ricettivi" = agriturismi + ostelli + case per ferie + rifugi + altri n.a.c. + B&B:
# NON coincide con OTHERACC della codelist SDMX, quindi ha un codice proprio.
PROVINCIAL_TYPE_LABELS = {
    "alberghi 5 e 4 stelle": "4_5_5P_STARSHOTELS",
    "alberghi 3 stelle e rta": "3_STARSHOTELS_RES",
    "alberghi 2 e 1 stella": "1_2_STARSHOTELS",
    "campeggi": "CAMP_VILL",
    "alloggi in affitto": "DWELLINGS",
    "altri esercizi ricettivi": "OTHER_X_CAMP_DWELL",
    "totale": "ALL",
}

_SUPPRESSED_OR_MISSING = re.compile(r"^\(\*\)$|^-$")

_TERRITORY_COLS = [
    "region_code",
    "region_name",
    "province_code",
    "province_name",
]


def _label(cell: str | None) -> str | None:
    """Parte italiana di un'intestazione bilingue ('Arrivi / Arrivals' → 'arrivi')."""
    if cell is None:
        return None
    text = " ".join(cell.split())
    text = re.split(r"\s*/\s*|\s+-\s+", text)[0]
    text = re.sub(r"\s*\(.*?\)\s*$", "", text)  # note tipo "(a)"
    return text.strip().lower() or None


def _lookup(mapping: dict[str, str], cell: str | None, what: str) -> str:
    key = _label(cell)
    if key not in mapping:
        raise ValueError(f"Intestazione {what} non riconosciuta nel file Istat: {cell!r}")
    return mapping[key]


def _ffill(values: list[str | None]) -> list[str | None]:
    out, last = [], None
    for v in values:
        last = v if v is not None else last
        out.append(last)
    return out


def _read_sheet(content: bytes, sheet_hint: str) -> pl.DataFrame:
    reader = fastexcel.read_excel(content)
    names = [s for s in reader.sheet_names if sheet_hint in s.lower()]
    if len(names) != 1:
        raise ValueError(f"Foglio '{sheet_hint}' non trovato (fogli: {reader.sheet_names})")
    # tutte le colonne come stringhe: nessuna inferenza sui codici (es. "058091")
    sheet = reader.load_sheet(names[0], header_row=None, dtypes="string")
    return sheet.to_polars()


def _header_row(df: pl.DataFrame) -> int:
    first = df.get_column(df.columns[0]).to_list()
    for i, v in enumerate(first):
        if v is not None and v.strip().lower().startswith("anno"):
            return i
    raise ValueError("Riga di intestazione ('Anno / Year') non trovata")


def _body(df: pl.DataFrame) -> pl.DataFrame:
    """Solo le righe di dati: prima colonna = anno a 4 cifre (esclude legenda e note)."""
    return df.filter(pl.col(df.columns[0]).str.strip_chars().str.contains(r"^\d{4}$").fill_null(False))


def _melt(
    body: pl.DataFrame,
    id_cols: dict[int, str],
    value_cols: dict[int, dict[str, str | int]],
) -> pl.DataFrame:
    """Da formato largo a lungo. value_cols: indice colonna → valori delle dimensioni."""
    cols = body.columns
    frames = []
    for idx, dims in value_cols.items():
        raw = pl.col(cols[idx]).str.strip_chars()
        frames.append(
            body.select(
                *(pl.col(cols[i]).str.strip_chars().alias(name) for i, name in id_cols.items()),
                *(pl.lit(v).alias(k) for k, v in dims.items()),
                raw.alias("_raw"),
            )
        )
    out = pl.concat(frames)
    numeric = pl.col("_raw").str.replace_all(r"[.\s]", "").str.contains(r"^\d+$").fill_null(False)
    unexpected = out.filter(
        ~numeric & pl.col("_raw").is_not_null() & ~pl.col("_raw").str.contains(_SUPPRESSED_OR_MISSING.pattern)
    )
    if unexpected.height:
        raise ValueError(f"Valori non numerici inattesi: {unexpected['_raw'].unique().to_list()[:10]}")
    return out.with_columns(
        pl.when(numeric).then(pl.col("_raw").str.replace_all(r"[.\s]", "").cast(pl.Int64)).alias("obs_value"),
        pl.when(numeric).then(None).otherwise(pl.col("_raw")).cast(pl.String).alias("obs_status"),
    ).drop("_raw")


_MUNICIPAL_IDS = {
    0: "year",
    1: "region_code",
    2: "region_name",
    3: "province_code",
    4: "province_name",
    5: "municipality_name",
    6: "municipality_code",
    7: "flag",
}


def parse_municipal_annual(content: bytes) -> pl.DataFrame:
    df = _read_sheet(content, "annual")
    h = _header_row(df)
    measures = _ffill(list(df.row(h - 2)))
    types = _ffill(list(df.row(h - 1)))
    residences = list(df.row(h))
    value_cols = {}
    for i in range(8, len(df.columns)):
        if residences[i] is None:  # ultima colonna: chiave tecnica anno+codice
            continue
        value_cols[i] = {
            "data_type": _lookup(DATA_TYPE_LABELS, measures[i], "misura"),
            "type_accommodation": _lookup(MUNICIPAL_TYPE_LABELS, types[i], "tipologia"),
            "country_res_guests": _lookup(RESIDENCE_LABELS, residences[i], "residenza"),
        }
    if len(value_cols) != 18:
        raise ValueError(f"Attese 18 colonne di valori nel foglio comunale annuale, trovate {len(value_cols)}")
    out = _melt(_body(df), _MUNICIPAL_IDS, value_cols)
    out = out.with_columns(pl.col("year").cast(pl.Int32))
    return out.select(
        "year", *_TERRITORY_COLS, "municipality_code", "municipality_name", "flag",
        "data_type", "type_accommodation", "country_res_guests", "obs_value", "obs_status",
    )


def parse_municipal_monthly(content: bytes) -> pl.DataFrame:
    df = _read_sheet(content, "mensil")
    h = _header_row(df)
    measures = _ffill(list(df.row(h - 1)))
    months = list(df.row(h))
    value_cols = {}
    for i in range(8, len(df.columns)):
        m = re.fullmatch(r"M-(\d{2})", (months[i] or "").strip())
        if not m:  # ARR / PRE = totali annui (già nel foglio annuale), chiave tecnica
            continue
        value_cols[i] = {
            "data_type": _lookup(DATA_TYPE_LABELS, measures[i], "misura"),
            "month": int(m.group(1)),
        }
    if len(value_cols) != 24:
        raise ValueError(f"Attese 24 colonne mensili nel foglio comunale, trovate {len(value_cols)}")
    out = _melt(_body(df), _MUNICIPAL_IDS, value_cols)
    out = out.with_columns(
        pl.col("year").cast(pl.Int32),
        pl.col("month").cast(pl.Int8),
        pl.lit("ALL").alias("type_accommodation"),
        pl.lit("WORLD").alias("country_res_guests"),
    ).with_columns(
        pl.format("{}-{}", pl.col("year"), pl.col("month").cast(pl.String).str.zfill(2)).alias("time_period")
    )
    return out.select(
        "time_period", "year", "month", *_TERRITORY_COLS, "municipality_code", "municipality_name",
        "flag", "data_type", "type_accommodation", "country_res_guests", "obs_value", "obs_status",
    )


def parse_provincial_by_residence(content: bytes) -> pl.DataFrame:
    df = _read_sheet(content, "provenienza")
    h = _header_row(df)
    types = _ffill(list(df.row(h - 1)))
    measures = list(df.row(h))
    value_cols = {
        i: {
            "type_accommodation": _lookup(PROVINCIAL_TYPE_LABELS, types[i], "tipologia"),
            "data_type": _lookup(DATA_TYPE_LABELS, measures[i], "misura"),
        }
        for i in range(7, len(df.columns))
        if measures[i] is not None
    }
    if len(value_cols) != 14:
        raise ValueError(f"Attese 14 colonne di valori nel foglio provinciale, trovate {len(value_cols)}")
    ids = {
        0: "year",
        1: "region_code",
        2: "region_name",
        3: "province_code",
        4: "province_name",
        5: "residence_code",
        6: "residence_name",
    }
    out = _melt(_body(df), ids, value_cols).with_columns(pl.col("year").cast(pl.Int32))
    return out.select(
        "year", *_TERRITORY_COLS, "residence_code", "residence_name",
        "data_type", "type_accommodation", "obs_value", "obs_status",
    )


def _zip_member(zf: zipfile.ZipFile, hint: str) -> bytes:
    names = [n for n in zf.namelist() if hint in n.lower() and n.lower().endswith(".xlsx")]
    if len(names) != 1:
        raise ValueError(f"File '{hint}' non trovato nello ZIP Istat (contenuto: {zf.namelist()})")
    return zf.read(names[0])


def parse_bulk_zip(content: bytes) -> dict[str, pl.DataFrame]:
    with zipfile.ZipFile(io.BytesIO(content)) as zf:
        comunali = _zip_member(zf, "comunali")
        provinciali = _zip_member(zf, "provinciali")
    return {
        T_COM_ANNUALE: parse_municipal_annual(comunali),
        T_COM_MENSILE: parse_municipal_monthly(comunali),
        T_PROV_PAESE_TIPO: parse_provincial_by_residence(provinciali),
    }
