# Aggiornamento a Disableton X

**Stato: preparazione WIP, non pubblicata né verificata con un'installazione reale.**
Per requisiti aggiornati, limiti e lavoro ancora da fare, leggere
[HANDOFF-DISABLETON-X.md](HANDOFF-DISABLETON-X.md).

Disableton X sostituisce Disableton. Mantiene `app.disableton.Disableton`, la porta MIDI
`Disableton`, l'archivio `Disableton.zip` e il bundle `Disableton.app`. Il nome mostrato
dall'app e da macOS è «Disableton X» quando `DisabletonEdition` vale `x`.

La libreria resta in `~/Library/Application Support/Disableton`: installare o sostituire
il bundle non sposta né cancella groove, brani, comandi o impostazioni. Anche gli ingressi
MIDI già configurati in REAPER restano gli stessi.

## Ordine di distribuzione

1. Pubblicare prima un aggiornamento standard con il supporto all'upgrade (il commit
   preparatorio di questo ramo). Questo passaggio aggiunge il riconoscimento delle release X.
   L'app attualmente installata deve ricevere quell'aggiornamento prima di poter mostrare
   il nuovo pulsante.
2. Quando X è pronto, pubblicare una release stabile con titolo `Disableton X <versione>`,
   tag numerico `v<versione>` e asset `Disableton.zip`. La versione deve superare quella
   dell'aggiornamento standard. Compilare il pacchetto con `DISABLETON_EDITION=x`.
3. La versione standard aggiornata mostra **Upgrade to Disableton X** nella barra in alto
   e in Impostazioni → Assistenza. Il pulsante apre una conferma che spiega la sostituzione,
   il riavvio e la conservazione dei dati. Non installa durante la riproduzione.
4. L'updater verifica versione, identificativo, edizione e firma locale del bundle, lo
   sostituisce nel percorso corrente e lo riapre. Non crea una seconda applicazione.

Una build X accetta successivi aggiornamenti X con versione maggiore; non propone di tornare
alla versione standard. Le release draft e prerelease non sono offerte dall'updater.
L'archivio e il nome della porta restano intenzionalmente `Disableton` per compatibilità.

Questo ramo non pubblica release automaticamente. La pubblicazione delle due fasi è
un passaggio successivo alla verifica del codice e all'approvazione della distribuzione.
