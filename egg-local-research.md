# Uova locali: ricerca preliminare

Obiettivo concordato: ottenere uova nelle run, conservarle ai reset e alle
riaperture, schiuderle nel Centro Pokémon, senza sincronizzazione StartAB.
La ROM e il salvataggio attuali devono restare intatti; ogni prova modifica
soltanto copie isolate.

## Evidenze

- La guida S4 locale descrive 16 posti per uova normali, sei per speciali e
  sei per extra; le extra non droppano in run. Indica il Centro Pokémon di
  Viridian per schiusa e fusioni.
- Il client riceve `eggsAwarded` a fine try e richiede la borsa all'API con
  sessione autenticata. Il catalogo è dinamico e non è emerso nei file JS.
- SHA-256 della ROM personalizzata esaminata:
  `7458c3e79bc4c1a123ab434d2f3e2919f1c5ab6807b589beaa8979e925d7c57e`.
  Contiene stringhe CMD_OPEN_MENU_EGG (0x08363AC0), CMD_HATCH_EGG
  (0x08364968), CMD_HATCH_FUSION (0x08364978), CMD_GIVE_EGG (0x083649C8).
- La coda verificata dal bridge per questa ROM inizia a 0x03002D88 e ha
  otto record da 0x40; gli indici sono 0x03001D5D e 0x03001D5E.
  La presenza dei nomi non basta a dimostrare direzione o semantica dei
  relativi comandi; non scriverli nella coda senza verifica.
- La sonda `outputs/mGBA-Egg-Protocol-Probe.lua` è in sola lettura e
  registra i soli record EGG/FUSION osservati, previa verifica ROM. La
  compilazione Lua e un test con coda simulata sono riusciti. In gioco,
  interagendo con gli addetti, ha rilevato `CMD_OPEN_MENU_EGG` e
  `CMD_OPEN_MENU_FUSION` in quella coda, con avanzamento del produttore.
- Nell'emulatore del sito è stato osservato un percorso host→ROM con la
  stringa `CMD_HATCH_EGG;<argomento>$`, header a 0x0203FF00 e testo a
  0x0203FF08. L'argomento e il protocollo completi restano da accertare.
- La tabella statica a 0x08BFBA9C contiene 37 liste: estrazione verificata in
  `work/startab-egg-pools-verified.json`. Il 7 dicembre il pool dell'Uovo
  Matrix visibile sul sito è risultato identico alle 18 voci del tipo 40
  nella ROM, anche nell'ordine. Questo conferma il caso Matrix, non tutti i
  tipi o i loro nomi. La guida non specifica le probabilità dei drop.
- Prova dinamica su mGBA figlio e copie isolate di ROM e salvataggi: comando
  `CMD_HATCH_EGG;1$` con battaglia inattiva e VAR_4041=0. ACK ricevuto,
  VAR_4041 da 0 a 2; il lead valido (specie 477, livello 24) è stato
  sostituito da un Pokémon valido (specie 18, livello 8). Controllo negativo
  senza invio: lead e VAR_4041 invariati nello stesso intervallo. Evidenze in
  `work/egg-isolated/trial-one` e `work/egg-isolated/trial-control`.
  La conferma vale per questa ROM, questo stato e il tipo 1: non estenderla
  automaticamente ai tipi speciali o alle fusioni.
- Un batch separato di 18 processi isolati ha osservato che i tipi normali
  1–9 e 11–19 producono un lead valido di livello 8 nel pool associato e
  VAR_4041=2. È un campione per tipo, non prova ogni possibile evento.
- Per i tipi speciali 20–37, le prove isolate hanno osservato una sostituzione
  del lead per tutti tranne 21 e 23; per questi due l'ack non bastava a
  stabilire l'effetto. I percorsi speciali possono avere effetti aggiuntivi:
  non abilitarli solo in base a questa osservazione.
- Un'altra prova isolata ha combinato store PowerShell, ticket e claim Lua,
  singolo comando al processo figlio mGBA, riscontro di lead/VAR/checksum e
  conferma dello scarico nell'inventario. Il secondo claim è stato rifiutato.
  Il bridge reale e la continuità fra processi non sono ancora integrati.

## Questioni aperte

1. Identificare handshake, direzione e argomenti del protocollo, in particolare
   la schiusa, prima di scrivere in RAM o nei salvataggi.
2. Ottenere o concordare pool e criteri di drop: la guida e il client non
   stabiliscono probabilità e regole server aggiornate della S4.
3. Progettare persistenza locale e idempotenza delle assegnazioni/schiuse,
   incluso controllo di squadra piena, reset e riavvio del PC.
4. Verificare su ROM e salvataggi isolati, poi validare in gioco. Non
   dichiarare il sistema equivalente al sito prima di questi controlli.
