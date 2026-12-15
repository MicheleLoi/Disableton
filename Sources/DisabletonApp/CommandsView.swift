#if canImport(SwiftUI) && os(macOS)
import GrooveCore
import SwiftUI

/// Comandi: la zona di controllo della workstation disegnata come tastiera (C1–B2, canale 16),
/// gli altri controlli (SW1, SW2, pedale, Program Change) e il MIDI Learn.
struct CommandsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Tasti della workstation · predefiniti sul canale 16 · imparati con il pallino").font(.headline)
                            Spacer()
                            Text("Clic su un tasto per vederlo o cambiarlo").font(.caption).foregroundColor(.secondary)
                        }
                        Text("I tasti predefiniti (loop su C1–B1, comandi su C2–B2) rispondono al canale 16: in SEQ seleziona con Track Select una traccia sul canale 16 (es. Track16). Per tutto il resto usa Impara.")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if Updater.currentEdition == .x {
                            Text("Comandi sotto \(NoteName.korg(UInt8(model.library.performance.keyboardRouting.commandBoundary))); da quella nota in su si suonano gli strumenti. Cambia il confine in Impostazioni.")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        KromeKeyboard()
                            .frame(height: 230)
                        KeyLegend()
                        Divider()
                        OtherControls()
                        if Updater.currentEdition == .x {
                            Divider()
                            InstrumentVolumeControls().id("instrumentVolumes")
                        }
                    }
                    .padding(20)
                }
                .onAppear {
                    let env = ProcessInfo.processInfo.environment
                    if env["DISABLETON_AUTOMATION"] == "1", env["DISABLETON_CAPTURE_ANCHOR"] == "instrumentVolumes" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            proxy.scrollTo("instrumentVolumes", anchor: .bottom)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            KeyInspector()
                .frame(width: 300)
                .padding(.vertical, 20)
                .padding(.trailing, 20)
        }
    }
}

enum KeyState {
    case playing, pending, slot, emptySlot, command, panic, unassigned
}

struct KromeKeyboard: View {
    @EnvironmentObject var model: AppModel

    /// C1–B2 (comandi e loop predefiniti), allargata a ottave intere per includere i tasti imparati.
    private var notes: [Int] {
        let learned = model.learnedNoteBindings().keys
        let low = min(24, (learned.min() ?? 24) / 12 * 12)
        let high = max(47, (learned.max() ?? 47) / 12 * 12 + 11)
        return Array(low...min(127, high))
    }

    var body: some View {
        GeometryReader { geo in
            let notes = self.notes
            let whites = notes.filter { !KromeKeyboard.isBlack($0) }
            let whiteWidth = geo.size.width / CGFloat(whites.count)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whites, id: \.self) { note in
                        KeyButton(note: note, black: false)
                            .frame(width: whiteWidth, height: geo.size.height)
                    }
                }
                ForEach(notes.filter { KromeKeyboard.isBlack($0) }, id: \.self) { note in
                    let whitesBefore = whites.filter { $0 < note }.count
                    KeyButton(note: note, black: true)
                        .frame(width: whiteWidth * 0.64, height: geo.size.height * 0.6)
                        .offset(x: whiteWidth * CGFloat(whitesBefore) - whiteWidth * 0.32)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.6)))
    }

    static func isBlack(_ note: Int) -> Bool {
        [1, 3, 6, 8, 10].contains(note % 12)
    }
}

struct KeyButton: View {
    @EnvironmentObject var model: AppModel
    let note: Int
    let black: Bool

