---
name: add-source
description: Procedura completa per aggiungere una nuova fonte dati al Tourism Datalake, dall'adapter al cruscotto. Usala quando l'utente chiede di aggiungere o integrare una fonte.
---

# Aggiungere una fonte

1. **Verifica**: la fonte è pubblica? Se è a pagamento o riservata (STR, OAG, City Alliance), fermati e chiedi.
2. **Documenta** in `docs/fonti.md`: ente, URL, formato, frequenza, licenza, sezioni dei requisiti che alimenta.
3. **Adapter**: delega al subagent `source-adapter`.
4. **Seed**: se servono nuove classificazioni (territori, mercati, cluster), aggiungile in `transform/seeds/`.
5. **Modelli dbt**: delega al subagent `dbt-modeler` (staging → intermediate → marts).
6. **Revisione**: delega al subagent `data-quality-reviewer` e correggi i problemi trovati.
7. **Cruscotto**: se la fonte alimenta una pagina, delega al subagent `dashboard-builder`.
8. **Workflow**: verifica che `.github/workflows/pipeline.yml` esegua il nuovo adapter.
9. **Riepilogo**: elenca file modificati, test eseguiti ed esito, problemi aperti.
