#if canImport(SwiftUI) && os(macOS)
import AppKit
import GrooveCore
import SwiftUI
import UniformTypeIdentifiers

/// Preparazione: scaletta, groove del brano in ordine, libreria, dettagli dello slot.
struct PrepView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            SetlistColumn()
                .frame(minWidth: 190, idealWidth: 230, maxWidth: 250)
            Divider()
            VStack(spacing: 0) {
                SongSequence()
                    .frame(maxHeight: .infinity, alignment: .top)
                Divider()
                LibraryStrip()
                    .frame(height: 230)
            }
            .frame(minWidth: 400, maxWidth: .infinity)
            Divider()
            SlotInspector()
                .frame(minWidth: 230, idealWidth: 260, maxWidth: 280)
        }
    }
}

// MARK: - Scaletta

struct SetlistColumn: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Scaletta")
                .font(.headline)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

            if model.library.songs.isEmpty {
                Text("Nessun brano.")
                    .foregroundColor(.secondary)
                    .padding(14)
                Spacer()
            } else {
                List(selection: $model.selectedSongID) {
                    ForEach(Array(model.library.songs.enumerated()), id: \.element.id) { index, song in
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                                .frame(width: 24, alignment: .trailing)
                            Text(song.name).lineLimit(1)
                            Spacer()
                            if model.snapshot?.status.songIndex == index {
                                Image(systemName: "play.fill")
                                    .foregroundColor(.accentColor)
                                    .accessibilityLabel("Brano selezionato sulla workstation")
                            }
                            if song.timeSignature != .fourFour {
                                Text(song.timeSignature.description).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .tag(song.id)
                        .contextMenu {
                            Button("Elimina brano…") {
                                model.selectedSongID = song.id
                                model.confirmDeleteSong = true
                            }
                        }
                    }
                    .onMove { offsets, destination in
                        model.library.moveSongs(fromOffsets: offsets, toOffset: destination)
                    }
                }
            }
            Divider()
            HStack(spacing: 6) {
                Button { model.addSong() } label: { Image(systemName: "plus") }
                    .help("Nuovo brano")
                    .accessibilityLabel("Nuovo brano")
                Button { model.confirmDeleteSong = true } label: { Image(systemName: "minus") }
                    .disabled(model.selectedSongIndex == nil)
                    .help("Elimina il brano selezionato")
                    .accessibilityLabel("Elimina il brano selezionato")
                Spacer()
                Button { model.moveSelectedSong(by: -1) } label: { Image(systemName: "arrow.up") }
                    .disabled((model.selectedSongIndex ?? 0) == 0)
                    .help("Sposta su (il numero di Program Change cambia di conseguenza)")
                    .accessibilityLabel("Sposta il brano su")
                Button { model.moveSelectedSong(by: 1) } label: { Image(systemName: "arrow.down") }
                    .disabled(model.selectedSongIndex.map { $0 >= model.library.songs.count - 1 } ?? true)
                    .help("Sposta giù (il numero di Program Change cambia di conseguenza)")
                    .accessibilityLabel("Sposta il brano giù")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Text("Brano n = Program Change n−1 dalla workstation.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
        .confirmationDialog(deleteTitle, isPresented: $model.confirmDeleteSong) {
            Button("Elimina", role: .destructive) {
                if let id = model.selectedSongID { model.deleteSong(id) }
            }
        } message: {
            Text("I groove restano nella libreria. I brani successivi scalano di un numero (e di un Program Change). Si può annullare con ⌘Z.")
        }
    }

    private var deleteTitle: String {
        guard let i = model.selectedSongIndex else { return "Eliminare il brano?" }
        return "Eliminare il brano \(i + 1) «\(model.library.songs[i].name)»?"
    }
}

// MARK: - Groove del brano

struct SongSequence: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        if let songIndex = model.selectedSongIndex {
            let song = model.library.songs[songIndex]
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        TextField("Nome del brano", text: model.songBinding(song.id, \.name, fallback: ""))
                            .textFieldStyle(.roundedBorder)
                            .font(.title2.weight(.semibold))
                        Picker("Metro", selection: model.songBinding(song.id, \.timeSignature, fallback: .fourFour)) {
                            ForEach(TimeSignature.choices(including: song.timeSignature), id: \.self) { ts in
                                Text(ts.description).tag(ts)
                            }
                        }
                        .frame(width: 140)
                    }
                    if model.isPlaying, model.snapshot?.status.songIndex != songIndex, model.snapshot?.previewing != true {
                        HStack(spacing: 10) {
                            Text("Sta suonando un altro brano.").foregroundColor(.secondary)
                            Button("Passa a questo brano") { model.perform(.selectSong(songIndex)) }
                                .help("Cambia brano alla prossima battuta, come un Program Change dalla workstation")
                        }
                    }

                    Text("Groove del brano, in ordine").font(.caption.weight(.semibold)).foregroundColor(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], alignment: .leading, spacing: 10) {
                        ForEach(Array(song.slots.enumerated()), id: \.element.id) { index, slot in
                            SlotCard(songIndex: songIndex, index: index, slot: slot)
                        }
                        Text(song.slots.isEmpty ? "Trascina qui un groove dalla libreria (o usa ⊕)" : "Trascina qui un groove")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 96)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(dropTargeted ? Color.accentColor : Color.gray.opacity(0.5),
                                            style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            )
                    }
                    .onDrop(of: [UTType.plainText, UTType.text], isTargeted: $dropTargeted) { providers in
                        model.handleGrooveDrop(providers)
                    }
                }
                .padding(20)
            }
        } else {
            Text("Seleziona un brano nella scaletta, o creane uno con +")
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct SlotCard: View {
    @EnvironmentObject var model: AppModel
    let songIndex: Int
    let index: Int
    let slot: SlotRecord

    private var isCurrentSong: Bool { model.snapshot?.status.songIndex == songIndex }
    private var playing: Bool { isCurrentSong && model.snapshot?.status.playingSlot == index }
    private var pending: Bool { isCurrentSong && model.snapshot?.status.pendingSlot == index }
    private var armed: Bool { isCurrentSong && model.snapshot?.status.armedSlot == index }
    @State private var dropTargeted = false
    private var selected: Bool { model.selectedSlotID == slot.id }
    private var isAutoStart: Bool {
        model.library.songs.indices.contains(songIndex) && model.library.songs[songIndex].autoStartSlot == index
    }

    private var header: String {
        guard let note = defaultNoteLabel(forSlot: index) else { return "\(index + 1)" }
        return "\(index + 1) · \(note)"
    }

    private var detail: String {
        var text = symbol(slot.mode) + " " + slot.mode.label
        if let record = model.library.groove(id: slot.grooveID), let groove = model.groove(for: record) {
            text += String(format: " · %.0f batt.", groove.lengthBars.rounded(.up))
        }
        return text
    }

    private var fillColor: Color {
        if playing { return Color.green.opacity(0.25) }
        if pending { return Color.orange.opacity(0.25) }
        if armed { return Color.blue.opacity(0.18) }
        return Color.gray.opacity(0.1)
    }

    private var borderColor: Color {
        if dropTargeted { return Color.accentColor }
        if selected { return Color.accentColor }
        if playing { return Color.green }
        if pending { return Color.orange }
        return Color.clear
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Non un Button: su macOS un pulsante trattiene il clic e impedisce il trascinamento.
            cardContent
                .contentShape(Rectangle())
                .onTapGesture { model.selectedSlotID = slot.id }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { model.selectedSlotID = slot.id }
            Button { model.removeSlot(id: slot.id) } label: {
                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(6)
            .help("Togli dal brano (il groove resta nella libreria; ⌘Z per annullare)")
            .accessibilityLabel("Togli \(model.displayName(of: slot)) dal brano")
        }
        .onDrag {
            model.draggingSlotID = slot.id
            model.draggingGrooveID = nil
            return NSItemProvider(object: slot.id.uuidString as NSString)
        }
        .onDrop(of: [UTType.plainText, UTType.text], isTargeted: $dropTargeted) { _ in
            model.handleSlotDrop(onto: index)
        }
        .contextMenu {
            Button("Fai partire questo groove") { model.playSlot(index) }
            Button("Togli dal brano") { model.removeSlot(id: slot.id) }
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(header).font(.caption).foregroundColor(.secondary)
                Spacer()
                if isAutoStart { autoStartBadge }
                Color.clear.frame(width: 18, height: 1)
            }
            Text(model.displayName(of: slot))
                .font(.headline)
                .lineLimit(1)
            Text(detail)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            HStack {
                Spacer()
                Button { model.playSlot(index) } label: {
                    Label(playing ? "Sta suonando" : (pending ? "In coda" : "Suona"), systemImage: "play.fill")
                }
                .buttonStyle(.borderless)
                .disabled(playing || pending)
                .help("Fa partire questo groove: subito se la batteria è ferma, altrimenti al momento scelto in «Cambio» (di solito la battuta successiva)")
                .accessibilityLabel("Fai partire \(model.displayName(of: slot))")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(fillColor))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderColor, lineWidth: 2))
        .contentShape(Rectangle())
    }

    private var autoStartBadge: some View {
        Text("AVVIO")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.2)))
    }

    private func symbol(_ mode: SlotMode) -> String {
        switch mode {
        case .loop: return "↻"
        case .oneShotReturn: return "↩"
        case .oneShotNext: return "→"
        case .oneShotStop: return "■"
        }
    }
}

