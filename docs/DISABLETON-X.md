# Disableton X

Disableton X aggiunge gli strumenti suonati dalla tastiera alla batteria a groove.
Sostituisce Disableton e conserva identificativo, porta MIDI `Disableton`, brani,
groove, impostazioni e associazioni esistenti. Michele ha autorizzato il 5 dicembre
2026 la distribuzione attraverso l'app e ha confermato l'installazione dell'aggiornamento
standard **0.1.76**, autorizzando ora la pubblicazione di X. Il collaudo finale
con Korg e REAPER avverrà sull'app installata. Vedere [UPGRADE-X.md](UPGRADE-X.md).

## Canali e split

- In Preparazione e Comandi, la barra **Strumenti** contiene il menu
  **Canale MIDI di partenza**, da 1 a 16. **In uso** mostra il canale effettivo,
  anche quando il comando Cambio strumento ne richiama un altro.
- In **Impostazioni → Tastiera → strumenti in REAPER**, la prima nota suonabile
  è inizialmente **C3 (48)**. Tutte le note inferiori rimangono riservate ai comandi;
  le associazioni e i loro canali d'ingresso non vengono riscritti.
- **Attiva secondo split** aggiunge una zona alta da **C5 (72)**. Il punto si può
  spostare. Il canale iniziale della zona bassa è 1, quello della zona alta è 2.
  Con **Trasposizione zona bassa** e **Trasposizione zona alta** scegli da −24 a +24 semitoni. Lo zero mantiene l’intonazione originale. Con −12 nella zona alta, C5 invia C4. Il punto di split resta sul tasto fisico scelto. La zona bassa mantiene la trasposizione durante Cambio strumento e copre tutta la parte suonabile quando lo split è spento.
  I menu delle due zone sono indipendenti. Il secondo split è spento all'inizio.
- Le note suonabili arrivano subito alla porta MIDI **Disableton**, anche quando
  la batteria è ferma o usa un'uscita diversa. In REAPER, ogni traccia strumento
  deve ascoltare il canale scelto. Per suonare solo il suono software, controllare
  anche il Local Control della Korg secondo la propria configurazione.

## Cambio strumento

È un unico comando per passare dallo strumento di partenza a quello alternativo.
Si scelgono la modalità **Hold** o **Instant** e il CC da assegnare; il comando
non è legato a un pulsante specifico della tastiera.

In **Impostazioni → Cambio strumento**, usare **Imposta CC manualmente** oppure **Impara CC**.
Una nuova associazione manuale parte dal **canale d'ingresso 16**, come i comandi
predefiniti di Disableton. Le associazioni già salvate mantengono il proprio canale.
Impara legge numero CC e canale d'ingresso; il **Canale richiamato** si sceglie
nel software (inizialmente 2). L'associazione si può imparare anche da
**Comandi → Aggiungi comando → Cambio strumento (Impara CC)**.

Comportamento confermato da Michele il 5 dicembre 2026:

- **Hold**, predefinito: una pressione passa allo strumento alternativo; la pressione
  successiva torna allo strumento di partenza.
- **Instant**: si usa lo strumento alternativo mentre si tiene premuto, con ritorno
  allo strumento di partenza al rilascio.
- Con secondo split attivo, il cambio strumento riguarda **solo la zona inferiore**.

Il software rileva una pressione quando il CC passa da meno di 64 ad almeno 64.
Valori alti ripetuti non producono altre pressioni. Per questi comportamenti
impostare il controllo assegnato su **Momentary**: valore alto alla pressione,
basso al rilascio. **Ultimo CC ricevuto** mostra ciò che arriva realmente.
Questa configurazione va verificata sulla Korg: una configurazione Toggle che
invia solo uno stato alternato a ogni pressione non identifica il rilascio fisico.

Un CC già assegnato ai comandi dei groove o a un volume non viene riassegnato
silenziosamente. Sceglierne un altro o eliminare prima la vecchia associazione.
Non si usano Program Change per scegliere gli strumenti né intervalli di valori
CC per selezionare i sedici canali. I vecchi Program Change dei brani restano leggibili.

## CC degli strumenti e precedenza dei comandi

Un'associazione identifica **numero CC + canale MIDI d'ingresso**. Se quella coppia
è assegnata a un comando di Disableton (groove, volume, Cambio strumento ecc.),
il comando ha la precedenza e il CC non viene inoltrato agli strumenti, neppure
al rilascio. Il canale 16 da solo non riserva tutti i CC all'app.

Un **CC libero** è una coppia senza assegnazione a un comando. Per esempio,
CC74 sul canale 16 può comandare Fill, mentre CC74 sul canale 1 rimane disponibile
per il filtro dello strumento se non gli è stato assegnato un comando.

