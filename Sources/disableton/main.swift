import Foundation
import GrooveCore

let usage = """
Disableton — groove MIDI di batteria sincronizzati al clock di una workstation

Uso:
  disableton inspect <file.mid> [--bars N] [--meter 4/4] [--no-trim]
      Analizza un groove: lunghezza, note usate, battute vuote, anticipi.

  disableton ports
      Elenca le porte MIDI disponibili.

  disableton monitor [--input nome] [--show-clock]
      Mostra i messaggi in arrivo e misura tempo e stabilità del clock.

  disableton play --loop a.mid [--loop b.mid] [--fill f.mid] [--ending e.mid] [--meter 4/4]
  disableton play --library [--dir cartella] [--song N]
      Segue il clock della workstation e suona i groove sulla porta virtuale "Disableton".
      Opzioni: --input nome, --channel 10, --latency-ms 0, --lookahead-ms 2, --no-autostart,
               --sound virtual|synth|midi (--dest nome della destinazione MIDI)

  disableton selftest [--seconds 5] [--bpm 120]
      Verifica senza workstation: priorità tempo reale e puntualità del ciclo di generazione.

  disableton e2e [--bpm 120]
      Prova della catena completa con una workstation e uno strumento simulati (porte virtuali).

  disableton routing-selftest
      Prova split, Hold/Instant, volumi, sustain e riconnessione attraverso CoreMIDI.

  disableton upgrade-selftest --standard percorso/Disableton.app --x percorso/Disableton.app
      Verifica i pacchetti e la sostituzione su copie temporanee, senza installare l'app.

  disableton demo [--dir cartella] | demo --export cartella
      Aggiunge brani e groove dimostrativi alla libreria, oppure li scrive come file .mid.

  disableton library init|import|add-song|assign|show [--dir cartella]
      import <file.mid>... [--bars N] [--meter M] [--name X]
      add-song "Nome" [--meter 3/4]
      assign <n. brano> <nome groove> [--mode loop|fill|next|ending] [--quantize beat|bar|end]

Comandi predefiniti dalla workstation (canale 16, nomi Korg: 24 = C1, 36 = C2):
  Program Change n → brano n+1   note 24…35 (C1…B1) → slot 1…12
  36 avvia   37/39 groove precedente/successivo   38 fill   40 pausa a fine battuta
  41 stop   42/44 brano precedente/successivo   43 finale
  SW1, SW2 e pedale: nessun comando predefinito (si assegnano con Impara)
"""

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    print(usage)
    exit(0)
}
let rest = Array(arguments.dropFirst())

do {
    switch command {
    case "inspect": try runInspect(rest)
    case "library": try runLibrary(rest)
    case "ports": try runPorts()
    case "monitor": try runMonitor(rest)
    case "play": try runPlay(rest)
    case "selftest": try runSelfTest(rest)
    case "e2e": try runEndToEnd(rest)
    case "routing-selftest": try runKeyboardEndToEnd()
    case "upgrade-selftest": try runUpgradeTest(rest)
    case "demo": try runDemo(rest)
    case "help", "-h", "--help": print(usage)
    default:
        throw CLIError("comando sconosciuto: \(command)\n\n\(usage)")
    }
} catch {
    FileHandle.standardError.write("Errore: \(error)\n".data(using: .utf8)!)
    exit(1)
}