// MARK: - Libreria

struct LibraryStrip: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var showImporter = false
    @State private var fileDropTargeted = false

    private var filtered: [GrooveRecord] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return model.library.grooves }
        return model.library.grooves.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Libreria groove")
                    .font(.headline)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 8)
                Button("Scarica libreria di groove") {
                    // Solo il download (nel browser, cartella Download): l'importazione resta manuale.
                    NSWorkspace.shared.open(URL(string: "https://github.com/MicheleLoi/Disableton/releases/latest/download/Libreria-groove.zip")!)
                }
                .fixedSize()
                .help("Scarica Libreria-groove.zip (pop-rock, soul, funk, jazz). Poi scompattalo e importa i file con «Importa .mid…».")
                Button("Importa .mid…") { showImporter = true }
                    .fixedSize()
            }
            HStack(spacing: 10) {
                TextField("Cerca", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 120, maxWidth: 220)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .help("Svuota la ricerca")
                        .accessibilityLabel("Svuota la ricerca")
                }
                Spacer(minLength: 0)
            }

            if model.library.grooves.isEmpty {
                Text("La libreria è vuota: trascina qui i file .mid (dal Finder o da un programma di batteria) oppure usa \"Importa .mid…\".")
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            } else {
                if filtered.isEmpty {
                    Text("Nessun groove trovato per «\(search)».").foregroundColor(.secondary)
                }
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(filtered) { record in
                            GrooveChip(record: record)
                        }
                    }
                }
            }
        }
        .padding(14)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor, lineWidth: 3)
                .opacity(fileDropTargeted ? 1 : 0)
        )
        .onDrop(of: [UTType.fileURL, UTType.midi], isTargeted: $fileDropTargeted) { providers in
            model.handleFileDrop(providers)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.midi], allowsMultipleSelection: true) { result in
            switch result {
            case let .success(urls):
                model.importFiles(urls)
            case let .failure(error):
                model.errorMessage = error.localizedDescription
            }
        }
    }
}

