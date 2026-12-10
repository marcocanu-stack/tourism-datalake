# Requisiti – Cruscotto DMO Roma, fase 1

Sintesi del documento "Progettazione Dashboard" del cliente (dati disponibili al 23.09.2026).
Prospettiva: Marketing – performance generale. Fasi successive: Business/competitività; impatto economico-sociale-ambientale.

## Sezioni e indicatori

| # | Sezione | Indicatori | Fonti (fase 1) | Frequenza | Filtri |
|---|---|---|---|---|---|
| 1 | Situazione anno in corso | Variazione tendenziale mensile delle presenze; presenze mensili 2025 vs 2026 per ita/stra × hotel/non hotel | Istat | Mensile | — |
| 2 | Valore economico | Indice dei volumi, indice capacità ricettiva, occupazione letti | Istat | Annuale | — |
| 3a | Volumi | Presenze totali (comune, provincia) dal 2008 con stima anno corrente; presenze mensili, confronto triennio | Istat | Annuale / mensile | Regioni, paese, aree; ita/stra |
| 3a | Spesa turisti stranieri | Spesa totale dal 1997; spesa per macro-motivo dal 2014 | Banca d'Italia | Annuale | Paesi stranieri |
| 3b | Turisti e permanenza | Arrivi; permanenza media; numeri indice turisti vs permanenza | Istat | Annuale | Singoli paesi, raggruppamenti |
| 3c1 | Mercati che spiegano la crescita | Presenze ita vs stra; contributo alla crescita (barre o waterfall) | Istat | Annuale | — |
| 3c2 | Torta vs fetta | Quota di Roma sul mercato domestico; quota sui mercati internazionali in Italia ed Europa (grafico barre + linea) | Istat, Eurostat | Annuale | — |
| 4a/4b | Dove dormono i turisti | Presenze per cluster; crescita cumulata (base 100); contributo dei cluster; specializzazione dei cluster per mercato | Istat | Annuale | Ita/stra, raggruppamenti, paesi |
| 5a | Capacità ricettiva | Posti letto per cluster; occupazione; elasticità presenze/capacità; distribuzione territoriale (mappa) | Istat, Roma Capitale | Annuale | Cluster, municipi/zone |
| 5b | Capacità aerea | Posti offerti inbound; load factor; elasticità pax/arrivi | ENAC, Aeroporti di Roma (OAG escluso in fase 1) | Mensile / annuale | Aeroporto, paese |
| Altro 1 | Value turismo internazionale | Indice spesa totale; spesa per turista; confronto driver (spesa, presenze, prezzi) | Banca d'Italia, Istat | Annuale | — |
| Altro 2 | Affitti brevi | Stima presenze affitti brevi: Eurostat vs scarto Istat | Eurostat, Istat | Annuale | — |
| Altro 3 | Confronto città | Presenze NUTS3 e città; affitti brevi; permanenza media; presenze straniere (indice 100) | Eurostat | Annuale | 5–12 città UE; città italiane |
| Altro 4 | Concentrazione | HHI su mercati, mesi, comparti ricettivi | Istat | Annuale | — |

## Dimensioni comuni
- Territorio: Roma comune, provincia, Lazio, Italia, NUTS3, città europee, municipi/zone
- Mercato: paese, raggruppamenti di paesi, Italiani/Stranieri
- Cluster ricettivo: 4–5★, 1–3★, locazioni, open-air, collettivo (+ hotel / extra-alberghiero)
- Tempo: mese, anno (serie dal 2008 dove disponibile)

## Formule
- Permanenza media = presenze / arrivi
- Occupazione letti = presenze / (posti letto × giorni del periodo)
- Numero indice = valore / valore anno base × 100
- Variazione tendenziale = valore mese / stesso mese anno precedente − 1
- Contributo alla crescita di i = Δpresenze_i / presenze_totali(t−1)  (somma dei contributi = variazione totale)
- Quota di mercato = presenze a Roma del mercato m / presenze del mercato m nell'area di riferimento (Italia o UE)
- Elasticità = %Δ presenze / %Δ capacità (o %Δ passeggeri / %Δ arrivi)
- HHI = Σ (quota_i × 100)²
- Specializzazione di un cluster per mercato = quota del mercato nel cluster / quota del mercato sul totale

## Avvertenze
- Rottura di serie: l'introduzione del CIN cambia il conteggio delle locazioni. Segnalarla con una colonna flag.
- Dati provvisori: conservare ogni snapshot e mostrare la data di aggiornamento.
- Fuori fase 1: STR, OAG, City Alliance, indicatori di memoria/touchpoint (awareness, sentiment, OTA).
