# Aggiornamento a Disableton X

**Stato: distribuzione autorizzata da Michele il 5 dicembre 2026 attraverso
l'aggiornamento integrato, senza installare pacchetti di prova.** Si pubblica prima
Disableton standard con il supporto all'upgrade. Dopo la conferma che Michele ha
installato questo aggiornamento, si pubblica X e si completa il passaggio dall'app.
Per requisiti aggiornati e prova finale leggere [DISABLETON-X.md](DISABLETON-X.md).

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
   Il risultato è in `dist-x`; la build standard resta in `dist`. Il workflow di
   verifica produce entrambe, ma il suo passo di pubblicazione esistente continua
   a riferirsi soltanto a `dist` e a una release standard. Pubblicare X richiede
   quindi il passaggio di distribuzione concordato, non basta fare un push.
3. La versione standard aggiornata mostra **Upgrade to Disableton X** nella barra in alto
   e in Impostazioni → Assistenza. Il pulsante apre una conferma che spiega la sostituzione,
   il riavvio e la conservazione dei dati. Non installa durante la riproduzione.
4. L'updater verifica versione, identificativo, edizione e firma locale del bundle, lo
   sostituisce nel percorso corrente e lo riapre. Non crea una seconda applicazione.

Una build X accetta successivi aggiornamenti X con versione maggiore; non propone di tornare
alla versione standard. Le release draft e prerelease non sono offerte dall'updater.
L'archivio e il nome della porta restano intenzionalmente `Disableton` per compatibilità.

La validazione del pacchetto e lo script di sostituzione sono condivisi fra l'updater
e `upgrade-selftest`. La nuova app viene prima copiata in una cartella temporanea
sullo stesso volume dell'installazione; solo dopo si sostituisce la vecchia con
una rinomina. Un errore di copia conserva la vecchia app e un errore di rinomina
ne ripristina il backup. La cartella della libreria non viene toccata.

Il workflow pubblica soltanto la versione standard dal ramo principale. X verrà
pubblicata separatamente dopo la conferma dell'installazione dell'aggiornamento
standard, per rispettare l'ordine concordato. Il collaudo con Korg e REAPER avverrà
sull'app installata attraverso questo percorso.
