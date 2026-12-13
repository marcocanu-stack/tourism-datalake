# Fonti dati

Compilare una scheda per ogni fonte. Stato: `da verificare` → `adapter pronto` → `in produzione`.

| Fonte | Ente | Accesso | Formato | Frequenza | Licenza | Sezioni | Stato |
|---|---|---|---|---|---|---|---|
| istat | Istat – movimento dei clienti negli esercizi ricettivi (arrivi e presenze) | API SDMX (esploradati.istat.it) + ZIP di download massivo Istat | SDMX-CSV; XLSX in ZIP | Mensile / annuale | CC BY 4.0 | 1, 3a, 3b, 3c1, 3c2 (parte Roma), 4a/4b, Altro 2 (parte Istat), Altro 4 | adapter pronto (solo movimento; capacità ricettiva da fare) |
| eurostat | Eurostat – presenze/arrivi (tour_occ_*), affitti brevi via piattaforme (tour_ce_*), passeggeri aerei (avia_paoa) | API SDMX 2.1 Eurostat | SDMX-CSV | Annuale; mensile (piattaforme NUTS2, aeroporti) | CC BY 4.0 | 3c2, Altro 2, Altro 3, 5b (confronto aeroporti) | adapter pronto |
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
  mai `p`, quindi in dbt (Istat ed Eurostat, stessa regola) `is_provisional` = stato/flag `p` **oppure ultimo anno
  pubblicato del dataset annuale**; per i mensili, i mesi dell'ultimo anno annuale e successivi. La regola si aggiorna
  da sola quando esce l'anno successivo (la var `first_provisional_year` è stata rimossa).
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

---

## Scheda: eurostat – confronto di Roma con le capitali europee

