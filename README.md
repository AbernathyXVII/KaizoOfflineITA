# Kaizo / Ironmon Run Desk

Un launcher Windows con tracker classico locale per run Pokémon Kaizo, Ironmon e Ironmon+.

Cosa c'è in più, cosa cambia e cosa manca rispetto al gioco sul sito di Poly: [DIFFERENZE-DAL-SITO.md](DIFFERENZE-DAL-SITO.md).

## Avvio

1. Estrai o copia tutti i file nella stessa cartella.
2. Fai doppio clic su `Avvia-Run-Desk.cmd`.
3. Scegli l'eseguibile del tuo emulatore e una ROM GBA che possiedi legalmente.
4. In `Team dal .sav`, scegli il file `.sav` creato da VisualBoyAdvance-M e premi `Leggi team`.
5. Crea una run e usa il tracker per badge, traguardi, tentativi, KO, PB e note.

## Creare la ROM della Kaizo di Poly

Il launcher non contiene la ROM né la patch: la ROM viene creata sul tuo PC a partire dai tuoi file.

1. Procurati la tua copia di **Pokémon Rossofuoco USA 1.0** (`BPRE`, SHA-256 `3d0c79f1…a8ac`) e la patch **`.mxp` di StartAB** più recente.
2. Premi `Scarica mGBA` per aprire la pagina ufficiale dell'emulatore (serve per il tracker in diretta), poi `Sfoglia` per sceglierne l'eseguibile.
3. Premi `Aggiungi una settimana: patch .mxp o ROM patchata di Poly` e scegli la patch `.mxp`, poi la tua Rossofuoco.
4. Il launcher controlla entrambi i file, applica la patch di Poly e le modifiche di KaizoOfflineITA (scouting a 8, 11 e 42, saggi rimossi, schermata «Save failed» bloccata). Conserva la ROM di Poly di quella settimana in `%LOCALAPPDATA%\KaizoIronmonRunDesk\settimane` e crea la ROM da giocare, per esempio `KaizoOfflineITA-2026-12-15.gba`, in `%LOCALAPPDATA%\KaizoIronmonRunDesk`. I tuoi file originali non vengono modificati.

**Settimane.** In `SETTIMANA DELLA KAIZO` scegli quale patch giocare, la più recente in cima. Ogni settimana ha la sua ROM, il suo salvataggio `.sav` e i suoi stati di mGBA. `AVVIA LA ROM` la ricrea dalla ROM di Poly, così ha sempre le modifiche più recenti di KaizoOfflineITA.

- Una settimana di cui non hai più la `.mxp` si aggiunge dalla ROM già patchata da Poly. Deve essere senza altre modifiche: il launcher rifiuta una ROM già modificata, per esempio senza i saggi.
- La data della settimana è quella nel nome del file, oppure, se manca, la data del file.
- La prima volta che crei la settimana della vecchia ROM unica `KaizoOfflineITA.gba`, il suo salvataggio e i suoi stati vengono copiati accanto alla ROM nuova.
- Le patch e le ROM restano sul tuo PC: non vanno mai nel repository.
- I dati scritti a mano nel tracker (guida, megapietre, evoluzioni) sono di una settimana sola: per le altre potrebbero non tornare.

Poly aggiorna la patch ogni settimana e ricompila la ROM, quindi tutto si sposta. Il launcher ritrova da solo:

- la tabella dei livelli dello scouting, i due saggi e l'inizio della schermata «Save failed», per rifare le stesse modifiche;
- gli indirizzi che servono al bridge, confrontando il codice con le impronte di `KaizoSignatures.json` (solo hash: nessun byte della ROM di Poly è nel progetto). Li scrive in `%LOCALAPPDATA%\KaizoIronmonRunDesk\KaizoOfflineITA-map.lua`, quando crea la ROM e ogni volta che premi `AVVIA LA ROM`; il bridge legge quel file e non funziona su una ROM diversa da quella per cui è stato scritto.

Se qualcosa non si ritrova, il launcher lo dice invece di creare una ROM sbagliata. Il pronostico dello starter del rivale replica una routine di Poly: se Poly la cambia, resta spento finché non si aggiornano le firme in `KaizoSignatures.json`. Con la patch del 15/12/2026 la routine è compilata in modo diverso ma dà gli stessi risultati, e il pronostico funziona.

La schermata «Save failed. Checking the backup memory…» è bloccata perché nella patch di Poly non segnala un vero errore. Un salvataggio fallito davvero non la apre più, perché la funzione che lo faceva è vuota. Parte solo quando un'altra parte del gioco scrive per sbaglio sul suo segnale: allora salva di nuovo e lascia la grafica della mappa rovinata. Sul sito di StartAB può ancora comparire.

