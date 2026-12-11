# Fonti dati

Compilare una scheda per ogni fonte. Stato: `da verificare` → `adapter pronto` → `in produzione`.

| Fonte | Ente | Accesso | Formato | Frequenza | Licenza | Sezioni | Stato |
|---|---|---|---|---|---|---|---|
| istat | Istat – movimento dei clienti negli esercizi ricettivi (arrivi e presenze) | API SDMX (esploradati.istat.it) + ZIP di download massivo Istat | SDMX-CSV; XLSX in ZIP | Mensile / annuale | CC BY 4.0 | 1, 3a, 3b, 3c1, 3c2 (parte Roma), 4a/4b, Altro 2 (parte Istat), Altro 4 | adapter pronto (solo movimento; capacità ricettiva da fare) |
| eurostat | Eurostat – tourism (tour_occ_*, città, affitti brevi) | API SDMX | SDMX-CSV | Mensile / annuale | da verificare | 3c2, Altro 2, Altro 3 | da verificare |
| bancaditalia | Banca d'Italia – indagine sul turismo internazionale | File Excel | XLSX | Trimestrale / annuale | da verificare | 3a, Altro 1 | da verificare |
| enac | ENAC / Aeroporti di Roma – traffico | File Excel / PDF | XLSX / PDF | Mensile / annuale | da verificare | 5b | da verificare |
| roma_ckan | Roma Capitale – strutture ricettive | API CKAN | CSV | Annuale | da verificare | 5a | da verificare |
| manual | Google Sheets / cartella di caricamento | Lettura CSV | CSV | Ad hoc | — | stime, classificazioni | da verificare |

Gli identificativi dei dataset (dataflow Istat, codici Eurostat, URL dei file) vanno verificati sulla fonte e annotati qui.

---

## Scheda: istat – movimento dei clienti negli esercizi ricettivi

Verificata il 2026-12-10. Adapter: `ingestion/adapters/istat.py` (`IstatAdapter`), registrato in `ingestion/run.py`.
La capacità degli esercizi ricettivi (posti letto, ecc.) **non** è ancora acquisita.

- **Ente**: Istat – indagine "Movimento dei clienti negli esercizi ricettivi" (DSD `IT1:DCSC_TUR` 1.0).
- **Licenza**: Creative Commons Attribuzione 4.0 (CC BY 4.0), https://www.istat.it/note-legali/ —
  citare "Fonte: Istat" e indicare eventuali modifiche.
- **Frequenza di aggiornamento**: annotazione `LAST_UPDATE` del dataflow 2026-12-10. Lo ZIP di download massivo ha
  `Last-Modified` 2026-07-16 (aggiornamento annuale).
- **Dati provvisori / definitivi**: il **2025 è provvisorio**. Lo Stat Flash del IV trimestre 2025 (9/3/2026) lo
  diffonde come provvisorio e il dato annuale definitivo esce circa 14 mesi dopo la fine dell'anno
  (https://www.istat.it/it/dati-analisi-e-prodotti/statistiche/turismo). Nel bronze di Roma `obs_status` non vale
  mai `p`, quindi in dbt `is_provisional` = `obs_status = 'p'` oppure anno >= var `first_provisional_year` (oggi 2025):
  spostare la var quando esce il definitivo.
- **Anno in corso (2026)**: il dataflow `TUR_3` pubblica i mensili provvisori 2026 (gennaio–ottobre,
  `OBS_STATUS = 'p'`) **solo per l'Italia** (`REF_AREA = IT`), non per `ITE4` (Lazio) né per `ITE43` (provincia di
  Roma). Per Roma l'ultimo anno disponibile è il 2025 (verificato sull'API dal coordinatore, 2026-12).

### Accessi

| # | URL | Chiave / filtro | Formato | Tabelle bronze |
|---|---|---|---|---|
| 1 | `https://esploradati.istat.it/SDMXWS/rest/data/122_54_DF_DCSC_TUR_9/A.ITE43.AR+NI.N..551_553..ALL.ALL.ALL.TOT?startPeriod=2008` | dataflow "Paese di origine - prov", annuale | SDMX-CSV 1.0 (`Accept: application/vnd.sdmx.data+csv;version=1.0.0`) | `movimento_clienti_annuale` |
| 2 | `https://esploradati.istat.it/SDMXWS/rest/data/122_54_DF_DCSC_TUR_3/M.ITE43.AR+NI.N..551_553..ALL.ALL.ALL.TOT?startPeriod=2008-01` | dataflow "Movimento dei clienti ... per tipo di esercizio - mensili" | SDMX-CSV 1.0 | `movimento_clienti_mensile` |
| 3 | `https://esploradati.istat.it/databrowser/DWL/Servizi/DCSC_Occupancy_in_collective_accommodation.zip` | file allegato al dataflow `DF_BULK_DCSC_OCCUPCOLLE` (solo file, niente API) | ZIP con 3 XLSX | `movimento_clienti_comunale_annuale`, `movimento_clienti_comunale_mensile`, `movimento_clienti_provinciale_paese_tipologia` |

