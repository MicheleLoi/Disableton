#if canImport(SwiftUI) && os(macOS)
import GrooveCore
import MIDIHost
import SwiftUI

/// Impostazioni (dall'ingranaggio): workstation, clock, suono della batteria, libreria.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRestart = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Impostazioni").font(.title2.bold())
                Spacer()
                Button("Fine") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        kromeSection
                        if Updater.currentEdition == .x {
                            Divider()
                            KeyboardSettingsView().id("keyboardRouting")
                        }
                        Divider()
                        clockSection
                        Divider()
                        soundSection
                        Divider()
                        librarySection
                        Divider()
                        SupportSection()
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onAppear {
                    let env = ProcessInfo.processInfo.environment
                    if env["DISABLETON_AUTOMATION"] == "1", let anchor = env["DISABLETON_CAPTURE_ANCHOR"] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            proxy.scrollTo(anchor, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    // MARK: workstation

    private var kromeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Workstation").font(.headline)
            HStack {
                Picker("Ingresso MIDI", selection: inputFilter) {
                    Text("Tutte le sorgenti").tag(String?.none)
                    ForEach(choices(model.availableInputs, saved: model.library.performance.inputFilter), id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                .frame(maxWidth: 420)
                Button("Aggiorna elenco") { model.refreshPorts() }
            }
            Text(model.connectedInputs.isEmpty ? "Nessuna sorgente collegata."
                 : "Collegate: " + model.connectedInputs.joined(separator: ", "))
                .font(.caption).foregroundColor(.secondary)
            Text("Sulla workstation imposta il MIDI Clock su Internal (sul Krome: GLOBAL → P1: MIDI → MIDI Clock).")
                .font(.caption).foregroundColor(.secondary)
        }
    }

    // MARK: Clock

    private var clockSection: some View {
        let internalRunning = model.snapshot?.internalClock == true
        return VStack(alignment: .leading, spacing: 10) {
            Text("Clock").font(.headline)
            Text(internalRunning ? "In uso: clock interno (prova senza workstation)." : "In uso: clock dalla workstation (esecuzione normale).")
            HStack(spacing: 12) {
                Text("Prova senza workstation")
                Stepper(value: $model.library.performance.internalBPM, in: 40...240, step: 1) {
                    Text("\(Int(model.library.performance.internalBPM)) BPM").monospacedDigit()
                }
                .frame(width: 150)
                Button {
                    model.startInternalClock()
                } label: {
                    Label("Avvia", systemImage: "play.fill")
                }
                .disabled(internalRunning || model.isKromePlaying || model.selectedSongIndex == nil)
                Button {
                    model.stopInternalClock()
                } label: {
                    Label("Ferma", systemImage: "stop.fill")
                }
                .disabled(!internalRunning)
            }
            Text("Suona il brano selezionato in scaletta come se la workstation avesse premuto Start (si avvia anche con ▶ nella barra in alto o ⌘R). I comandi dalla workstation (note, pedale, Program Change) continuano a funzionare; il suo clock viene ignorato finché premi Ferma o Stop (F2).")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Suono

    private var soundSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Suono della batteria").font(.headline)
            Picker("Destinazione", selection: $model.library.performance.soundOutput) {
                Text("Porta virtuale “\(LiveHost.virtualPortName)” (strumenti software e DAW)").tag(SoundOutput.virtualPort)
                Text("Sintetizzatore integrato di macOS (suoni di prova)").tag(SoundOutput.builtInSynth)
                Text("Strumento MIDI collegato (workstation o altro synth)").tag(SoundOutput.midiDestination)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if model.library.performance.soundOutput == .midiDestination {
                Picker("Destinazione MIDI", selection: destinationFilter) {
                    Text("Nessuna").tag(String?.none)
                    ForEach(choices(model.availableDestinations, saved: model.library.performance.destinationFilter), id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                .frame(maxWidth: 420)
                Text("Lo strumento deve suonare la batteria sul canale scelto qui sotto (es. sulla workstation una traccia con un kit di batteria).")
                    .font(.caption).foregroundColor(.secondary)
                Label("Attenzione: con questa uscita il pedale damper collegato alla workstation (o a un altro strumento) può smettere di agire sui suoni dello strumento stesso. Se succede, usa la porta virtuale «\(LiveHost.virtualPortName)».", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.library.performance.soundOutput == .virtualPort {
                Text("Nello strumento software o nella DAW scegli come ingresso MIDI “\(LiveHost.virtualPortName)”.")
                    .font(.caption).foregroundColor(.secondary)
                HStack {
                    Button("Collegare una DAW (esempio: REAPER)…") { model.openDAWHelp() }
                    Button("Element: strumenti plugin senza DAW…") { model.openElementHelp() }
                }
            }
            Text("Uscita attuale: " + (model.snapshot?.outputDescription ?? "–"))
                .font(.caption).foregroundColor(.secondary)

            HStack(spacing: 12) {
                Text("Intensità dal vivo")
                Slider(value: Binding(
                    get: { log2((model.snapshot?.intensity ?? 1) / 0.5) / 2 },
                    set: { model.setLiveIntensity(0.5 * pow(4, $0)) }), in: 0...1)
                    .frame(width: 220)
                Text("\(Int(((model.snapshot?.intensity ?? 1) * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 50, alignment: .leading)
                Button("100%") { model.setLiveIntensity(1) }
            }
            Text("Moltiplica la forza di tutti i colpi mentre suona (50–200%). Per comandarla da una manopola della workstation: Comandi → Aggiungi comando → «Intensità della batteria», poi gira la manopola. Manopola al centro = 100%.")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 24) {
                Stepper(value: $model.library.outputChannel, in: 1...16) {
                    Text("Canale MIDI \(model.library.outputChannel)")
                }
                .frame(width: 190)
                HStack {
                    Text("Anticipo batteria")
                    Slider(value: $model.library.performance.latencyMs, in: 0...40, step: 0.5)
                        .frame(width: 180)
                    Text(String(format: "%.1f ms", model.library.performance.latencyMs)).monospacedDigit()
                }
            }
            Text("Se la batteria arriva in ritardo rispetto ai suoni della workstation, aumenta l'anticipo.")
                .font(.caption).foregroundColor(.secondary)
        }
    }

    // MARK: Libreria

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Libreria").font(.headline)
            Text(model.libraryFolder.path).font(.callout).textSelection(.enabled)
            HStack {
                Button("Mostra nel Finder") { model.showLibraryInFinder() }
                Button("Riavvia motore MIDI…") { confirmRestart = true }
                    .confirmationDialog("Riavviare il motore MIDI?", isPresented: $confirmRestart) {
                        Button("Riavvia", role: .destructive) { model.startEngine() }
                    } message: {
                        Text(model.isPlaying ? "Sta suonando: la riproduzione si interromperà." : "Le porte MIDI verranno ricollegate.")
                    }
            }
            Text(engineLine).font(.caption).foregroundColor(.secondary)
        }
    }

    private var engineLine: String {
        guard model.engineRunning, let snap = model.snapshot else { return "Motore MIDI non attivo" }
        return "Motore MIDI attivo · priorità tempo reale " + (snap.realtimePriority ? "ottenuta" : "NON ottenuta")
    }

    // MARK: Aiuti

    private func choices(_ names: [String], saved: String?) -> [String] {
        var list = names
        if let saved, !saved.isEmpty, !list.contains(saved) { list.append(saved) }
        return list
    }

    private var inputFilter: Binding<String?> {
        Binding(get: { model.library.performance.inputFilter },
                set: { model.library.performance.inputFilter = $0 })
    }

    private var destinationFilter: Binding<String?> {
        Binding(get: { model.library.performance.destinationFilter },
                set: { model.library.performance.destinationFilter = $0 })
    }
}
#endif
