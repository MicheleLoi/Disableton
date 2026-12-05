# Disableton X — piano e stato del lavoro

> Documento storico del checkpoint iniziale. Il 5 dicembre 2026 Michele ha poi
> autorizzato l'implementazione, confermato Hold/Instant e l'effetto del cambio strumento sulla
> sola zona inferiore, e richiesto i volumi degli strumenti con Impara in Comandi.
> Stato e funzionamento attuali: [DISABLETON-X.md](DISABLETON-X.md).
> Pubblicazione, merge e installazione reale restano passaggi successivi.

Data: 5 dicembre 2026. **Lavoro interrotto su richiesta dell'utente. Non riprendere
l'implementazione senza presentare il piano concreto e ricevere approvazione.**

## Repository e punto di partenza

- Repository: https://github.com/MicheleLoi/Disableton
- Ramo di lavoro: `feature/disableton-x-midi-routing`.
- Base: `955df3a2b41ca448442f60945e8187be93f36fed`, dal ramo predefinito
  `ccr-900483bd-tiua7z`.
- Il vecchio ramo `splitter` contiene un piano per distribuire eventi dei groove su più
  canali. Non implementa l'instradamento della tastiera richiesto qui ed è arretrato rispetto
  alla base scelta. Non usarlo come base senza una ragione concordata.
- Il checkout locale è stato ricostruito tramite il connettore GitHub perché `git clone`
  non riusciva a risolvere github.com. Il commit base e il tree sono stati verificati con
  gli hash originali. La cronologia locale è shallow.

## Regola di collaborazione

L'utente consente proposte e spiegazioni, ma vuole approvare le proposte **prima** che
vengano implementate. Non trasformare una spiegazione, una domanda o un suggerimento in
autorizzazione a modificare il software. Spiegare in italiano, in modo concreto. La richiesta
finale è di fermarsi, documentare, conservare con un commit il lavoro fatto e preparare un
prompt per Codex. Questo handoff non autorizza a riprendere autonomamente lo sviluppo.

## Obiettivo

Usare la Korg (il repository documenta una Krome) sia per comandare Disableton sia per suonare
pianoforti e synth in REAPER. Disableton X deve filtrare le note destinate ai comandi e
inoltrare le altre su canali MIDI selezionabili. Gli strumenti sono scelti configurando in
REAPER tracce con ingressi MIDI distinti per canale.

## Requisiti definiti dall'utente

| Aspetto | Requisito |
| --- | --- |
| Nome | Disableton X. |
| Installazione | X sostituisce Disableton. Nessuna seconda app, nessun uso affiancato richiesto. |
| Compatibilità | Conservare identificativo dell'app, porta MIDI e libreria esistenti. |
| Confine comandi | Note sotto C3 riservate ai comandi per impostazione iniziale; confine spostabile. Nella convenzione del repo C3 = nota MIDI 48. |
| Zona suonabile | Un semplice menu sul software per scegliere il canale MIDI 1–16. Prima zona inizialmente sul canale 1. |
| Secondo split | Inizialmente disattivato. Un pulsante lo attiva e permette di impostarlo. Punto iniziale C5 = nota MIDI 72; zona alta inizialmente sul canale 2. |
| Due strumenti | Con il secondo split attivo, le due zone suonabili hanno canali indipendenti, selezionabili dal software. |
| CC | CC selezionabile in Disableton; Impara CC associa un pulsante on/off a un canale preciso. Esempio desiderato: SW1 della Korg per passare dal canale 1 al 2. |
| Modalità | Hold predefinita, possibilità di passare a Instant. Vedere l'ambiguità ancora aperta sotto. |
| Program Change | L'utente non lo usa più perché inaffidabile. Non basare su Program Change la nuova selezione strumenti. Non è stato richiesto di cancellare tutte le vecchie associazioni. |