Ordine delle dimensioni della chiave SDMX: FREQ . REF_AREA . DATA_TYPE . ADJUSTMENT . TYPE_ACCOMMODATION .
ECON_ACTIVITY_NACE_2007 . COUNTRY_RES_GUESTS . LOCALITY_TYPE . URBANIZ_DEGREE . COASTAL_AREA . SIZE_BY_NUMBER_ROOMS.

### Codici principali
- **Territorio** (CL_ITTER107): provincia di Roma = `ITE43` (codice NUTS 2010 usato da Istat; `ITI43` non esiste
  nella codelist); comune di Roma = `058091`. Nei file Excel: regione `120`, provincia `058`, comune `058091`.
- **DATA_TYPE** (CL_TIPO_DATO7): `AR` arrivi, `NI` presenze (notti).
- **TYPE_ACCOMMODATION** (CL_TIPO_ALLOGGIO2): `ALL` totale; `HOTELLIKE` alberghieri
  (`4_5_5P_STARSHOTELS` 5★/5★L/4★, `3_STARSHOTELS_RES` 3★+RTA, `1_2_STARSHOTELS` 2★+1★);
  `OTHER` extra-alberghieri (`CAMP_VILL` campeggi e villaggi, `DWELLINGS` alloggi in affitto,
  `FARMHOUSES` agriturismi, `BNB` bed and breakfast, `OTHERACC` altri esercizi = ostelli, case per ferie, rifugi, altri n.a.c.).
  Nel file provinciale per provenienza il gruppo "Altri esercizi ricettivi" ha codice `OTHER_X_CAMP_DWELL`
  (= `FARMHOUSES` + `BNB` + `OTHERACC`, verificato sul 2024).
- **COUNTRY_RES_GUESTS** (CL_ISO): `WORLD` totale, `IT` residenti in Italia, `WRL_X_ITA` non residenti (estero),
  singoli paesi ISO-2 (attenzione: `UK` non `GB`, `CH_LI` Svizzera+Liechtenstein) e aggregati (`EU`, `EUR_NEU`,
  `EUR_OTH`, `AFRMED`, `AFR_OTH`, `AME_N_OTH`, `AME_C_S_OTH`, `ASI_W_OTH`, `ASI_OTH`, `OCE_OTH`, `OTH`).
- **Residenza nel file provinciale**: codici Istat a 3 cifre (`000` totale, `888` totale paesi esteri,
  `999` totale Italia, `901`–`922` regioni italiane di residenza, altri codici = paesi, es. `400` USA, `720` Cina).

### Limiti noti (non aggirati)
- L'**API SDMX non ha arrivi/presenze per comune**: per `058091` il DSD contiene solo la capacità. Per il comune di
  Roma si usa lo ZIP: annuale 2014→ (residenti/non residenti × totale/alberghiero/extra-alberghiero), mensile
  solo ultimi 4 anni (2022→) e solo totale esercizi × totale clienti. **Nessun dettaglio per paese o per singola
  tipologia a livello comunale.**
- Provincia via SDMX, annuale 2008→: tipologie dettagliate solo × {`WORLD`,`IT`,`WRL_X_ITA`}; singoli paesi
  solo × {`ALL`,`HOTELLIKE`,`OTHER`}. Il file provinciale Excel (2019→) incrocia invece paese/regione × 7 tipologie raggruppate.
- Provincia via SDMX, mensile 2008-01→: solo {`ALL`,`HOTELLIKE`,`OTHER`} × {`IT`,`WRL_X_ITA`}; `WORLD` solo dal 2016-01.
- `AME_N_OTH` e `OCE_OTH` assenti negli anni 2008–2014: righe mancanti nel 2008–2011, `obs_status` = `-` nel
  2012–2013, valori quasi nulli nel 2014 (2 e 40 presenze), serie significativa dal 2015. In dbt il seed `mercati`
  ha `disponibile_dal` = 2014: prima il valore è nullo (non 0) e il 2014 è marcato come rottura di serie.
