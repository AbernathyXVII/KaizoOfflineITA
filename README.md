# Kaizo / Ironmon Run Desk

Un launcher Windows con tracker classico locale per run Pokémon Kaizo, Ironmon e Ironmon+.

## Avvio

1. Estrai o copia tutti i file nella stessa cartella.
2. Fai doppio clic su `Avvia-Run-Desk.cmd`.
3. Scegli l'eseguibile del tuo emulatore e una ROM GBA che possiedi legalmente.
4. In `Team dal .sav`, scegli il file `.sav` creato da VisualBoyAdvance-M e premi `Leggi team`.
5. Crea una run e usa il tracker per badge, traguardi, tentativi, KO, PB e note.

## Creare la ROM della Kaizo di Poly

Il launcher non contiene la ROM né la patch: la ROM viene creata sul tuo PC a partire dai tuoi file.

1. Procurati la tua copia di **Pokémon Rossofuoco USA 1.0** (`BPRE`, SHA-256 `3d0c79f1…a8ac`) e la patch **`.mxp` di StartAB** del 5 dicembre 2026.
2. Premi `Scarica mGBA` per aprire la pagina ufficiale dell'emulatore (serve per il tracker in diretta), poi `Sfoglia` per sceglierne l'eseguibile.
3. Premi `Crea la ROM: Rossofuoco + patch .mxp di Poly` e scegli i due file.
4. Il launcher controlla entrambi i file, applica la patch di Poly e le modifiche di KaizoOfflineITA (scouting a 8, 11 e 42, saggi rimossi) e salva la ROM in `%LOCALAPPDATA%\KaizoIronmonRunDesk\KaizoOfflineITA.gba`. I tuoi file originali non vengono modificati.

Se Poly aggiorna la patch, il launcher rifiuta la nuova versione invece di creare una ROM sbagliata: va aggiornato `KaizoRomBuilder.ps1`.

## Lettura automatica del team

Il launcher legge localmente il salvataggio da 128 KiB di Pokémon Rossofuoco: squadra, livello, PS, natura e cromatismo. Dopo aver ottenuto o modificato un Pokémon, esegui un salvataggio nel gioco e premi di nuovo `Leggi team`.

Per proteggere la privacy, la ROM e il salvataggio non vengono caricati o trasmessi online. Le hack che cambiano la struttura del salvataggio di Rossofuoco potrebbero non essere compatibili.

## Overlay live senza salvataggi

Per le hack che non consentono salvataggi, il pacchetto include un overlay da stream e bridge Lua che leggono la RAM: non richiedono né creano salvataggi.

1. Avvia `Avvia-Live-Overlay.cmd`: puoi già posizionare e ridimensionare la finestra per OBS.
2. Per **mGBA 0.10.x** scegli `Tools` → `Scripting...` → `File` → `Load script...`, quindi carica **`mGBA-KaizoBridge.lua`**.
3. Per una build VBA-M che esponga `Tools` → `Run Lua script...`, carica **`VBAM-KaizoBridge.lua`**.
4. L'overlay mostrerà il primo Pokémon valido della squadra live, con PS, livello, natura, statistiche, PP delle mosse e, durante una battaglia, il primo Pokémon avversario rilevato.

Con `Aggancia a mGBA` attivo (in alto a destra), il tracker si attacca a destra della finestra di mGBA, oppure a sinistra se a destra non c'è spazio: la segue quando la sposti, si riduce a icona e torna insieme a lei, e le due finestre vengono portate in primo piano insieme. Togli la spunta per spostarlo liberamente.

### Nota su VisualBoyAdvance-M 2.1.9

La versione VBA-M 2.1.9 mostrata nello screenshot non include il menu o il motore Lua necessario per caricare il suo bridge. L'overlay è pronto, ma per aggiornarsi in diretta necessita di una build/emulatore con supporto Lua effettivo. Non è un difetto della ROM e non richiede di modificarla. mGBA 0.10.5 usa il bridge dedicato `mGBA-KaizoBridge.lua`, non quello VBA-M.

Il bridge scrive solo `%LOCALAPPDATA%\KaizoIronmonRunDesk\vbam-live.txt` e non modifica la ROM, l'emulatore o i salvataggi. Le hack che spostano le strutture RAM rispetto a Rossofuoco BPRE potrebbero richiedere indirizzi personalizzati nel file Lua. I nomi delle mosse e gli oggetti sono mostrati come identificativi numerici per evitare di attribuire dati errati a una hack che ha modificato il Pokédex o le mosse.

La configurazione e l'archivio sono salvati solo in `%LOCALAPPDATA%\KaizoIronmonRunDesk`.

Questo progetto non include ROM, BIOS, emulatori o patch. Rispetta le licenze dei contenuti che usi e le regole della challenge.