**Correzione fondamentale:** l'utente ha respinto la proposta di far scegliere i canali a una
manopola dividendo i valori CC 0–127 in intervalli di otto (0–7 → canale 1, ecc.). Non
implementare questa mappatura. La risposta iniziale che sembrava approvarla è stata superata
dalla successiva precisazione su menu, pulsanti on/off e SW1.

## Punto ancora da confermare

L'assistente ha proposto questa interpretazione, ma l'utente ha fermato la sessione **prima
di confermarla**:

- Hold: una pressione passa da 1 a 2 e rimane sul 2; una seconda pressione torna a 1.
- Instant: canale 2 mentre il pulsante è premuto; al rilascio torna a 1.

Non presentare questa interpretazione come già approvata. Chiedere una conferma breve e
comprensibile. Verificare anche quali messaggi SW1 invia realmente (stato alto/basso, modalità
momentanea o latched sulla tastiera), senza assumere che ogni configurazione produca un
messaggio distinto al rilascio fisico. Concordare come mostrare nel menu il canale di partenza
e quello richiamato dal pulsante. Non aggiungere modalità o gestioni di preset non richieste.

## Upgrade approvato

L'utente ha approvato questo flusso:

1. Disableton esistente mostra **Upgrade to Disableton X** quando X è disponibile.
2. Il clic apre una conferma: sostituzione e riavvio, conservando groove, impostazioni e
   nome della porta MIDI.
3. Dopo conferma, il programma scarica e verifica X e installa a riproduzione ferma.
4. L'app installata diventa Disableton X, senza una seconda installazione.

È stato spiegato e approvato che Disableton esistente deve prima ricevere un normale
aggiornamento che aggiunga il pulsante. **Nessun aggiornamento o release è stato pubblicato.**
La pubblicazione e l'installazione richiedono un successivo accordo, non sono autorizzate da
questo handoff. Dettagli tecnici preliminari: [UPGRADE-X.md](UPGRADE-X.md).

## Codice effettivamente scritto

Solo preparazione dell'upgrade, ancora WIP:

| File | Modifica |
| --- | --- |
| `Sources/GrooveCore/Support.swift` | Aggiunge AppEdition standard/x; riconosce X dal titolo della release; confronto di versione senza ritorno automatico da X a standard; verifica identificativo/versione/edizione del bundle; esclude draft e prerelease. |
| `Sources/DisabletonApp/Updater.swift` | Legge l'edizione dal bundle, produce l'etichetta Upgrade to Disableton X, applica i controlli sopra e riusa l'installer esistente. |
| `Sources/DisabletonApp/AppModel+Support.swift` | Testi di conferma dell'upgrade e blocco di nuove richieste di controllo mentre la conferma è aperta. |
| `Sources/DisabletonApp/ContentView.swift` | Nome visualizzato dipendente dall'edizione e dialogo di conferma aggiornato. |
| `Sources/DisabletonApp/DisabletonApp.swift` | Titolo finestra e avviso di chiusura dipendenti dall'edizione. |
| `Sources/DisabletonApp/ReportView.swift` | Pulsante nella barra e in Assistenza; testi relativi alla versione corrente. |
| `scripts/build-app.sh` | Accetta DISABLETON_EDITION=standard oppure x; scrive nome visualizzato e metadato di edizione. Il default è ancora standard. |
| `Tests/GrooveCoreTests/SupportTests.swift` | Tre test aggiunti per edizioni, disponibilità degli aggiornamenti, metadati e esclusione draft/prerelease. |
| `docs/UPGRADE-X.md` | Sequenza prevista per distribuire il supporto all'upgrade e poi X. |

Identificativo invariato: `app.disableton.Disableton`. Bundle e archivio invariati:
`Disableton.app`, `Disableton.zip`. Porta MIDI invariata: `Disableton`. Libreria invariata:
`~/Library/Application Support/Disableton`.