- **Valori imputati 2009–2014 (provincia di Roma, SDMX annuale e mensile)**: quando il dato manca Istat replica
  l'ultimo anno disponibile. Alberghi identici 2009–2013, extra-alberghiero identico 2010–2014, `WORLD` 2010 diverso
  dal 2009 per sole 21 presenze, luglio 2010 = 2.580.870 contro 2.580.862 di luglio 2009. In dbt: flag `is_imputed`
  per tutto il blocco 2009–2014 (var `imputed_start_year` / `imputed_end_year`); le righe restano, decide il cliente.
- **Riclassificazione 2015**: rispetto al 2014, nella provincia gli alberghi 1–2★ fanno −41%, `DWELLINGS` passa da
  375.238 a 2.295.805 presenze e `OTHERACC` quasi raddoppia; nel comune l'extra-alberghiero passa da 2,91 a 5,00 milioni.
  In dbt: `is_series_break` nel 2015 (var `reclass_break_year`) per le tipologie foglia e macro della provincia e per
  `ALL`/`HOTELLIKE`/`OTHER` del comune.
- **B&B dal 2011**: fino al 2010 i B&B sono compresi in `OTHERACC` (nel 2011 `OTHERACC` cala esattamente del valore di `BNB`).
- **Composizione variabile di EU / EUR_NEU (SDMX)**: l'aggregato `EU` comprende il Regno Unito fino al 2024 e la
  Croazia solo dal 2013. Differenza tra `EU` e la somma dei 26 paesi UE (escl. Italia): UK nel 2013–2024,
  UK − Croazia nel 2008–2012, zero dal 2025; `EUR_NEU` ha la differenza opposta. `EU` + `EUR_NEU` è invece stabile.
  Il seed `mercati` usa una composizione fissa (UK in Europa extra-UE) e marca EU/EUR_NEU con
  `somma_figli_valida` = false: non ricostruirli sommando i paesi.
- **Ucraina** (`072`) è solo nel file provinciale; nell'SDMX è dentro `EUR_OTH` (nel 2019–2023 i due valori coincidono).
  Nel seed ha livello `paese_dettaglio` (e le regioni di residenza `regione_dettaglio`, già comprese in `IT`): non
  vanno sommate agli altri livelli.
- Excel: `(*)` = dato oscurato per segreto statistico → `obs_value` nullo, `obs_status` = `(*)`; `-` = fenomeno non presente.
  I comuni con dati non diffondibili sono assenti dal foglio.
- **Rottura di serie 2025**: dal gennaio 2025 `DWELLINGS` include gli alloggi in affitto non imprenditoriali
  (locazioni brevi, effetto CIN); `OTHER` e `ALL` non confrontabili con gli anni precedenti. Nel file comunale è
  segnalata dal flag `(f)` (colonna `flag`); nell'SDMX solo nella descrizione del dataflow → da marcare in dbt.
- Flag comunale `(a)` per Roma nel 2023 (tutto l'anno: gennaio 2023 su gennaio 2022 = +145,5%): in dbt `(a)` e `(f)`
  sono mappati su `is_series_break` (annuale e mensile del comune).
- Altri flag comunali: `(a)` discontinuità dei dati degli enti intermedi, `(b)` nuovo comune/modifica, `(c)` sisma 2016,
  `(d)` dato non trasmesso (ripete l'ultimo anno), `(e)` stima.
- **Limiti di frequenza**: oltre ~5 richieste/minuto l'IP viene bloccato (anche 1–2 giorni). L'adapter fa 3 richieste,
  distanziate di 20 s, con retry (60/180/600 s) su 429/5xx/errori di rete; 404 ("NoRecordsFound") = salto con avviso.
- Il dataflow SDMX non restringe i dati: la query su `TUR_9` restituisce l'intero cubo DCSC_TUR che corrisponde alla
  chiave. Sono i filtri della chiave (FREQ, LOCALITY_TYPE=ALL, ecc.) a delimitare il contenuto.
- Lo ZIP (17 MB) viene scaricato a ogni esecuzione; il salto avviene sull'hash SHA-256 (nessun uso dell'ETag).
