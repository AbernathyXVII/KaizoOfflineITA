# Kaizo / Ironmon Run Desk

## ⬇️ [SCARICA KAIZOOFFLINEITA (ZIP)](https://github.com/AbernathyXVII/KaizoOfflineITA/releases/latest/download/KaizoOfflineITA.zip)

Poi segui la guida [Come iniziare](#come-iniziare) qui sotto.

Un launcher Windows con tracker classico locale per run Pokémon Kaizo, Ironmon e Ironmon+.

**È gratis e lo resterà per sempre.** Non accetto donazioni e non metterò mai a pagamento nessun servizio di questa recomp.

Cosa c'è in più, cosa cambia e cosa manca rispetto al gioco sul sito di Poly: [DIFFERENZE-DAL-SITO.md](DIFFERENZE-DAL-SITO.md).

## Come iniziare

Ti servono solo un PC con Windows 10 o 11 e la tua copia di **Pokémon Rossofuoco** (un file `.gba`). Non devi installare niente: l'emulatore, mGBA, è già nel pacchetto. La prima volta serve internet, per scaricare le immagini dei Pokémon del tracker.

### La prima volta

1. **Scarica il pacchetto** dell'ultima Release con il link `SCARICA KAIZOOFFLINEITA (ZIP)` in cima a questa pagina.
2. **Sblocca lo ZIP.** Prima di estrarlo: tasto destro sullo ZIP › `Proprietà`, spunta `Annulla blocco` in basso e premi `OK`. Se la casella non c'è, va bene così. Senza questo passo Windows può chiedere conferma per ogni file o bloccare l'emulatore.
3. **Estrai tutto.** Tasto destro sullo ZIP › `Estrai tutto...` e scegli una cartella, per esempio `Documenti`. Non aprire i file da dentro lo ZIP.
4. **Apri il launcher.** Nella cartella estratta fai doppio clic su **`Avvia-Run-Desk.cmd`**. È l'unico file da aprire: emulatore e tracker partono da lì.
5. **Scegli la lingua**, se vuoi: `Italiano` o `English` in alto a destra.
6. **Carica la tua ROM.** Nel riquadro della ROM di Rossofuoco premi `Sfoglia` e scegli il file `.gba` della tua Rossofuoco. Il launcher se lo ricorda per le volte dopo e non lo modifica.
7. **Premi `▶ AVVIA LA ROM`.** In `SETTIMANA DELLA KAIZO` è già scelta la patch più recente. Il launcher crea la ROM della Kaizo e la apre in mGBA; per un attimo compare la finestra `Scripting` di mGBA, che si chiude da sola, e poi il tracker si apre nella stessa finestra, a destra del gioco. Bastano pochi secondi.
8. **Gioca.** I tasti di mGBA sono: frecce per muoversi, `X` = A, `Z` = B, `Invio` = Start, `Backspace` = Select, `A` = L, `S` = R. Puoi cambiarli in mGBA da `Tools` › `Settings...` › `Keyboard`. Col controller: croce o levetta sinistra per muoversi, `A` = A, `B` = B, `LB` = L, `RB` = R, `Menu` = Start, `View` = Select (sono i nomi dei controller Xbox). Si cambiano da `Controllers`, nella stessa finestra: `Set all` li chiede uno alla volta, poi premi `OK`. Non devi salvare: la run [si salva da sola](#salvare-lo-stato-della-run).
9. **È la tua prima Kaizo?** Il gioco ha un tutorial che spiega i primi passi. Qui parte spento: per accenderlo premi Start e scegli `OPTION`, poi `TUTORIAL`.

### Le volte dopo

Doppio clic su `Avvia-Run-Desk.cmd`, poi `▶ AVVIA LA ROM`: la ROM è già scelta. Se avevi una run in corso, riparti da lì.

Per cambiare c'è `QUANDO AVVII LA ROM`, sopra il pulsante. Di partenza c'è `Riprendi l'ultima run`; con `Chiedi ogni volta` decidi quando apri il gioco; con `Comincia una nuova` parti sempre da capo. La scelta resta salvata.

Il numero della beta è scritto in basso a sinistra, nel launcher e nel tracker, per esempio `Beta 11`. È a parte da quello delle versioni ufficiali. Qui non c'è l'avviso quando ne esce una nuova: le beta sono nella pagina [Release](https://github.com/AbernathyXVII/KaizoOfflineITA/releases), con la scritta `Pre-release`.

Hai scaricato una versione nuova? Chiudi mGBA e fai lo stesso dalla cartella nuova: la run in corso la ritrovi anche lì, e se il tracker di prima è rimasto aperto `▶ AVVIA LA ROM` lo chiude e apre quello nuovo. Finché mGBA resta aperto con quella ROM, invece, il tracker non cambia. Le versioni prima della v1.52 non salvano da sole: se la tua è una di quelle, prima di chiudere mGBA salva lo stato a mano (vedi sotto).

Nel launcher puoi anche, se vuoi:

- in `Team live` premere `LEGGI LIVE mGBA` per vedere il tuo Pokémon letto dal gioco aperto;
- creare una run e segnare badge, traguardi, tentativi, KO, PB e note;
- [copiare i tuoi dati](#copiare-i-tuoi-dati) in uno ZIP e rimetterli, anche su un altro PC.

### Salvare lo stato della run

La Kaizo non ha un salvataggio da cui ripartire: nel menu del gioco non c'è la voce per salvare e a ogni avvio la ROM comincia una run nuova. Per questo la run si salva sul tuo PC, accanto alla ROM della Kaizo in `%LOCALAPPDATA%\KaizoIronmonRunDesk`.

**Da sola, con `Auto-save`.** Il bridge salva la run ogni 10 secondi e all'inizio di ogni lotta. Se chiudi mGBA, o se si chiude all'improvviso, premi di nuovo `▶ AVVIA LA ROM` e la ritrovi.

- Durante una lotta non salva: se chiudi a metà, riparti dall'inizio di quella lotta.
- Quando il tuo Pokémon è esausto la run è finita, quindi il suo salvataggio viene tolto.
- Ogni settimana della Kaizo ha il suo. È uno solo: una run nuova prende il posto di quella di prima appena hai un Pokémon.
- Per spegnerlo togli la spunta ad `Auto-save`, in alto a destra nel tracker: il bridge smette di salvare e `▶ AVVIA LA ROM` comincia sempre una run nuova. La scelta resta salvata.

**A mano, con gli stati di mGBA.** Servono se vuoi tenere più di un salvataggio.

- **Salvare:** in mGBA scegli `File` › `Save state` (con mGBA in italiano: `File` › `Salva stato`), oppure premi `Shift+F10`, e clicca uno slot.
- **Riprendere:** scegli `File` › `Load state` (`File` › `Carica stato`), oppure premi `F10`, e clicca lo slot. Funziona anche dopo aver chiuso mGBA: riapri tutto con `Avvia-Run-Desk.cmd` e `▶ AVVIA LA ROM`, poi carica lo stato.
- Caricare uno stato non cambia la borsa uova, che sta sul PC fuori dal gioco: un uovo schiuso dopo aver salvato lo stato non torna nella borsa.

**Se usi un altro mGBA.** La versione 0.11 apre le run e gli stati salvati con la 0.10, ma non il contrario. Per questo l'`Auto-save` della 0.11 sta in un file a parte: se torni alla 0.10, il launcher te lo dice prima di aprire il gioco. I tasti del controller il launcher li mette solo nell'mGBA del pacchetto: nel tuo, se è la 0.11, assegnali tu da `Tools` › `Settings...` › `Controllers`.

### Copiare i tuoi dati

Borsa uova, Pokédex, storico, tentativi salvati, run salvate e preferenze stanno solo sul tuo PC. Per non perderli, o per portarli su un altro PC, usa i due pulsanti in alto a destra nel launcher:

- **`Copia dei dati…`** li mette in uno ZIP, dove vuoi tu. Puoi farlo anche mentre giochi.
- **`Ripristina…`** rimette i dati di uno ZIP al posto di quelli di adesso. Prima chiudi mGBA: il tracker si chiude con lui. I dati di adesso non vanno persi: finiscono in un'altra copia, e alla fine il launcher ti dice dove.

Nello ZIP non ci sono la ROM e il percorso della tua Rossofuoco: su un altro PC la scegli di nuovo.

### Una versione vecchia

Le versioni della recomp sono nella pagina [Release](https://github.com/AbernathyXVII/KaizoOfflineITA/releases), ognuna con la descrizione di cosa è cambiato. Per scaricarne una, apri la sua Release e in `Assets` scegli `KaizoOfflineITA.zip`, se disponibile, oppure `Source code (zip)`: entrambi contengono il pacchetto di quella versione. Poi segui gli stessi passi della prima volta.

- Fino alla v1.18 nello ZIP non ci sono le patch di Poly, e fino alla v1.19 non c'è mGBA.
- **Attenzione alla borsa uova.** Tutte le versioni usano la stessa borsa sul PC. Quelle dalla v1.17 alla v1.30 conoscono solo le uova singole: appena la borsa cambia (un uovo trovato, schiuso o eliminato), la riscrivono senza le uova speciali, le extra e le fusioni, che vanno perse. Le altre prima della v1.83 fanno lo stesso con le Uova Wonka. Le versioni prima della v1.17 non hanno le uova e la borsa non la toccano.

### Se qualcosa non va

- **Hai chiuso il tracker.** Premi di nuovo `▶ AVVIA LA ROM`: se mGBA è già aperto con quella ROM si riapre solo il tracker, e il gioco resta com'è.
- **«Il bridge non si è caricato da solo».** Può succedere se usi un tuo mGBA 0.10 e clicchi altrove mentre si carica. In mGBA scegli `Tools` › `Scripting...` › `File` › `Load script...` (con mGBA in italiano: `Strumenti` › `Scripting...` › `File` › `Carica script...`) e apri `mGBA-KaizoBridge.lua` dalla cartella del launcher.
- **Il launcher non accetta la ROM.** Il file è di un'altra versione o è già modificato: prova con un'altra copia di Rossofuoco. Quella giusta ha SHA-256 `3d0c79f1627022e18765766f6cb5ea067f6b5bf7dca115552189ad65a5c3a8ac`.
- **Windows blocca il launcher o mGBA.** Ripeti i passi 2 e 3 con lo ZIP sbloccato.
- **Nel tracker mancano le immagini dei Pokémon.** Arrivano da internet la prima volta che servono, poi restano sul PC.

**Hai un problema che qui non c'è? Scrivicelo: [➕ SEGNALA UN PROBLEMA](https://github.com/AbernathyXVII/KaizoOfflineITA/issues/new)**

1. Apri il link. Se GitHub te lo chiede, accedi con il tuo account oppure creane uno gratis con `Sign up`.
2. In `Title` scrivi il problema in poche parole, per esempio «Il tracker non mostra le mosse».
3. Nel riquadro grande sotto racconta cosa stavi facendo, quale settimana della Kaizo giocavi, che versione usi (è scritta in basso a sinistra nel tracker) e cosa è successo. Se puoi, trascinaci dentro uno screenshot.
4. Premi il pulsante verde in basso per inviare. La segnalazione resta nella scheda `Issues` del repo, dove vedi anche le risposte.

## Lingua

Launcher e tracker sono in italiano o in inglese: scegli `Italiano` o `English` in alto a destra, in uno dei due, e la finestra si riapre nella lingua scelta. La scelta vale per tutti e due e per il bridge in mGBA (avvisi e borsa uova), anche con la run già avviata, ed è salvata in `%LOCALAPPDATA%\KaizoIronmonRunDesk\language.txt`. La prima volta è italiano.

- In italiano mosse, abilità, strumenti, tipi e nature hanno i nomi e le descrizioni ufficiali italiani, presi da [PokeAPI](https://github.com/PokeAPI/pokeapi) e raccolti in `TrackerItalianData.ps1`. Per rifarlo: `python tools/GenerateItalianData.py <cartella data/v2/csv di PokeAPI> TrackerItalianData.ps1`.
- Restano come nella ROM: i nomi dei Pokémon e dei luoghi, le mosse G-Max, gli strumenti aggiunti da Poly e le poche descrizioni che non hanno una versione italiana.
- Il `View log` di `FINE RUN` riscrive ogni riga nella lingua scelta; le righe registrate prima di questa versione restano in italiano.
- I messaggi nella finestra `Scripting` di mGBA restano in italiano.

## Colore dello sfondo

Nel tracker, il quadratino a sinistra della lingua mostra il colore dello sfondo in uso. Cliccalo per cambiarlo in uno dei due modi:

- **con lo spettro dei colori:** nella striscia scegli la tinta, nel quadrato quanto è intensa e quanto è chiara;
- **con il codice esadecimale:** scrivilo nella casella, per esempio `#1F3B73`.

Il tracker si colora subito, in tutte le schede, e la scelta è salvata in `%LOCALAPPDATA%\KaizoIronmonRunDesk\background.txt`. Il colore originale è `#0A1019`. Cambia solo lo sfondo: i testi restano chiari, quindi con uno sfondo molto chiaro si leggono male.

## Creare la ROM della Kaizo di Poly

Il launcher non contiene ROM. Contiene le patch `.mxp` di StartAB, una per settimana, nella cartella `settimane`: la ROM viene creata sul tuo PC dalla tua Rossofuoco.

1. Procurati la tua copia di **Pokémon Rossofuoco** (SHA-256 `3d0c79f1…a8ac`).
2. In `EMULATORE` il launcher usa da solo mGBA 0.11.0 della cartella `mgba` (serve per il tracker in diretta). È in modalità portatile: le sue impostazioni restano in quella cartella, e se prima usavi l'mGBA di un'altra versione del pacchetto le riprende da lì. Fanno eccezione i tasti del controller salvati con mGBA 0.10: la 0.11 li numera in un altro modo, quindi tornano quelli di partenza. Premi `Sfoglia` solo se vuoi usare un altro emulatore, oppure `Scarica mGBA` per la pagina ufficiale.
3. Nel riquadro della ROM di Rossofuoco premi `Sfoglia` e scegli la tua Rossofuoco. Il launcher rifiuta una ROM diversa o modificata.
4. Scegli la settimana e premi `AVVIA LA ROM`. Il launcher applica la patch di quella settimana e le modifiche di KaizoOfflineITA (scouting a 8, 11 e 42, saggi rimossi, schermata «Save failed» bloccata, niente crash premendo `A` davanti ai Pokémon selvatici della mappa, niente Volo dalla Zona Safari), crea la ROM da giocare, per esempio `KaizoOfflineITA-2026-12-15.gba`, in `%LOCALAPPDATA%\KaizoIronmonRunDesk` e la apre in mGBA. Poi carica da solo il bridge in mGBA (per un attimo si vede la finestra `Scripting`) e apre il tracker in diretta, se non è già aperto. I tuoi file originali non vengono modificati.

**Settimane.** In `SETTIMANA DELLA KAIZO` scegli quale patch giocare: la più recente è in cima ed è quella scelta la prima volta. Ogni settimana ha la sua ROM, la sua run salvata e i suoi stati di mGBA. `AVVIA LA ROM` ricrea la ROM ogni volta, così ha sempre le modifiche più recenti di KaizoOfflineITA.

- Le patch in `settimane` hanno la data nel nome, per esempio `2026-12-15.mxp`. Ogni settimana la patch nuova si aggiunge lì.
- La patch del 3/11/2026 è rifatta dalla ROM già patchata da Poly di quella settimana, perché la `.mxp` non c'era più: dà la stessa ROM byte per byte.
- La prima volta che avvii la settimana della vecchia ROM unica `KaizoOfflineITA.gba`, il suo salvataggio e i suoi stati vengono copiati accanto alla ROM nuova.
- Le ROM e i salvataggi restano sul tuo PC: non vanno mai nel repository. Le patch sono di Poly: chi riceve il repository riceve anche loro.
- La guida e le evoluzioni del tracker sono scritte a mano su una settimana sola: per le altre potrebbero non tornare. Le città delle megapietre invece sono quelle della settimana che giochi, lette dai negozi della ROM.

Poly aggiorna la patch ogni settimana e ricompila la ROM, quindi tutto si sposta. Il launcher ritrova da solo:

- la tabella dei livelli dello scouting, i due saggi, l'inizio della schermata «Save failed», la routine che dà lo script dei personaggi e le mappe della Zona Safari, per rifare le stesse modifiche;
- i negozi che vendono le megapietre, per dire nel tracker in quali città si trovano;
- gli indirizzi che servono al bridge, confrontando il codice con le impronte di `KaizoSignatures.json` (solo hash). Li scrive in `%LOCALAPPDATA%\KaizoIronmonRunDesk\KaizoOfflineITA-map.lua` ogni volta che premi `AVVIA LA ROM`; il bridge legge quel file e non funziona su una ROM diversa da quella per cui è stato scritto.

Se qualcosa non si ritrova, il launcher lo dice invece di creare una ROM sbagliata. Il pronostico dello starter del rivale replica una routine di Poly: se Poly la cambia, resta spento finché non si aggiornano le firme in `KaizoSignatures.json`. Con la patch del 15/12/2026 la routine è compilata in modo diverso ma dà gli stessi risultati, e il pronostico funziona.

La schermata «Save failed. Checking the backup memory…» è bloccata perché nella patch di Poly non segnala un vero errore. Un salvataggio fallito davvero non la apre più, perché la funzione che lo faceva è vuota. Parte solo quando un'altra parte del gioco scrive per sbaglio sul suo segnale: allora salva di nuovo e lascia la grafica della mappa rovinata. Sul sito di StartAB può ancora comparire.

Premere `A` davanti a un Pokémon selvatico che gira sulla mappa, nella patch di Poly, fa partire uno script che non esiste, e il gioco può andare in crash. Qui quello script non parte più, in tutte le settimane. Per lottare basta camminargli contro, come sempre.

Dalla Zona Safari non si vola via. Nella patch di Poly si poteva ancora fare dalla prima delle quattro aree, quella dell'ingresso, aprendo la mappa e premendo `R`; nelle altre tre lo vietava già. Qui è vietato in tutte e quattro, in tutte le settimane.

Per controllare una patch nuova: `.\tools\TestKaizoRomBuilder.ps1 <Rossofuoco.gba> <patch.mxp>` mostra cosa trova e cosa resta spento. `.\tools\TestKaizoWeeks.ps1 <Rossofuoco.gba>` prova tutte le settimane della cartella `settimane`.

## Lettura automatica del team

In `Team live`, nel launcher, `LEGGI LIVE mGBA` legge dal gioco aperto il primo Pokémon della squadra: livello, PS, natura e cromatismo. Premilo di nuovo per aggiornarlo.

Per proteggere la privacy, la ROM e le run salvate non vengono caricate o trasmesse online.

## Overlay live senza salvataggi

Per le hack che non consentono salvataggi, il pacchetto include un overlay da stream e bridge Lua che leggono la RAM e non hanno bisogno di salvataggi.

1. Con `AVVIA LA ROM` e mGBA, overlay e bridge partono da soli; se chiudi l'overlay, `AVVIA LA ROM` lo riapre. Puoi posizionare e ridimensionare la finestra per OBS.
2. Se il bridge non si è caricato da solo (il launcher lo dice) o hai aperto mGBA da te: in **mGBA** scegli `Tools` → `Scripting...` → `File` → `Load script...`, quindi carica **`mGBA-KaizoBridge.lua`**. Dalla versione 0.11 mGBA lo carica all'avvio; con la 0.10, che non lo sa fare, il launcher usa quei menu al posto tuo.
3. L'overlay mostrerà il primo Pokémon valido della squadra live, con PS, livello, natura, statistiche, PP delle mosse e, durante una battaglia, il primo Pokémon avversario rilevato.

Quando in lotta una mossa alza o abbassa una statistica, accanto compaiono il valore di quel momento e una freccia per ogni livello: verde se sale, rossa se scende. Sotto `BST` ci sono anche la precisione (`PREC`) e l'evasione (`EVA`), del tuo Pokémon e dell'avversario: partono da `100%` e, per esempio, un livello in meno vale `75%` e uno in più `133%`. Fuori dalla lotta c'è `—`.

Se preferisci non sapere tutto dell'avversario, spunta `Nascondi informazioni del nemico` in alto a destra nel tracker. Al posto delle sue statistiche, della natura, dell'abilità e delle mosse compare un `?`. Ogni mossa si scopre quando la usa e da quel momento resta visibile. Se una sua statistica sale o scende si vedono solo le frecce, mai il numero. Nome, livello, tipi, PS, stato e strumento dell'avversario restano visibili, e del tuo Pokémon si vede sempre tutto. La scelta rimane salvata.

Sopra i due Pokémon, `Pokémon dell'avversario` mostra una Poké Ball per ogni Pokémon dell'allenatore avversario (grigia quando è esausto), oppure `Pokémon selvatico` con un Pokémon selvatico. Negli incontri selvatici confermati indica anche se l'avversario può megaevolvere; se i dati non sono sufficienti mostra `Mega: —` o attende la conferma. Accanto, `Il mio Pokémon` dice se il tuo Pokémon ha una Mega, anche quando si è già megaevoluto, e in quali città si compra la sua megapietra nella settimana che giochi (a Rayquaza non serve: gli basta la mossa Ascesa del Drago).

Tipo, classe, potenza e precisione delle mosse sono letti dalla ROM: per molte mosse non coincidono con quelli dei giochi più recenti (Lanciafiamme ha potenza 95, non 90; Fascino è di tipo Normale, non Folletto). Potenza e precisione sono quelle del riepilogo del gioco: dove lì ci sono dei trattini, il tracker mostra `—`.

Potenza, precisione e PP di una mossa sono in verde quando ha lo STAB, cioè quando il suo tipo è uno dei tipi di chi la usa. Vale per il tuo Pokémon e per l'avversario, con i tipi del momento: se una Mega Evoluzione li cambia (Sceptile da Erba diventa Erba/Drago), cambiano anche le mosse in verde. Le mosse di stato e quelle a danno fisso non hanno lo STAB e restano bianche.

Quando il tuo Pokémon o quello avversario è shiny, a destra del suo nome compare una stellina blu.

Il tracker usa le icone dei box Pokémon HOME, con varianti per molte forme, Mega e Pokémon cromatici. Quando l'icona specifica non è disponibile o non è identificabile con sicurezza, può usare un'altra immagine o la forma base. Le icone mancanti vengono scaricate in locale al primo utilizzo.

Il `POKÉDEX` registra automaticamente i Pokémon visti e quelli catturati o ricevuti, distinguendo anche gli shiny quando la ROM e la lettura li confermano. Gli incontri avvenuti prima di questa funzione non possono essere ricostruiti automaticamente; le vecchie spunte manuali restano visibili come tali. I dati automatici sono in `%LOCALAPPDATA%\KaizoIronmonRunDesk\pokedex-events.jsonl` e le spunte manuali precedenti in `tracker-collections.json`: entrambi i file restano sul PC dopo il reset della run e quando si scarica una nuova versione. Per conservarne una copia usa [`Copia dei dati…`](#copiare-i-tuoi-dati) nel launcher.

Anche `STORICO` registra automaticamente gli shiny riconosciuti con certezza, associandoli alla run corrente. Sono inclusi quelli incontrati e quelli nella squadra; lo stesso Pokémon non viene contato di nuovo se viene catturato. Rimane possibile aggiungere manualmente gli shiny non rilevati. Le registrazioni precedenti non possono essere ricostruite automaticamente. Lo storico è salvato in `%LOCALAPPDATA%\KaizoIronmonRunDesk\run-history.jsonl`, compreso in [`Copia dei dati…`](#copiare-i-tuoi-dati).

Quando il tuo Pokémon è esausto, per impostazione predefinita la run ricomincia automaticamente: l'avversario parla e il reset avviene quando lo schermo inizia a diventare nero, prima del messaggio dei soldi persi (dove offline la patch va in crash). Per scegliere invece cosa fare, apri `FINE RUN` in basso, accanto a `STORICO`, anche durante una run, e disattiva `Ricomincia automaticamente dopo un KO`. La preferenza rimane salvata. Alla successiva sconfitta il gioco resta fermo e si apre il pannello `FINE RUN`. Mostra le run totali e offre `Ricomincia da capo`, `Riprova la lotta` (torna all'inizio della lotta persa, se lo script era già caricato quando è cominciata), `Salva questo tentativo` (statistiche e log in `tentativi-salvati`) e `View log`, con tutto quello che è successo nella run: lotte, Pokémon sconfitti con luogo, livello, PS e PP, mosse usate e subite, mosse imparate, livelli, evoluzioni, catture e oggetti trovati.

Dopo ogni lotta vinta c'è il 10% di trovare un uovo, che finisce nella scheda `BORSA UOVA` e ci resta anche dopo un reset. Escono, tutte con la stessa probabilità, le uova normali e le uova speciali (Tera, Mega, Draft e le altre); una volta su dieci invece esce un uovo extra (Rotom, God, Matrix e gli altri), che sul sito si ottiene con le missioni. La borsa ha i tre scomparti del sito: 16 uova normali, 6 speciali e 6 extra. Nel Centro Pokémon di Smeraldopoli la scheda si apre da sola quando parli con un addetto. Quello a destra schiude le uova normali, speciali ed extra: scegli l'uovo e premi `Schiudi`. Quello a sinistra ha la macchina delle fusioni, come sul sito: premi `Scegli` su un uovo normale per metterlo nella macchina, poi `Fondi` su un secondo uovo fra quelli che si fondono con lui (sugli altri `Fondi` resta spento). Le due uova si consumano e ne nasce un Pokémon. Di solito il primo Pokémon della squadra viene sostituito da quello nato, al livello 8; alcune uova speciali fanno scegliere qualcosa nel gioco. In ogni run il gioco lascia schiudere un uovo a destra e una fusione a sinistra. Le fusioni trovate nelle lotte con le versioni precedenti restano nella borsa e si schiudono a sinistra con `Schiudi`. `Elimina` toglie un uovo dalla borsa.

Fra le uova speciali c'è l'Uovo Wonka, che il gioco conosce dalla settimana del 15/12: nelle altre non esce e, se ne hai uno, resta nella borsa. Schiuso dall'addetto a destra ti dà un Wonka Ticket. Con quello la guardia del Poké Market di Smeraldopoli ti lascia passare dalla porta in alto, e nel retro Noland offre cinque cose, diverse in ogni run: un Pokémon, uno strumento, delle Caramelle Rare, un premio a sorte o un Pokémon misterioso. Se ne sceglie una sola; i due Pokémon prendono il posto del primo della squadra.

Il tracker sta dentro la finestra di mGBA, a destra del gioco: è una finestra sola, che si sposta, si ingrandisce e va a schermo intero tutta insieme (`Alt+Invio`). I tasti restano al gioco anche quando premi un pulsante del tracker; vanno al tracker solo mentre scrivi in una sua casella, come la ricerca del Pokédex, e tornano al gioco appena ci fai clic sopra. `Audio/Video` › `Frame size` di mGBA cambia la grandezza del gioco e lascia intero il tracker. Quando chiudi, il tracker rimette nella configurazione di mGBA la misura del solo gioco, così con un altro gioco la finestra non si apre larga.

Per avere due finestre togli la spunta a `Finestra unica`, in alto a destra nel tracker: la scelta resta salvata. Il tracker si apre in una finestra sua anche se mGBA non è ancora aperto. Apri mGBA sempre dal launcher: se lo apri da solo, gli slot dei salvataggi finiscono in parte sotto il tracker e, col driver video `Software (Qt)`, il tracker resta in una finestra sua.

Con due finestre e `Aggancia a mGBA` attivo (in alto a destra), il tracker si attacca a destra della finestra di mGBA, oppure a sinistra se a destra non c'è spazio, e la segue quando la sposti. Se riduci a icona una delle due finestre si riduce anche l'altra, e quando ne riapri una torna anche l'altra; vengono portate in primo piano insieme anche quando selezioni mGBA con `Alt+Tab`. Togli la spunta per spostare il tracker liberamente e usare le due finestre separatamente.

Quando chiudi mGBA si chiude subito anche il tracker, con la spunta o senza. Se hai più di un mGBA aperto, si chiude con l'ultimo.

Il bridge scrive solo in `%LOCALAPPDATA%\KaizoIronmonRunDesk` (`vbam-live.txt`, `pokedex-events.jsonl`, lo storico delle run, il log `run-log.jsonl`, la borsa `egg-bag.txt` e la run salvata da sola) e non modifica la ROM, l'emulatore o i salvataggi. Per schiudere un uovo scrive nella RAM del gioco la stessa risposta che darebbe il sito. Le hack che spostano le strutture RAM rispetto a Rossofuoco potrebbero richiedere indirizzi personalizzati nel file Lua. I nomi degli strumenti tenuti dai Pokémon sono letti dalla ROM.

La configurazione e l'archivio sono salvati solo in `%LOCALAPPDATA%\KaizoIronmonRunDesk`.

Questo progetto non include ROM né BIOS. Include le patch di Poly nella cartella `settimane` e mGBA 0.11.0 per Windows, non modificato, nella cartella `mgba`: mGBA ha licenza MPL 2.0 (autori e licenze in `mgba/README.html`, `mgba/LICENSE.txt` e `mgba/licenses`) e il suo codice sorgente è su https://github.com/mgba-emu/mgba. Rispetta le licenze dei contenuti che usi e le regole della challenge.