Verificata il 2026-12-13 (DSD, codelist e dati letti sull'API). Adapter: `ingestion/adapters/eurostat.py`
(`EurostatAdapter`), registrato in `ingestion/run.py`. Acquisizione reale eseguita il 2026-12-13: 11 tabelle, nessuna saltata.

- **Ente**: Eurostat (Commissione europea). Dati trasmessi dagli istituti nazionali (per l'Italia: Istat).
- **Città confrontate**: Roma, Parigi, Madrid, Berlino, Lisbona, Vienna; più Italia, Francia, Spagna, Germania,
  Portogallo, Austria e UE27 (`EU27_2020`) per le quote "torta vs fetta".
- **Licenza**: CC BY 4.0, riuso anche commerciale citando la fonte e indicando le modifiche
  (https://ec.europa.eu/eurostat/web/main/help/copyright-notice). Citazione consigliata: "Fonte: Eurostat, <codice
  dataset o DOI>, <data di accesso>". Eccezioni (riuso solo non commerciale) per dati di paesi extra UE/EFTA/candidati
  e materiale di terzi: non riguardano i dataset usati qui.
- **Accesso**: `https://ec.europa.eu/eurostat/api/dissemination/sdmx/2.1/data/<dataset>/<chiave>?format=SDMX-CSV&startPeriod=<inizio>`,
  header `Accept: application/vnd.sdmx.data+csv;version=1.0.0`. Nessuna chiave API. Nessun ETag: il salto del
  download avviene sull'hash SHA-256 del contenuto, che include la colonna `LAST UPDATE`.
- **Frequenza e ritardo** (`LAST UPDATE` al 2026-12-13): i dati annuali 2025 sono già pubblicati
  (tour_occ_nin3 20/10/2026, tour_occ_ninat/arnat/arn2 12/10/2026, tour_occ_ninc 09/10/2026, tour_ce_oan3/oarc
  22/09/2026): ritardo di circa 9–10 mesi. Piattaforme mensili (tour_ce_omn12, 02/10/2026): fino a marzo 2026
  (ritardo ~6 mesi, aggiornamento trimestrale). Aeroporti (avia_paoa, 03/12/2026): mensile fino a 2026-04 (Parigi),
  2026-05 (Roma, Berlino, Lisbona), 2026-06 (Madrid), 2026-09 (Vienna); ritardo 3–8 mesi secondo il paese.
- **Errori dell'API**: 404 con SOAP Fault `ERR_NOT_FOUND_2` se il dataset non esiste (es. `tour_occ_arn3`);
  400 `INVALID_QUERY_DIMENSION_VALUE` se un codice della chiave non è nella codelist (il messaggio elenca i codici);
  200 con sola intestazione se la chiave è valida ma non ci sono dati. L'adapter salta le tabelle con 404/400
  (log + campo `skipped` nel riepilogo) e fa retry con backoff (10/30/90 s) su 408/429/5xx; pausa 3 s tra le richieste.

### Accessi (una richiesta per tabella bronze)

Chiave = valori delle dimensioni nell'ordine del DSD, separati da `.`; vuoto = tutti i valori. Tutte con `startPeriod=2008`
(`2008-01` per il mensile aeroporti).

| Tabella bronze | Dataset | Ordine dimensioni | Chiave | Copertura |
|---|---|---|---|---|
| `nights_nuts3_annual` | `tour_occ_nin3` | freq.c_resid.unit.nace_r2.geo | `A.DOM+FOR+TOTAL.NR..ITI43+FR101+DE300+AT130+ES300+PT170+PT1A0+PT1B0` | 2020–2025 (PT170 2020–22, PT1A0/PT1B0 2023–25); solo `I551-I553` |
| `nights_nuts2_annual` | `tour_occ_nin2` | idem | `A.DOM+FOR+TOTAL.NR..ITI4+FR10+DE30+AT13+ES30+PT17+PT1A+PT1B` | 2008–2025 (PT17 fino al 2022, PT1A/PT1B dal 2023); 5 voci NACE |
| `arrivals_nuts2_annual` | `tour_occ_arn2` | idem | idem | idem |
| `nights_country_annual` | `tour_occ_ninat` | idem | `A.DOM+FOR+TOTAL.NR..IT+FR+ES+DE+PT+AT+EU27_2020` | 2008–2025; 5 voci NACE |
| `arrivals_country_annual` | `tour_occ_arnat` | idem | idem | 2008–2025 |
| `nights_city_annual` | `tour_occ_ninc` | freq.c_resid.unit.nace_r2.cities | `A.DOM+FOR+TOTAL.NR..IT001C+FR001C+ES001C+DE001C+PT001C+AT001C` | 2020–2025, tutte e 6 le città; solo `I551-I553` |
| `short_stay_platforms_nuts3_annual` | `tour_ce_oan3` | freq.indic_to.c_resid.unit.geo | `A.NGT_SP.DOM+FOR+TOTAL.NR.<NUTS3>+IT+FR+ES+DE+PT+AT+EU27_2020` | 2018–2025 (PT170 2018–24, PT1A0/PT1B0 2024–25) |
| `short_stay_platforms_city_annual` | `tour_ce_oarc` | freq.indic_to.c_resid.unit.cities | `A.NGT_SP+STY+LSTY.DOM+FOR+TOTAL.NR.<città>` | 2018–2025, tutte e 6 le città |
| `short_stay_platforms_nuts2_monthly` | `tour_ce_omn12` | freq.indic_to.c_resid.month.unit.geo | `A.NGT_SP+STY+LSTY.DOM+FOR+TOTAL..NR.<NUTS2>+<paesi>+EU27_2020` | 2018-01 → 2026-03 (PT17 fino al 2024, PT1A/PT1B dal 2024) |
| `air_passengers_airport_annual` | `avia_paoa` | freq.unit.tra_meas.rep_airp.schedule.tra_cov | `A.PAS.PAS_CRD+PAS_CRD_ARR+PAS_CRD_DEP.<aeroporti>.TOTAL.TOTAL` | 2008–2025 |
| `air_passengers_airport_monthly` | `avia_paoa` | idem | `M.PAS.…` | 2008-01 → 2026-04/09 (vedi sopra) |

Colonne bronze (tutte le tabelle): `dataflow`, `last_update` (Datetime, aggiornamento del dataset), le dimensioni
del DSD (String), `time_period` (String: `AAAA` o `AAAA-MM`), `year` (Int32), `month` (Int8, nullo per gli annuali),
`obs_value` (Int64: tutte le misure sono conteggi), `obs_flag` (String), `conf_status` (String), `fonte`, `snapshot_date`.
In `short_stay_platforms_nuts2_monthly` la dimensione Eurostat `month` è rinominata `month_code` (`M01`–`M12`, `TOTAL` =
anno intero) e `month` è il suo numero (nullo per `TOTAL`); lì `freq` vale `A` e `time_period` è l'anno.

### Codici
- **c_resid**: `TOTAL` totale; `DOM` residenti nel paese della struttura ("Domestic country"); `FOR` non residenti.
  Nessun dettaglio per paese di provenienza a livello NUTS2/NUTS3/città.
- **unit**: `NR` numero; `PAS` passeggeri. (Le unità derivate `PCH_PRE`, `PC_TOT`, `P_THAB`, `P_KM2` non sono scaricate.)
- **nace_r2**: `I551-I553` totale esercizi ricettivi; `I551` alberghi e simili; `I552` alloggi per vacanze e altri
  alloggi per brevi soggiorni; `I553` campeggi e aree attrezzate; `I552_I553` extra-alberghiero (I552+I553).
- **indic_to** (piattaforme): `NGT_SP` notti trascorse (ospiti × notti); `STY` soggiorni (prenotazioni);
  `LSTY` "length of stay" = notti affittate (unità × notti, senza moltiplicare per gli ospiti).
- **geo NUTS3** (NUTS 2021/2024): `ITI43` Roma (provincia; in Istat è ancora `ITE43`, che Eurostat rifiuta),
  `FR101` Paris, `DE300` Berlin, `AT130` Wien, `ES300` Madrid, `PT170` Área Metropolitana de Lisboa (NUTS 2021),
  `PT1A0` Grande Lisboa e `PT1B0` Península de Setúbal (NUTS 2024).
- **geo NUTS2**: `ITI4` Lazio, `FR10` Île-de-France, `DE30` Berlin, `AT13` Wien, `ES30` Comunidad de Madrid,
  `PT17` → `PT1A` + `PT1B` (Lisbona).
- **cities** (codelist CITIES, Urban Audit): `IT001C` Roma, `FR001C` Paris (greater city), `ES001C` Madrid (greater city),
  `DE001C` Berlin, `PT001C` Lisboa (greater city), `AT001C` Wien (greater city). I codici `xx001C1` (città in senso
  stretto) esistono nella codelist ma non sono ammessi in questi dataset.
- **rep_airp** (`<paese>_<ICAO>`): `IT_LIRF` Fiumicino, `IT_LIRA` Ciampino, `FR_LFPG` Charles de Gaulle, `FR_LFPO` Orly,
  `ES_LEMD` Madrid-Barajas, `DE_EDDB` Berlino (Schönefeld fino a ott. 2020, poi BER, che ha ereditato il codice),
  `DE_EDDT` Tegel (dati fino a 2020-12), `DE_EDDI` Tempelhof (dati 2008–2009), `PT_LPPT` Lisbona, `AT_LOWW` Vienna.
- **tra_meas**: `PAS_CRD` passeggeri trasportati (arrivi + partenze), `PAS_CRD_ARR` arrivi, `PAS_CRD_DEP` partenze.
  `schedule=TOTAL` (linea + charter + ignoto), `tra_cov=TOTAL` (nazionale + internazionale).
- **obs_flag** (codelist OBS_FLAG, anche combinati, es. `bep`): `p` provvisorio, `e` stimato, `b` rottura di serie,
  `d` definizione diversa, `u` bassa affidabilità, `c` confidenziale, `i` imputato, `f` previsione, `n` non significativo,
  `m` mancante. **conf_status**: `C` confidenziale (vedi limiti). Nel bronze al 2026-12-13 compaiono solo `b`, `e`, `u` e `C`.

### Riconciliazione con Istat (verificata il 2026-12-13)
- `tour_occ_nin3` `ITI43`, presenze `I551-I553`: 2024 = 47.220.329 (DOM 13.345.736, FOR 33.874.593);
  2025 = 56.002.908 (DOM 13.320.563, FOR 42.682.345). **Identiche** ai totali Istat della provincia di Roma.
- `tour_occ_ninc` `IT001C` 2020–2025 = **identico** a Istat comune di Roma (058091), es. 2024 = 42.705.319, 2025 = 50.383.357.
- `avia_paoa` `IT_LIRF` 2024: somma dei 12 mesi = totale annuale = 48.680.785.

### Trattamento in dbt (2026-12-13)
- Seed `transform/seeds/capitali.csv`: capitale × livello × ambito (presenze / piattaforme / aeroporti) × codice ×
  validità. I codici validi nello stesso anno sono sommati in `int_eurostat__capitals`: Lisbona `PT170` fino al 2022
  e poi `PT1A0`+`PT1B0` per le presenze; `PT170` fino al 2023 e poi `PT1A0`+`PT1B0` per le piattaforme, usando i
  codici nuovi nel 2024 dove i due si sovrappongono; stesso schema per `PT17` → `PT1A`+`PT1B`. Aeroporti: Roma FCO+CIA,
  Parigi CDG+ORY, Berlino EDDB+EDDT (fino al 2020)+EDDI (2008–09).
- Seed `eventi_serie_eurostat.csv`: rotture (`is_series_break`) e note. Rotture: **CIN 2025 per Roma e Italia a ogni
  livello** (Eurostat non mette il flag `b`, ma il totale Italia passa da 466,2 M nel 2024 a 535,5 M nel 2025 perché
  include le locazioni non imprenditoriali: 535 M con, 481 M senza; coerente con i marts Istat); Lazio 2022
  (discontinuità Istat, permanenza media da 2,8 a 3,95); BER 2020; flag `b` sul dato o su una sua componente NACE.
  Note (non rotture): cambio di codice di Lisbona (stesso territorio), piattaforme senza Tripadvisor dal 2025, UE27 2025
  (il denominatore include il nuovo segmento italiano, circa +47,7 M di presenze di non residenti in Italia).
- Lazio (`ITI4`): valori identici nel 2011–2013 (30.680.979 presenze, 10.298.408 arrivi), ereditati dai valori replicati
  da Istat → `is_imputed`.
- Serie di confronto preferita (`capitali.livello_confronto`, `is_preferred_comparison`): Roma `IT001C`, Parigi `FR101`,
  Berlino `DE001C`, Vienna `AT001C`, Lisbona `PT001C` (greater city), Madrid `ES300` (Comunidad, perché la città è esclusa).
  Tutte dal 2020, base indice 2023.
- `DOM` mancante (2008–2010, 2012) ricostruito come `TOTAL` − `FOR` (`is_derived`).
- Madrid città (`ES001C`, presenze): errore del dato, non differenza di definizione (vedi limiti). `is_quality_issue` con
  nota e `is_excluded_from_comparison` = true; il dato resta nei marts.
- Numeri indice: base 2019 per NUTS2/paese/piattaforme/aeroporti; città e NUTS3 (dal 2020) base 2023
  (var `capitals_fallback_index_base_year`).
- `is_provisional`: flag `p` oppure ultimo anno del dataset annuale (mensili: dall'ultimo anno annuale in poi), come Istat.
- Piattaforme/esercizi: rapporto con I551-I553 e con I552 (solo NUTS2 e paese, gli unici livelli con I552); è un
  confronto, non una quota (le piattaforme coprono solo NACE 55.2 e si sovrappongono in parte a `tour_occ`).
- Marts: `mart_capitals_tourism`, `mart_capitals_short_stay`, `mart_capitals_short_stay_monthly`,
  `mart_rome_market_share`, `mart_capitals_air_passengers`.

### Decisioni del cliente (2026-12-13)
- Serie di confronto preferita accettata così com'è, compresi i territori più ampi della città per Madrid
  (Comunidad, `ES300`) e Lisbona (greater city, `PT001C`).
- Base dei numeri indice per città e NUTS3: 2023 = 100 (confermata).
- Il dato anomalo di Madrid città (`ES001C`) non viene segnalato a Eurostat: resta escluso dal confronto con la nota.

### Dataset scartati
- `tour_occ_arn3` (arrivi NUTS3): non esiste (404 "not available for dissemination"). Gli arrivi ci sono solo per
  NUTS2 (`tour_occ_arn2`) e paese (`tour_occ_arnat`): **la permanenza media si calcola a livello NUTS2 o paese, non NUTS3/città**.
- `urb_ctour` (Urban Audit, "Culture and tourism"): l'indicatore `CR2001V` (presenze totali) negli anni 2021+ c'è solo
  per Roma (2008–2025, con buchi 2010, 2012–2013) e Parigi (fino al 2022); 2008–2019 per 5 città su 6 (Vienna solo 2008,
  2009, 2013, 2014). Non supera la soglia "almeno 4 città su 6 negli ultimi anni": per il periodo recente si usa
  `tour_occ_ninc`. Da riconsiderare se servisse la serie per città prima del 2020.
- Versioni `$DV_xxxx` dei dataflow (`TOUR_OCC_NIN3$DV_3221`, `TOUR_CE_OAN3$DV_3222`, …): viste derivate del sito, non usate.
- `tour_ce_oar`/`tour_ce_omr`/`tour_ce_oam`/`tour_ce_oasc`/`tour_ce_oaw`: piattaforme solo a livello paese o per
  altre disaggregazioni; non servono per il confronto tra città.
- `avia_par_<paese>` (rotte tra aeroporti): più pesanti, utili solo per la sezione 5b per paese di origine (TODO se richiesto).

### Limiti noti
- **I territori NUTS3 non sono equivalenti**: Parigi (`FR101`), Berlino (`DE300`) e Vienna (`AT130`) sono la città;
  Roma (`ITI43`) è la provincia / Città metropolitana; Madrid (`ES300`) è l'intera Comunidad; Lisbona è l'area
  metropolitana (`PT170`, 18 comuni) fino al 2022 e dal 2023 la somma di Grande Lisboa (`PT1A0`) e Península de
  Setúbal (`PT1B0`), cioè lo stesso territorio con codici NUTS 2024. Lo stesso per le NUTS2 (Lazio, Île-de-France e Comunidad de Madrid contro Berlino e Vienna città).
  Il confronto in valore assoluto tra NUTS3 è fuorviante: preferire città (`tour_occ_ninc`) o numeri indice.
- **Cambio di codice di Lisbona (NUTS 2024)**: presenze `PT170` 2020–2022 → `PT1A0`+`PT1B0` dal 2023; piattaforme
  `PT170` fino al 2024 con sovrapposizione nel 2024 (`PT170` 12.861.053 contro `PT1A0`+`PT1B0` 12.859.343: quasi
  uguali, non identici). Per una serie continua dell'area metropolitana: `PT170` fino al 2022, poi `PT1A0`+`PT1B0`
  (fatto in dbt: stesso territorio, quindi solo nota di cambio di codice, non rottura di serie). NUTS2: `PT17` → `PT1A`+`PT1B` dal 2023 (presenze) / 2024 (piattaforme).
- **Le città Urban Audit non sono omogenee**: per Parigi, Madrid, Lisbona e Vienna il codice `xx001C` è la "greater city";
  Roma e Berlino sono il comune. Per Vienna e Berlino `tour_occ_ninc` = NUTS3 (valori identici); Parigi greater city
  (72,3 M nel 2025) è molto più ampia di `FR101` (47,3 M).
- **Madrid città poco affidabile**: `ES001C` 2020 = 2,7 M (contro 9,1 M della Comunidad) e 2025 = 33,97 M, **più della
  Comunidad** (`ES300` 33,03 M), senza flag né spiegazione nei metadati. Le presenze alberghiere della città sono 21,5 M
  (Ayuntamiento/INE): il massimo plausibile è ~27 M. Il 2020 vale il 30% della Comunidad contro l'81–84% del 2021–2024.
  È un errore del dato: in dbt è escluso dai confronti (tenuto e marcato).
- **Presenze NUTS3 solo dal 2020** (`tour_occ_nin3` "from 2020 onwards"; nessuna serie NUTS3 precedente diffusa).
  Per la serie lunga: NUTS2 dal 2008 o, per Roma, Istat.
- **Residenti (`DOM`) mancanti nel 2008–2010 e nel 2012** a livello paese e NUTS2 (presenti `TOTAL` e `FOR`); l'UE27 ha
  invece la serie completa. `DOM` = `TOTAL` − `FOR` si può ricostruire in dbt, marcandolo come derivato.
- Francia: `I552` mancante nel 2008–2009 (paese e `FR10`); `FR10` `I553` residenti mancanti 2008–2010 e 2012.
- Flag nel bronze: `b` 2012 per paesi/NUTS2 (2012–2013 Portogallo) **solo sulle voci I552, I553 e I552_I553, non sul
  totale I551-I553**: in dbt il totale eredita la rottura dalle componenti; `e` Parigi/Francia 2020–2021
  e UE27 2008–2011, 2017, 2018, 2020; `u` Île-de-France 2016–2018. Nessun flag `p`: in dbt è provvisorio l'ultimo anno
  pubblicato di ogni dataset, come per Istat.
- `conf_status = C` su `PT17` `I553` 2022 (DOM/FOR) in nin2/arn2: il valore è comunque pubblicato.
- Piattaforme (`tour_ce_*`, statistiche sperimentali dagli accordi con Airbnb, Booking, Expedia Group e Tripadvisor;
  **Tripadvisor è uscito a novembre 2024, quindi dal 2025 le piattaforme sono 3**): coprono solo gli alloggi di tipo NACE
  55.2 prenotati tramite queste piattaforme (non alberghi né campeggi), in parte già contati nelle presenze negli
  esercizi ricettivi (`tour_occ_*`, sovrapposizione con i registri nazionali secondo i metadati ESMS): non vanno sommate
  a queste e il loro rapporto non è una quota.
- **Differenze dalle statistiche nazionali/cittadine**: i valori Eurostat non coincidono con quelli degli enti del turismo
  (Vienna 2025: 19,50 M contro 20,09 M di Statistik Austria, −2,9%; Austria −14,5%; Berlino −0,5%), mentre le variazioni
  annue sono confrontabili (identiche per Berlino). Usare Eurostat per confronti omogenei tra capitali, non per citare i
  valori ufficiali delle singole città. Nessun dettaglio mensile per NUTS3/città (solo NUTS2 e paesi).
- Aeroporti: `DE_EDDB` non è una serie omogenea (Schönefeld fino al 2020, BER dopo); per Berlino sommare EDDB + EDDT
  (+ EDDI nel 2008) in dbt.
- Le richieste con molti codici in chiave generano risposte piccole (max ~1 MB per `tour_ce_omn12`); l'API non impone
  limiti documentati, ma l'adapter distanzia comunque le richieste.