Con lo **split attivo**:

- I CC liberi, inclusa la **mod wheel (CC1)**, seguono il canale della **zona alta**.
- Anche il **pitch bend** riguarda la zona alta e le sue note ancora tenute.
  Se si modifica lo split o un canale mentre il bend è spostato, il ritorno al centro
  ripristina anche gli strumenti precedentemente interessati, evitando intonazioni bloccate.
- Il **sustain (CC64)** riguarda la **zona bassa**, compresi gli strumenti precedenti
  con note ancora tenute o sostenute dopo un Cambio strumento. Non si applica alle
  nuove note della zona alta.
- L'**aftertouch** mantiene il comportamento precedente: quello di canale raggiunge
  le zone correnti e le note tenute; quello polifonico segue la nota interessata.

Senza split, i CC liberi seguono lo strumento selezionato; sustain e pitch bend
raggiungono anche gli strumenti con note ancora attive. I comandi MIDI di reset
e spegnimento delle note mantengono la gestione di tutti gli strumenti interessati.
Per separare i controlli delle due zone, assegnare alle zone canali MIDI diversi.

## Volumi degli strumenti

**Comandi → Aggiungi comando → Volume strumento · canale N (manopola)** avvia
Impara per quel volume. Gira la manopola desiderata: viene memorizzata l'associazione
CC, che appare tra gli altri controlli e può essere reimparata o eliminata.
Sono disponibili anche i cursori in **Comandi → Volumi degli strumenti** e nelle
impostazioni della tastiera.

Al valore **0** Disableton rilascia il sustain sul canale e sospende i nuovi attacchi e i CC diretti allo strumento. I rilasci delle note, il pitch bend e i comandi di Disableton restano attivi. Alzando il volume riprende l’inoltro dei nuovi CC. I valori **1–127** regolano il **50–200% della velocity delle
nuove note**, con limite MIDI 1–127; non è il CC7 del mixer di REAPER e non modifica
il volume di una nota già tenuta. Le manopole usano l'intero intervallo CC 0–127.
Il pulsante **100%** ripristina la forza originale. Le associazioni si salvano;
i valori dal vivo ripartono da 100% all'avvio, come l'intensità della batteria.

Ogni canale d'uscita ha il proprio volume: per esempio canale 1, canale 2 richiamato
dal comando Cambio strumento e canale 3 assegnato alla zona alta. Due zone sullo stesso canale condividono
il volume. L'intensità e il canale dei groove restano indipendenti.

## Note tenute, sustain e Panic

Un cambio di canale o di split riguarda le nuove note. Il rilascio di una nota
già premuta viene inviato allo strumento sul quale era iniziata. Il sustain viene
rilasciato anche sugli strumenti precedenti della zona bassa. Con lo split attivo,
il pitch bend segue la zona alta; l'aftertouch mantiene la gestione descritta sopra.

Panic, disconnessione e chiusura rilasciano le note della tastiera. Con X attivo
il motore ricontrolla le sorgenti MIDI ogni secondo, rilascia le note di una sorgente
scomparsa e ricollega gli ingressi compatibili con il filtro scelto. L'upgrade
è bloccato mentre suonano i groove o risultano note/sustain della tastiera attivi.

## Verifica e pacchetti

Il workflow macOS verifica entrambe le edizioni. La build normale rimane standard
in `dist`; la build con `DISABLETON_EDITION=x` produce `dist-x/Disableton.app` e
`dist-x/Disableton.zip`. Il nome del bundle e dell'archivio rimane identico.
Gli artifact GitHub servono alle verifiche; l'installazione concordata usa le release
ufficiali attraverso l'aggiornamento integrato di Disableton.

```sh
swift test
scripts/build-app.sh
DISABLETON_EDITION=x VERSION=1.0.0 scripts/build-app.sh
dist/disableton routing-selftest
dist/disableton upgrade-selftest --standard dist/Disableton.zip --x dist-x/Disableton.zip
```

`routing-selftest` usa vere porte CoreMIDI virtuali e messaggi attesi espliciti.
`upgrade-selftest` estrae i pacchetti, verifica metadati e firma locale, prova la
sostituzione su copie temporanee e controlla che i dati di prova restino identici.
Nessuno dei due richiede o modifica una Korg, REAPER o un'app installata dall'utente.

Sull'app installata resta la prova fisica: messaggi reali del CC scelto, Hold/Instant,
suono dei due/tre strumenti in REAPER, sustain durante i cambi e volumi assegnati.
La firma è quella locale ad hoc già usata dal progetto; non è una notarizzazione Apple.
