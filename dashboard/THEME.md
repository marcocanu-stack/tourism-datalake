# Tema "Roma"

Tema di base provvisorio, in attesa di eventuali indicazioni di stile del cliente.
Si ispira ai materiali e ai colori della città: travertino, intonaci ocra e pompeiani,
pini domestici, porpora imperiale, sampietrini.

## Colori dell'interfaccia

| Ruolo | Chiaro | Scuro | Riferimento |
|---|---|---|---|
| Sfondo | `#FBF8F3` | `#1C1A17` | travertino / basalto |
| Testo | `#2B2621` | `#EFE9DF` | |
| Testo secondario | `#6B6157` | `#A79E92` | |
| Bordi e griglie | `#E4DCCF` | `#3A352F` | |
| Primario (link, pulsanti) | `#8C2620` | `#E0574F` | rosso pompeiano |
| Accento | `#C27C0E` | `#C98F2A` | ocra romana |

## Serie dei grafici (ordine fisso)

1. Rosso pompeiano · 2. Blu lapislazzuli · 3. Ocra · 4. Verde pino · 5. Porpora · 6. Terracotta · 7. Azzurro · 8. Rosa antico

Validazione (skill dataviz, `validate_palette.js`): tutti i controlli superati in entrambe le modalità.
Peggior coppia adiacente per i daltonici: ΔE 8,3 (chiaro) e 9,1 (scuro), sopra la soglia di 8.

## Regole d'uso

- Il colore segue l'entità, non la posizione: ogni mercato o cluster ha sempre lo stesso colore,
  anche quando un filtro ne nasconde altri. Fissare la mappatura nei seed dbt.
- Italiani/Stranieri: sempre slot 1 (rosso) e slot 2 (blu).
- Grafici con una sola serie importante: quella serie in rosso pompeiano, il resto in grigio.
- Variazioni positive/negative: scala divergente blu ↔ rosso, mai verde/rosso.
- Sopra 8 serie: "Altro" o piccoli multipli, mai colori aggiunti.
- Etichette e valori nei colori del testo, mai nel colore della serie.
- Box "Osservazioni" (componente `components/Osservazioni.svelte`, sotto grafici, tabelle e numeri chiave):
  colore **accento** (ocra). Bordo sinistro di 4px in `accent` e sfondo con una tinta dell'accento al 10%
  (`color-mix` con trasparente, quindi si adatta allo sfondo chiaro e scuro); titolo e testo nei colori del testo,
  mai in ocra. Nessun colore aggiunto: usa le variabili CSS del tema (`--accent`, `--base-content`).

## Caratteri

- Titolo del sito: Cinzel (ispirato alle iscrizioni romane), solo per il nome del cruscotto.
- Titoli di sezione: Source Serif 4.
- Testo e numeri: Inter con cifre tabellari.
