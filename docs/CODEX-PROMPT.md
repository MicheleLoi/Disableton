# Prompt per Codex

> Prompt storico, precedente all'autorizzazione all'implementazione. Per lo stato
> attuale e le decisioni confermate leggere [DISABLETON-X.md](DISABLETON-X.md).

Copia il testo seguente in una nuova attività Codex con accesso al repository.

---

Apri il repository https://github.com/MicheleLoi/Disableton e il ramo
`feature/disableton-x-midi-routing`. Leggi prima `docs/HANDOFF-DISABLETON-X.md`,
`docs/UPGRADE-X.md` e il diff rispetto alla base
`955df3a2b41ca448442f60945e8187be93f36fed`.

**Non iniziare a modificare il codice.** Voglio prima una spiegazione breve in italiano
di ciò che esiste, ciò che manca e delle modifiche che proponi. Chiedi la mia approvazione
e attendila prima di implementare una proposta. La sessione precedente è stata interrotta
perché l'assistente prendeva decisioni senza chiedere. Non ripetere quel comportamento.

Voglio Disableton X come aggiornamento che sostituisce Disableton, non una seconda app.
Mantieni identificativo, porta MIDI e libreria esistenti. Il pulsante
“Upgrade to Disableton X” e il relativo flusso di conferma/sostituzione sono stati approvati;
esiste solo codice preliminare, non validato. Non pubblicare, unire o installare nulla senza
una mia successiva autorizzazione.

La funzione musicale richiesta è questa:

- Note sotto C3 (MIDI 48) per i comandi; confine spostabile.
- Le altre note vengono inviate ai synth/pianoforti in REAPER sul canale scelto in un
  **semplice menu Canale MIDI 1–16 sul software**.
- Secondo split opzionale, inizialmente disattivato. Un pulsante lo attiva e permette di
  impostarlo; punto iniziale C5 (MIDI 72), non C4. Le due zone hanno canali indipendenti,
  inizialmente 1 e 2.
- CC selezionabile manualmente nel software; Impara CC associa un pulsante on/off della
  Korg a un canale preciso. Voglio usare SW1 per passare dal canale 1 al 2.
- Hold è la modalità predefinita; deve essere possibile scegliere Instant.
- Non usare Program Change per questa funzione: non lo uso più perché inaffidabile.
- **Non implementare la selezione dei 16 canali con una manopola suddividendo i valori CC
  0–127 in intervalli. Ho corretto e respinto quella proposta.**

L'assistente precedente ha interpretato Hold come “premi per passare a 2, premi di nuovo
per tornare a 1” e Instant come “2 mentre premi, 1 quando rilasci”. Non ho ancora confermato
questa interpretazione: chiariscila brevemente con me e verifica i messaggi effettivi di SW1
prima di assumere come funziona il rilascio.

Non esiste ancora codice per router, split, menu canale, Learn CC strumenti o SW1. Sono
stati modificati soltanto updater, testi correlati, packaging edizione e test dell'upgrade.
Il build script resta standard per default. Il tentativo di `swift test` si è fermato perché
mancava XCTest nell'ambiente locale; non dichiarare i test superati né l'app pronta.

Per iniziare: riassumi lo stato, chiarisci Hold/Instant e proponi il minimo intervento
necessario. Aspetta il mio via libera prima di cambiare i file.