    var body: some View {
        let learned = model.learnedNoteBindings()[note]
        let playable = Updater.currentEdition == .x && note >= model.library.performance.keyboardRouting.commandBoundary
        let action = playable ? nil : (learned?.action ?? model.action(forNote: note))
        let state = keyState(action)
        let selected = model.selectedKey == note
        Button {
            model.selectedKey = note
        } label: {
            VStack(spacing: 2) {
                if learned != nil {
                    Circle().fill(Color.orange).frame(width: 8, height: 8).padding(.top, 6)
                }
                Spacer()
                Text(playable ? "SUONA" : shortLabel(action))
                    .font(.system(size: black ? 11 : 13, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(NoteName.korg(UInt8(note)))
                    .font(.system(size: 9))
                    .opacity(0.8)
            }
            .padding(.bottom, 8)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundColor(textColor(state))
            .background(fill(state))
            .overlay(
                Rectangle().stroke(selected ? Color.accentColor : Color.gray.opacity(0.5), lineWidth: selected ? 3 : 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(NoteName.korg(UInt8(note))), nota \(note): \(playable ? "strumento" : (action?.label ?? "nessuna azione"))"
                            + (learned.map { ", imparato sul canale \($0.channel)" } ?? ""))
    }

    private func keyState(_ action: ControlAction?) -> KeyState {
        guard let action else { return .unassigned }
        switch action {
        case let .triggerSlot(i):
            let status = model.snapshot?.status
            if status?.playingSlot == i { return .playing }
            if status?.pendingSlot == i { return .pending }
            let current = status?.songIndex ?? model.selectedSongIndex
            if let s = current, model.library.songs.indices.contains(s), model.library.songs[s].slots.indices.contains(i) {
                return .slot
            }
            return .emptySlot
        case .panic:
            return .panic
        default:
            return .command
        }
    }

    private func fill(_ state: KeyState) -> Color {
        switch state {
        case .playing: return Color(red: 0.08, green: 0.5, blue: 0.24)
        case .pending: return Color(red: 0.99, green: 0.92, blue: 0.84)
        case .slot: return black ? Color(red: 0.12, green: 0.23, blue: 0.54) : Color(red: 0.89, green: 0.92, blue: 0.99)
        case .emptySlot: return black ? Color(white: 0.2) : Color(white: 0.96)
        case .command: return black ? Color(red: 0.3, green: 0.11, blue: 0.58) : Color(red: 0.9, green: 0.88, blue: 0.97)
        case .panic: return Color(red: 0.99, green: 0.89, blue: 0.89)
        case .unassigned: return black ? Color(white: 0.11) : .white
        }
    }

    private func textColor(_ state: KeyState) -> Color {
        switch state {
        case .playing: return .white
        case .pending, .panic: return Color(red: 0.35, green: 0.15, blue: 0.05)
        case .emptySlot: return black ? Color(white: 0.75) : Color(white: 0.45)
        case .slot, .command: return black ? .white : Color(white: 0.1)
        case .unassigned: return black ? Color(white: 0.6) : Color(white: 0.4)
        }
    }

    private func shortLabel(_ action: ControlAction?) -> String {
        guard let action else { return "" }
        switch action {
        case let .triggerSlot(i): return "\(i + 1)"
        case .fill: return "FILL"
        case .ending: return "FINALE"
        case .nextSlot: return "GR▶"
        case .previousSlot: return "◀GR"
        case .nextSong: return "B▶"
        case .previousSong: return "◀B"
        case .stopAtBarEnd: return "PAUSA"
        case .stopNow: return "STOP"
        case .panic: return "PANIC"
        case .reaperDivaPanic: return "R2"
        case .reaperPanicAll: return "F3"
        case .start: return "AVVIA"
        case .intensity: return "INT"
        case .instrumentIntensity: return "VOL"
        case let .selectSong(i): return "B\(i + 1)"
        case .selectSongFromProgram: return "PC"
        }
    }
}

struct KeyLegend: View {
    var body: some View {
        HStack(spacing: 16) {
            item(Color(red: 0.08, green: 0.5, blue: 0.24), "suona ora")
            item(Color(red: 0.99, green: 0.92, blue: 0.84), "in coda")
            item(Color(red: 0.89, green: 0.92, blue: 0.99), "groove del brano")
            item(Color(red: 0.9, green: 0.88, blue: 0.97), "comando")
            item(Color(white: 0.96), "slot vuoto in questo brano")
            HStack(spacing: 6) {
                Circle().fill(Color.orange).frame(width: 8, height: 8)
                Text("tasto imparato")
            }
        }
        .font(.caption)
    }

    private func item(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.gray.opacity(0.6)))
            Text(text)
        }
    }
}

/// SW1, SW2, pedale, Program Change e ogni comando che non è una nota sul canale 16.
struct OtherControls: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmReset = false

