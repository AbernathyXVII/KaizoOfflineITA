# Differenze dal sito di Poly

KaizoOfflineITA è la Kaizo di Poly (Season 4 di StartAB) giocata offline su mGBA. La ROM la crea il launcher a partire dalla tua Rossofuoco e dalle patch `.mxp` ufficiali, che sono nella cartella `settimane`.

Il gioco è quello della patch: mappe, Pokémon, allenatori e regole li decide Poly e cambiano ogni settimana. Qui sotto c'è solo quello che cambia rispetto a giocare sul sito.

## In più

**Tracker accanto a mGBA, per tutti.** Sul sito c'è un tracker riservato agli abbonati Twitch: i due non sono stati confrontati funzione per funzione. Il nostro mostra:

- il primo Pokémon della squadra, letto dal gioco in diretta: PS, livello, natura (anche quella cambiata dall'NPC delle nature), abilità, statistiche e mosse con tipo, classe, potenza e precisione della ROM, PP, descrizioni ed efficacia, con i numeri in verde per le mosse con lo STAB;
- in lotta, di quanto sono salite o scese le statistiche, la precisione e l'evasione, tue e dell'avversario;
- in lotta, il Pokémon avversario e sopra una Poké Ball per ogni Pokémon dell'allenatore (grigia quando è esausto), oppure `Pokémon selvatico`;
- se vuoi, il minimo sull'avversario: con `Nascondi informazioni del nemico` le sue statistiche, la natura e l'abilità restano nascoste, e ogni mossa si scopre quando la usa;
- accanto, il tuo Pokémon e, se ha una Mega, la città dove trovi la megapietra;
- una stellina blu a destra del nome, se il tuo Pokémon o l'avversario è shiny;
- il pronostico dello starter del rivale, il meteo e gli stati alterati;
- le schede `GUIDA`, `POKÉDEX`, `UOVA`, `EVOLUZIONI`, `MEGA`, `PUNTI`, `BORSA UOVA`, `COPERTURA`, `CURE`, `STORICO` e `FINE RUN`.

Sta dentro la finestra di mGBA, accanto al gioco, oppure in una finestra sua che la segue; si chiude insieme a lei. Il colore dello sfondo lo scegli tu. È in italiano o in inglese, a scelta: in italiano mosse, abilità, strumenti, tipi e nature hanno i nomi e le descrizioni ufficiali.

**Pannello `FINE RUN`.** Quando il tuo Pokémon è esausto la run ricomincia da sola. Se in `FINE RUN` togli la spunta a `Ricomincia automaticamente dopo un KO`, invece, il gioco si ferma e puoi scegliere:

- `Ricomincia da capo`;
- `Riprova la lotta`, che torna all'inizio della lotta persa;
- `Salva questo tentativo`, che salva statistiche e log;
- `View log`.

Sul sito al suo posto c'è la schermata del sito per ricominciare da capo.

**Settimane passate.** Sul sito si gioca solo la patch della settimana. Offline il launcher ha anche le patch delle settimane passate, dal 3/11/2026, e scegli quale giocare, ognuna col suo salvataggio.

**Diario e storico delle run.** Il diario registra tutto quello che succede nella run:

- le lotte e i Pokémon sconfitti, con luogo, livello, PS e PP;
- le mosse usate e subite e le mosse imparate;
- i livelli, le evoluzioni, le catture e gli oggetti trovati.

Lo storico conta le run fatte. Tutto resta sul PC.

## Diverso

**Funzione degli abbonati Twitch attiva per tutti.** Sul sito due NPC, i «saggi», danno una funzione solo agli abbonati. Qui la funzione è già attiva nella ROM: lo scouting usa sempre il livello più alto di ogni gruppo (8, 11 e 42). Sul sito, senza la funzione, quel livello esce metà delle volte. La patch controlla solo se il tracker è sbloccato: non distingue i livelli di abbonamento (tier). I due saggi sono tolti dalla mappa.

**Fine della run.** Sul sito, quando il Pokémon è esausto, è il sito a chiudere il tentativo e a mostrare la schermata per ricominciare. Offline la patch non trova il sito: dopo che l'avversario ha parlato, al messaggio dei soldi persi va in crash. Un attimo prima la run ricomincia da sola oppure, se hai spento il riavvio automatico, il bridge ferma il gioco e apre `FINE RUN`.

**Schermata «Save failed».** Nella patch di Poly non segnala un vero errore di salvataggio. Parte quando un'altra parte del gioco scrive per sbaglio sul suo segnale, salva di nuovo e lascia la grafica della mappa rovinata. Offline è bloccata; sul sito può ancora comparire.

**`A` davanti ai Pokémon selvatici della mappa.** Nella patch di Poly, premere `A` davanti a un Pokémon selvatico che gira sulla mappa fa partire uno script che non esiste, e il gioco può andare in crash. Offline quello script non parte più: per lottare basta camminargli contro, come sempre. Sul sito non è stato provato.

**Volo dalla Zona Safari.** Nella patch di Poly, dalla prima delle quattro aree della Zona Safari, quella dell'ingresso, si può volare via aprendo la mappa e premendo `R`; dalle altre tre no. Offline non si vola da nessuna delle quattro.

**Tutorial.** Nella patch di Poly la prima run comincia col tutorial acceso, e resta così finché non lo si spegne. Offline parte spento: si accende dalle opzioni del gioco, alla voce `TUTORIAL`, e la scelta resta anche dopo aver chiuso tutto.

**Emulatore e salvataggi.** Si gioca con mGBA sul PC invece che nel browser. Dal menu del gioco non si salva e a ogni avvio la ROM comincia una run nuova. Offline il bridge salva da solo la run in corso, ogni 10 secondi e all'inizio di ogni lotta, e il launcher la riprende quando riapri tutto: si spegne con la casella `Auto-save` del tracker. Ci sono anche gli stati di mGBA.

**Patch nuove.** Ogni settimana la `.mxp` nuova va aggiunta nella cartella `settimane`. Il launcher rifà da solo le modifiche qui sopra e ritrova gli indirizzi che servono al tracker. Se non li trova, lo dice invece di creare una ROM sbagliata.

**Uova.** Sul sito le uova si vincono a fine tentativo e le gestisce il sito. Offline le gestisce il bridge, tutto sul PC:

- dopo ogni lotta vinta, anche contro un Pokémon selvatico, c'è il 10% di trovare un uovo;
- escono le uova normali e le uova speciali del catalogo del sito, tutte con la stessa probabilità. Le fusioni non escono: come sul sito si fanno dall'addetto a sinistra, unendo due uova normali;
- una volta su dieci esce invece un uovo extra: sul sito si ottengono con le missioni, che offline non ci sono;
- la borsa ha i tre scomparti del sito (16 normali, 6 speciali, 6 extra) e conserva le uova anche dopo un reset;
- si schiudono nel Centro Pokémon di Smeraldopoli: dall'addetto a destra le uova normali, speciali ed extra, da quello a sinistra le fusioni. In ogni run il gioco lascia schiudere un uovo e una fusione;
- dopo il messaggio dell'addetto, sul sito l'uovo si sceglie in una griglia che il sito disegna sopra il gioco, con una fila per scomparto. Dall'addetto a sinistra il sito disegna invece una macchina con due capsule: messo il primo uovo, restano accese solo le uova che si fondono con lui. Offline non ci sono né la griglia né la macchina: si apre da sola la scheda `BORSA UOVA` del tracker, con gli stessi tre scomparti nello stesso ordine. A sinistra il primo uovo si mette nella macchina con `Scegli` e il secondo si sceglie con `Fondi`, che resta acceso solo sulle uova che si fondono con il primo.

Le probabilità non sono quelle del sito, che non le mostra: le hai scelte tu.

Le differenze del catalogo:

- l'uovo Folletto non c'è più, come sul sito: non esce, ma quello già nella borsa si schiude ancora;
- l'uovo Wonka, che sul sito sta fra le speciali, c'è dalla settimana del 15/12: le patch di prima non lo conoscono, quindi lì non esce e non si schiude. Dà un Wonka Ticket, da portare nel retro del Poké Market di Smeraldopoli;
- l'uovo Lotta e l'uovo Volante non si fondono: il sito elenca la loro fusione, ma la patch del 15/12 non ha i suoi Pokémon;
- gli effetti delle uova speciali ed extra li decide la ROM. Sono stati provati uno per uno fuori dal gioco, ma non tutti in una run vera. L'uovo Easy il gioco non lo schiude più quando l'avventura è avanti (nella prova, con il primo Pokémon al livello 24): in quel caso resta nella borsa.

**Pokédex e catalogo uova nel tracker.** Il `POKÉDEX` si compila da solo con i Pokémon visti e catturati, shiny compresi. Il catalogo della scheda `UOVA` lo compili tu. Restano sul PC: non si sincronizzano con StartAB.

**Punti.** La scheda `PUNTI` calcola i punti dal BST della specie, ma non finiscono in nessuna classifica.

## Non c'è

**Account e classifica.** Non ci sono l'accesso con Twitch, l'invio dei tentativi, i punti in classifica e il tracker per abbonati del sito. Niente viene mandato a StartAB.

**Tornei e altri eventi.** Sul sito, oltre alla Season 4, ci sono altri eventi, come il Wonka Tournament. Offline ci sono solo le patch della Season 4.

**Regole della Season 4.** Nelle patch ci sono regole che rendono il gioco più difficile e che si accendono solo con un comando del sito. Offline non lo manda nessuno, quindi restano spente. Accese, nella patch del 15/12 fanno questo:

- contro gli allenatori, un avversario dal livello 25 in su attacca per primo anche se è più lento, quando la differenza di velocità è minima (meno del 4%, o del 7% dal livello 66);
- gli effetti secondari delle mosse degli avversari sono più probabili, per esempio 39% invece di 30%;
- gli allenatori comuni giocano meglio, tanto più spesso quanto più è alto il livello del tuo primo Pokémon;
- quasi tutti gli allenatori hanno più spesso Pokémon forti, soprattutto fino al livello 29;
- se il tuo Pokémon sale di livello e dovrebbe imparare una mossa che alza le statistiche, come Danzaspada, 9 volte su 10 ne impara un'altra;
- le cure forti trovate a terra diventano spesso un altro oggetto, soprattutto se la borsa ne è già piena. Dopo molti oggetti senza cure, però, arriva una bibita.

Sono state provate fuori dal gioco, eseguendo il codice della patch. Non è stato controllato se sul sito sono accese.

**Comandi nascosti sulle probabilità.** Nelle patch ci sono anche comandi con il nome cifrato, con cui il sito può cambiare le probabilità di una singola partita: danni, brutti colpi, effetti secondari, paralisi, confusione, sonno e mosse a vuoto, separatamente per chi gioca e per l'avversario, più il prossimo oggetto a terra e la prossima mossa imparata. Non toccano statistiche, IV, nature, shiny e cattura. Le patch non dicono chi li riceve, e non si sa se sono mai stati usati. Offline non li manda nessuno: le probabilità sono quelle normali, uguali per tutti.

**Le altre risposte del sito.** Tutto quello che la ROM chiede al sito resta senza risposta. C'è, per esempio, la richiesta di salvataggio forzato: al suo posto offline c'è l'auto-save.

**Gli altri comandi del sito.** Oltre a quelli qui sopra e ai due per schiudere le uova, che offline manda il bridge, il sito può mandare alla ROM due comandi per il suo tracker e altri 17, con nomi come Pokémon in regalo, soldi, strumenti, medaglie, Master Ball, vittoria automatica e invincibilità. Offline non li manda nessuno, ma non si perde niente: nelle patch del 3/11, del 5/12 e del 15/12 quei 17 comandi nel gioco non fanno nulla, rimandano solo un messaggio al sito.