struct GrooveChip: View {
    @EnvironmentObject var model: AppModel
    let record: GrooveRecord
    @State private var confirmDelete = false

    var body: some View {
        let groove = model.groove(for: record)
        let previewing = model.previewingGrooveID == record.id
        HStack(spacing: 8) {
            Button { model.togglePreview(record) } label: {
                Image(systemName: previewing ? "stop.fill" : "play.fill")
            }
            .buttonStyle(.borderless)
            .help(previewing ? "Ferma l'ascolto" : "Ascolta il groove da solo")
            .accessibilityLabel(previewing ? "Ferma \(record.name)" : "Ascolta \(record.name)")
            VStack(alignment: .leading, spacing: 1) {
                Text(record.name).lineLimit(1)
                Text(subtitle(groove)).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { model.addSlot(grooveID: record.id) } label: { Image(systemName: "plus.circle") }
                .buttonStyle(.borderless)
                .disabled(model.selectedSongIndex == nil)
                .help("Aggiungi al brano selezionato")
                .accessibilityLabel("Aggiungi \(record.name) al brano")
            Button { confirmDelete = true } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Elimina dalla libreria")
                .accessibilityLabel("Elimina \(record.name) dalla libreria")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).stroke(previewing ? Color.accentColor : Color.gray.opacity(0.35)))
        .contentShape(Rectangle())
        .onDrag {
            model.draggingGrooveID = record.id
            model.draggingSlotID = nil
            return NSItemProvider(object: record.id.uuidString as NSString)
        }
        .contextMenu {
            Button("Dettagli…") { model.detailGrooveID = record.id }
            Button("Aggiungi al brano") { model.addSlot(grooveID: record.id) }
            Divider()
            Button("Elimina dalla libreria…") { confirmDelete = true }
        }
        .onTapGesture(count: 2) { model.detailGrooveID = record.id }
        .confirmationDialog("Eliminare «\(record.name)» dalla libreria?", isPresented: $confirmDelete) {
            Button("Elimina", role: .destructive) { model.deleteGroove(id: record.id) }
        } message: {
            Text(deleteMessage)
        }
    }