    var body: some View {
        let entries = model.library.controlMap.bindings.enumerated().filter { _, b in
            !(b.kind == .note && b.channel == 16)
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Altri controlli").font(.headline)
                Spacer()
                Menu {
                    if Updater.currentEdition == .x {
                        ForEach(model.instrumentChannels, id: \.self) { channel in
                            let action = ControlAction.instrumentIntensity(channel)
                            Button(action.label) { model.learnNew(action: action) }
                        }
                        Divider()
                        Button("Cambio strumento (Impara CC)") { model.learnInstrumentChannel() }
                        Divider()
                    }
                    ForEach(ControlAction.menuChoices, id: \.self) { action in
                        Button(action.label) { model.learnNew(action: action) }
                    }
                } label: {
                    Label("Aggiungi comando", systemImage: "plus")
                }
                .frame(width: 190)
                Button("Ripristina predefiniti…") { confirmReset = true }
                    .confirmationDialog("Ripristinare i comandi predefiniti?", isPresented: $confirmReset) {
                        Button("Ripristina", role: .destructive) { model.resetBindings() }
                    } message: {
                        Text("Le associazioni imparate (tasti, SW1, SW2, pedale…) verranno sostituite da quelle predefinite. Si può annullare con ⌘Z.")
                    }
            }
            if case let .new(action)? = model.learningTarget {
                HStack {
                    Image(systemName: "dot.radiowaves.left.and.right")
                    Text("Premi sulla workstation il controllo per \"\(action.label)\"…")
                    Spacer()
                    Button("Annulla") { model.cancelLearn() }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.2)))
            }
            if model.learningTarget == .instrumentChannel {
                HStack {
                    Text("Impara CC: premi il controllo da assegnare al cambio strumento…")
                    Button("Annulla") { model.cancelLearn() }
                }.foregroundColor(.orange)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(entries, id: \.offset) { index, binding in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(binding.triggerLabel).font(.caption).foregroundColor(.secondary)
                        Text(binding.action.label).font(.headline)
                        HStack {
                            if model.learningTarget == .existing(index) {
                                Text("Premi il controllo…").font(.caption).foregroundColor(.orange)
                                Button("Annulla") { model.cancelLearn() }
                            } else {
                                Button("Impara") { model.learn(bindingAt: index) }
                                    .disabled(model.learningTarget != nil)
                            }
                            Spacer()
                            Button(role: .destructive) { model.removeBinding(at: index) } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .disabled(model.learningTarget != nil)
                            .help("Elimina il comando (⌘Z per annullare)")
                            .accessibilityLabel("Elimina comando")
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).stroke(Color.gray.opacity(0.35)))
                }
            }
            Text("«Brano dal Program Change»: cambiando Combi o programma sulla workstation, Disableton passa al brano con lo stesso numero (001 → brano 1). Per insegnargli il canale della workstation premi Impara e poi cambia Combi.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("SW1, SW2 e il pedale non hanno comandi predefiniti. Per usarli con Disableton impostali sulla workstation in modo che mandino un controller, poi usa \"Aggiungi comando\" o \"Impara\".")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

/// Dettagli del tasto selezionato.
struct KeyInspector: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let note = model.selectedKey ?? 24
        let action = model.action(forNote: note)
        let learned = model.learnedNoteBindings()[note]
        VStack(alignment: .leading, spacing: 12) {
            Text("Tasto selezionato").font(.caption).foregroundColor(.secondary)
            Text("\(NoteName.korg(UInt8(note))) · nota \(note)").font(.title2.weight(.bold))
            if let learned {
                Text("Imparato, canale \(learned.channel) → " + learned.action.label).foregroundColor(.orange)
            }
            Text("Canale 16 → " + (action?.label ?? "nessuna azione"))
            if Updater.currentEdition == .x, note >= model.library.performance.keyboardRouting.commandBoundary {
                Text("Questa nota è nella zona suonabile: l'eventuale comando salvato resta sospeso finché non sposti il confine sopra questa nota.")
                    .font(.caption).foregroundColor(.orange)
            }

            if case let .triggerSlot(i)? = action {
                let songIndex = model.snapshot?.status.songIndex ?? model.selectedSongIndex
                VStack(alignment: .leading, spacing: 4) {
                    Text("Nel brano corrente").font(.caption).foregroundColor(.secondary)
                    if let s = songIndex, model.library.songs.indices.contains(s), model.library.songs[s].slots.indices.contains(i) {
                        let slot = model.library.songs[s].slots[i]
                        Text(model.displayName(of: slot)).font(.headline)
                        Text(slot.mode.label + " · " + slot.quantize.label.lowercased()).font(.caption).foregroundColor(.secondary)
                    } else {
                        Text("Nessun groove in questa posizione").foregroundColor(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.08)))
            }

            Picker("Azione del tasto", selection: Binding<ControlAction?>(
                get: { model.action(forNote: note) },
                set: { model.setAction($0, forNote: note) })) {
                Text("Nessuna").tag(ControlAction?.none)
                ForEach(ControlAction.menuChoices, id: \.self) { a in
                    Text(a.label).tag(ControlAction?.some(a))
                }
            }

            if let action {
                Button {
                    model.tryAction(action)
                } label: {
                    Label("Prova: \(action.label)", systemImage: "play.circle")
                }
                .help("Esegue il comando come se arrivasse dalla workstation")
                if model.learningTarget == .new(action) {
                    Text("Premi un tasto o un controllo sulla workstation…").foregroundColor(.orange)
                    Button("Annulla") { model.cancelLearn() }
                } else {
                    Button("Impara: assegna \"\(action.label)\" al prossimo tasto premuto") {
                        model.learnNew(action: action)
                    }
                    .disabled(model.learningTarget != nil)
                }
            }

            Spacer()
            Text("Ultimo comando ricevuto: " + (model.snapshot?.lastCommand ?? "–"))
                .font(.caption)
                .foregroundColor(.secondary)
            Text("Ultimo messaggio non associato: " + (model.snapshot?.lastUnmapped ?? "–"))
                .font(.caption)
                .foregroundColor(.secondary)
                .help("Se premi un tasto della workstation e compare qui, il tasto non ha un comando (o è su un altro canale)")
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.35)))
    }
}
#endif
