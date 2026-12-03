# PAC ETF 2.0 — specifica e build phases
Decisione 3 dicembre 2026: Supabase PostgreSQL, costo 0 EUR, APK Android e web, continuità con My Money Plan.
## Architettura
- Branch v2-supabase; main e Firebase restano operativi fino al collaudo di migrazione.
- Progetto Supabase di My Money Plan condiviso, schema pac_etf indipendente. Nessuna modifica alle tabelle, policy, funzioni o dati di MMP. Auth condivisa: non è isolamento di istanza né separazione di credenziali tra app; RLS per proprietario e AAL2. Schema non esposto fino a collaudo.
- React Native/Expo/TypeScript per web e Android; Cloudflare Pages; GitHub Actions; package Android distinto e firma stabile propria. Segreti fuori dal repository pubblico.
- PostgreSQL autoritativo; dati per entità, revisioni append-only, vincoli e RPC atomiche. Client senza DELETE/UPDATE diretti, scritture attraverso RPC da implementare. Revisione attesa obbligatoria; collisioni e replay non sovrascrivono. Importazioni immutabili e correzioni esplicite; archiviazione logica.
- Offline sola lettura tramite copia cifrata; backup cifrati esportabili e copie periodiche indipendenti con retention e verifica ripristino. Nessuna promessa di backup gestiti sul Free.
- Scalable: connettore ChatGPT in lettura, staging privato, ingest autenticato Supabase, dedup ID movimenti, prezzi append-only e scelta timestamp più recente. Nessun ordine di acquisto/vendita. Worker esistente Firebase resta intatto finché nuovo flusso collaudato. Non fidarsi di dati obsoleti; mostrare data fonte, stato pubblicazione e acquisizione.
## Migrazione senza perdita
1. Esportare JSON completo da ogni dispositivo e cloud Firebase con lettura autorizzata; salvare fuori app, copie cifrate, hash e conteggi. Non inviare dati reali al repository.
2. Confrontare mesi e campi, includendo initValue/initLiq, cfg, crash, months, holdings, scalableTransactions, preferenze e proiezioni. Identità mese canonica YYYY-MM; ambiguità/duplicati e differenze sono conflitti espliciti. observed è valore pre-versamento, non patrimonio finale; preservare rInvest/rDeposit/rToLiq/rFromLiq e ogni campo originale. Non ricostruire il passato da quotazioni attuali. PMC non sostituito automaticamente dal FIFO.
3. Anteprima import, validazione schema e conteggi, inserimento atomico idempotente, nessuna cancellazione. Conservare JSON originale privato. Verificare anche valori e rendimento, non solo numero mesi; ripetere import senza duplicati. Backup di destinazione e prova ripristino separata.
4. Solo dopo equivalenza e collaudo web/Android, switch esplicito, vecchia app in lettura e rollback documentato. Non rimuovere Firebase o app vecchia prima.
## Funzioni da preservare
Dashboard, patrimonio, rendimenti/profitto/versamenti, allocazione ETF e asset manuali, regole PAC, piano correzioni mercato con valorizzazione Scalable, movimenti, storico mensile, benchmark, proiezioni, grafici interattivi, import/export e preferenze. XIRR/TWR legacy indicati come approssimati fino a riconciliazione flussi reali. Dati e calcoli confrontati con legacy su fixture sintetiche.
## Fasi
1. Messa in sicurezza: branch, rimozione duplicati startSync/stopSync, inventario fonti, export indipendente. Correzione legacy sul branch; produzione non modificata.
2. Fondazione DB: schema additivo, RLS AAL2, revisioni, tabelle per fonte; RPC scrittura e test conflitti/isolamento; importatore con anteprima e restore. Prima release solo con test riusciti.
3. Motore finanziario + sync Scalable + parity funzionale; prima app utilizzabile su dati sintetici.
4. Web/Android Apple Minimal, chiaro/scuro, desktop responsive e grafici; cache cifrata, MFA, biometria, backup indipendenti.
5. Confronto dati reali con consenso; build, firma permanente, installazione/aggiornamento, collaudo ripristino e cutover.
## Stato
Fondazione SQL iniziale in database/foundation.sql. Nessuna API pubblica o scrittura client abilitata; RPC, importatore, backup, frontend e APK ancora da implementare. Non considerare completata la migrazione.

## Avanzamento 3 dicembre 2026
- Branch creato da main. Rimosse dichiarazioni legacy duplicate startSync/stopSync solo su branch; main non modificato. Verifica statica di unicità eseguita, collaudo browser da svolgere.
- Migrazione additiva pac_etf_foundation applicata con successo al progetto Supabase condiviso MMP. Sette tabelle, tutte RLS, anon senza lettura, authenticated senza INSERT/UPDATE/DELETE diretti. Import batches non leggibile direttamente. Nessuna modifica a public.configuration. Schema ancora da collegare alla Data API dopo verifica dei permessi e RPC. Test sintetici SQL in transazione con rollback: vincolo predecessore, collisione revisione, isolamento proprietari, MFA AAL2, DELETE negato. Conteggi successivi: zero mesi/posizioni/movimenti/import; tabella MMP presente. Security advisor: nessun rilievo sullo schema pac_etf nel risultato restituito (un rilievo complessivo sul progetto, non analizzato in questo intervento).
- migration/legacy-preview.mjs: anteprima pura dei mesi per più esportazioni, rileva record discordanti e date non riconosciute, conserva dati originali e altri campi; non autorizza import definitivo. Cinque test sintetici eseguiti nel runtime JavaScript, file di test salvato; CI/Node non ancora eseguiti. Restano riconciliazione delle altre entità, RPC transazionali, export dei dati reali, backup/ripristino, applicazioni e firma.
- Nessun dato finanziario reale importato o scritto nel repository. Firebase e Worker live non modificati. Prima del passaggio definitivo occorrono JSON delle fonti reali, da acquisire con sessione autorizzata, e verifica con utente.
