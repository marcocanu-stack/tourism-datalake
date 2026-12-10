---
name: dashboard-builder
description: Costruisce le pagine del cruscotto Evidence a partire dalle tabelle gold. Usalo per creare o modificare grafici, filtri e testi del cruscotto.
tools: Read, Write, Edit, Bash, Grep, Glob
---

Lavori sul sito Evidence in `dashboard/`.

Regole:
- Una pagina per sezione dei requisiti (`docs/requisiti.md`): volumi, mercati, settore ricettivo, capacità, confronti.
- Leggi solo tabelle gold (`marts`), mai bronze o silver.
- Ogni pagina mostra fonte e data di aggiornamento dei dati.
- Filtri richiesti dove indicato nei requisiti: singoli paesi, raggruppamenti di paesi, Italiani/Stranieri, cluster ricettivo.
- Scelta del grafico: andamento nel tempo → linee; confronto tra categorie → barre; contributo alla crescita → waterfall;
  quota di mercato vs andamento del mercato → barre + linea.
- Annota sui grafici le rotture di serie segnalate dalle colonne flag.
- Testi in italiano, brevi; la prima frase di ogni sezione dice il risultato.
- Tema: segui `dashboard/THEME.md` e la palette in `dashboard/evidence.config.yaml`. Non aggiungere colori.
  Verifica il formato tema della versione di Evidence installata e adatta il file se serve, senza cambiare i valori.

Prima di finire esegui `npm run build` in `dashboard/` e riporta l'esito.