    private var deleteMessage: String {
        let songs = model.library.songsUsing(grooveID: record.id)
        guard !songs.isEmpty else { return "Il groove non è usato in nessun brano. Si può annullare con ⌘Z." }
        return "Verrà tolto anche da: " + songs.joined(separator: ", ") + ". Si può annullare con ⌘Z."
    }

    private func subtitle(_ groove: Groove?) -> String {
        guard let groove else { return "file non leggibile" }
        let parts = [String(format: "%.0f batt.", groove.lengthBars.rounded(.up)), groove.timeSignature.description]
        return parts.joined(separator: " · ")
    }
}

// MARK: - Dettagli dello slot

struct SlotInspector: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let s = model.selectedSongIndex, let k = model.selectedSlotIndex {
            let song = model.library.songs[s]
            let slot = song.slots[k]
            let learning = model.learningTarget == .new(.triggerSlot(k))
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Slot \(k + 1) · \(model.displayName(of: slot))").font(.headline)

                    Picker("Groove", selection: model.slotBinding(song: song.id, slot: slot.id, \.grooveID, fallback: slot.grooveID)) {
                        ForEach(model.library.grooves) { g in Text(g.name).tag(g.id) }
                    }
                    Picker("Comportamento", selection: model.slotBinding(song: song.id, slot: slot.id, \.mode, fallback: .loop)) {
                        ForEach(SlotMode.allCases, id: \.self) { m in Text(m.label).tag(m) }
                    }
                    Picker("Cambio", selection: model.slotBinding(song: song.id, slot: slot.id, \.quantize, fallback: .bar)) {
                        ForEach(Quantize.allCases, id: \.self) { q in Text(q.label).tag(q) }
                    }
                    Button { model.openGrooveHelp() } label: {
                        Label("Fill, finali e comportamento: guida", systemImage: "questionmark.circle")
                    }
                    .buttonStyle(.link)
                    Toggle("Parte allo Start della workstation", isOn: Binding(
                        get: { model.library.songs.indices.contains(s) && model.library.songs[s].autoStartSlot == k },
                        set: { on in model.library.setAutoStart(song: s, slotID: on ? slot.id : nil) }))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tasto sulla workstation").font(.caption).foregroundColor(.secondary)
                        HStack {
                            Text(keyLabel(forSlot: k)).fontWeight(.semibold)
                            Spacer()
                            if learning {
                                Button("Annulla") { model.cancelLearn() }
                            } else {
                                Button("Impara") { model.learnKey(forSlot: k) }
                            }
                        }
                        if learning {
                            Text("Premi un tasto sulla workstation…").font(.caption).foregroundColor(.orange)
                        }
                    }

                    HStack {
                        Button { model.moveSelectedSlot(by: -1) } label: { Image(systemName: "arrow.left") }
                            .disabled(k == 0)
                            .help("Sposta prima")
                        Button { model.moveSelectedSlot(by: 1) } label: { Image(systemName: "arrow.right") }
                            .disabled(k == song.slots.count - 1)
                            .help("Sposta dopo")
                        Spacer()
                        Button(role: .destructive) { model.removeSelectedSlot() } label: {
                            Label("Togli dal brano", systemImage: "xmark")
                        }
                    }

                    Button { model.playSlot(k) } label: {
                        Label("Fai partire nel brano", systemImage: "play.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .help("Come il tasto della workstation: alla prossima battuta, oppure subito con il clock interno se è tutto fermo")

                    if let record = model.library.groove(id: slot.grooveID) {
                        Button {
                            model.togglePreview(record)
                        } label: {
                            Label(model.previewingGrooveID == record.id ? "Ferma ascolto" : "Ascolta da solo a \(Int(model.previewBPM)) BPM",
                                  systemImage: model.previewingGrooveID == record.id ? "stop.fill" : "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        Slider(value: $model.previewBPM, in: 40...240, step: 1) { Text("Tempo") }
                        Button("Dettagli del groove…") { model.detailGrooveID = record.id }
                    }

                    Text("Le modifiche fatte mentre la batteria suona valgono appena si ferma o tace (Stop, Pausa, Finale).")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(18)
            }
            .background(Color.gray.opacity(0.05))
        } else {
            VStack(spacing: 8) {
                Text("Seleziona un groove del brano per modificarlo.")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.gray.opacity(0.05))
        }
    }

    private func keyLabel(forSlot index: Int) -> String {
        let bindings = model.library.controlMap.bindings.filter { $0.action == .triggerSlot(index) }
        guard !bindings.isEmpty else { return "nessuno" }
        return bindings.map { $0.triggerLabel }.joined(separator: "; ")
    }
}
#endif