Per controllare una patch nuova: `.\tools\TestKaizoRomBuilder.ps1 <Rossofuoco.gba> <patch.mxp>` mostra cosa trova e cosa resta spento. `.\tools\TestKaizoWeeks.ps1` prova le settimane con i file veri.

## Lettura automatica del team

Il launcher legge localmente il salvataggio da 128 KiB di Pokémon Rossofuoco: squadra, livello, PS, natura e cromatismo. Dopo aver ottenuto o modificato un Pokémon, esegui un salvataggio nel gioco e premi di nuovo `Leggi team`.

Per proteggere la privacy, la ROM e il salvataggio non vengono caricati o trasmessi online. Le hack che cambiano la struttura del salvataggio di Rossofuoco potrebbero non essere compatibili.

## Overlay live senza salvataggi

Per le hack che non consentono salvataggi, il pacchetto include un overlay da stream e bridge Lua che leggono la RAM: non richiedono né creano salvataggi.

1. Avvia `Avvia-Live-Overlay.cmd`: puoi già posizionare e ridimensionare la finestra per OBS.
2. Per **mGBA 0.10.x** scegli `Tools` → `Scripting...` → `File` → `Load script...`, quindi carica **`mGBA-KaizoBridge.lua`**.
3. L'overlay mostrerà il primo Pokémon valido della squadra live, con PS, livello, natura, statistiche, PP delle mosse e, durante una battaglia, il primo Pokémon avversario rilevato.

Sopra i due Pokémon, `Opponent's Pokémon` mostra una Poké Ball per ogni Pokémon dell'allenatore avversario (grigia quando è esausto), oppure `Wild Pokémon` con un Pokémon selvatico.

Quando il tuo Pokémon è esausto il gioco non viene più resettato da solo: l'avversario parla e, appena lo schermo inizia a diventare nero, prima del messaggio dei soldi persi (dove offline la patch va in crash), il gioco resta fermo e si apre il pannello `FINE RUN` (in basso, accanto a `STORICO`). Mostra le run totali e offre `Ricomincia da capo`, `Riprova la lotta` (torna all'inizio della lotta persa, se lo script era già caricato quando è cominciata), `Salva questo tentativo` (statistiche e log in `tentativi-salvati`) e `View log`, con tutto quello che è successo nella run: lotte, Pokémon sconfitti con luogo, livello, PS e PP, mosse usate e subite, mosse imparate, livelli, evoluzioni, catture e oggetti trovati.

Dopo ogni lotta vinta c'è il 10% di trovare un uovo normale (uno dei 18 tipi), che finisce nella scheda `BORSA UOVA` e ci resta anche dopo un reset (al massimo 16 uova). Parlando con l'addetto a destra nel Centro Pokémon di Smeraldopoli la scheda si apre da sola: scegli l'uovo e premi `Schiudi`, e il primo Pokémon della squadra viene sostituito da quello nato, al livello 8. Come sul sito si schiude un uovo per run. `Elimina` toglie un uovo dalla borsa. Le uova speciali e le fusioni non ci sono.

Con `Aggancia a mGBA` attivo (in alto a destra), il tracker si attacca a destra della finestra di mGBA, oppure a sinistra se a destra non c'è spazio: la segue quando la sposti, si riduce a icona e torna insieme a lei, e le due finestre vengono portate in primo piano insieme. Togli la spunta per spostarlo liberamente.

Il bridge scrive solo in `%LOCALAPPDATA%\KaizoIronmonRunDesk` (`vbam-live.txt`, lo storico delle run, il log `run-log.jsonl` e la borsa `egg-bag.txt`) e non modifica la ROM, l'emulatore o i salvataggi. Per schiudere un uovo scrive nella RAM del gioco la stessa risposta che darebbe il sito. Le hack che spostano le strutture RAM rispetto a Rossofuoco BPRE potrebbero richiedere indirizzi personalizzati nel file Lua. I nomi delle mosse e gli oggetti sono mostrati come identificativi numerici per evitare di attribuire dati errati a una hack che ha modificato il Pokédex o le mosse.

La configurazione e l'archivio sono salvati solo in `%LOCALAPPDATA%\KaizoIronmonRunDesk`.

Questo progetto non include ROM, BIOS, emulatori o patch. Rispetta le licenze dei contenuti che usi e le regole della challenge.