**Non è stato scritto alcun router MIDI, split, menu canale, Learn CC per strumenti, gestione
SW1 o modalità Hold/Instant. Nessuna modifica al motore dei groove o alle associazioni MIDI
esistenti. Nessuna modifica alla configurazione REAPER/Korg dell'utente.**

Il codice dell'updater non costituisce un'implementazione completa e validata dell'upgrade:
la convenzione dei titoli release e i metadati vanno verificati insieme al pacchetto prodotto.
La firma verificata è quella locale già prevista dall'installer; non è stata aggiunta una
firma Developer ID o notarizzazione. Il workflow esistente non è stato modificato: produce
ancora versioni 0.1.<build> e titoli Disableton, e pubblica soltanto dal ramo predefinito.
Un build normale o `swift run` non diventa automaticamente X. Prima di distribuire X servono
versione maggiore, metadato x e titolo coerente, oltre alla verifica dei testi rimasti.

## Verifiche svolte e limiti

- `git diff --check`: superato prima della scrittura di questo handoff.
- Swift disponibile: Apple Swift 6.2.3, target arm64-apple-macosx15.0.
- Comando provato:

```sh
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache" \
CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache" \
swift test --disable-sandbox --scratch-path .build \
  --cache-path .build/cache --config-path .build/config --security-path .build/security
```

- GrooveCore è stato compilato durante il tentativo; la suite si è fermata con
  `error: no such module 'XCTest'`. **I test non sono passati e non risultano eseguiti.**
- Nessuna compilazione completa dell'app, verifica visiva, installazione, upgrade reale o
  prova con Korg/REAPER è stata completata. Non dichiarare pronto il software.

## Piano proposto per proseguire, dopo approvazione

1. Leggere questo documento e il diff; spiegare all'utente lo stato. Confermare la semantica
   Hold/Instant e presentare un'interfaccia semplice con menu canale e Impara CC. Attendere
   approvazione prima di ulteriori modifiche.
2. Implementare una logica di instradamento testabile in GrooveCore, integrata nell'ingresso
   di LiveHost. Separare note di comando e note suonabili usando i confini concordati.
   Non riprogettare il motore dei groove per introdurre questa funzione.
3. Aggiungere impostazioni persistenti compatibili con le librerie già salvate, menu canali,
   CC manuale/Learn e pulsante per attivare/configurare il secondo split.
4. Gestire in modo esplicito note tenute, Note On a velocity zero, sustain, pitch bend,
   pressioni/rilasci CC e Panic. Non mandare Note Off al nuovo strumento quando il Note On
   era stato mandato al precedente. Evitare che messaggi di comando arrivino ai synth.
   La tastiera suonabile deve funzionare anche con batteria ferma, senza quantizzazione.
   Concordare eventuali comportamenti aggiuntivi visibili all'utente prima di implementarli.
5. Testare confini C3/C5 e confini spostati, secondo split disattivato/attivo, selezione CC
   a pulsante, ripetizioni dei valori CC senza doppi toggle, note tenute durante cambio
   canale/split, sustain al cambio, conflitti tra CC di comando e CC strumenti, Panic e
   riconnessione. Verificare che i groove mantengano il proprio canale.
6. Completare e testare il packaging e l'upgrade con bundle di prova, senza sostituire l'app
   reale dell'utente. Usare un ambiente Xcode completo per XCTest. Provare infine con la
   Korg e REAPER insieme all'utente.
7. Presentare risultati e limiti; ottenere approvazione prima di merge, pubblicazione o
   installazione. Il push su questo ramo non è una release del prodotto.

## Accesso da Codex online

Una nuova attività Codex online non eredita automaticamente questa chat o il suo filesystem.
Occorre aprire il ramo GitHub che contiene il checkpoint, oppure ricevere esplicitamente i
file/una patch. Un commit soltanto locale non è sufficiente. Il prompt da incollare è in
[CODEX-PROMPT.md](CODEX-PROMPT.md).
