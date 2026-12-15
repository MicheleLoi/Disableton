#if os(macOS)
import SwiftUI
import GrooveCore

enum SongTransferRequest {
    case importSongs, exportSongs
}

struct TransferActions: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Importa brani…") { model.transferRequest = .importSongs }
        Button("Esporta brani…") { model.transferRequest = .exportSongs }
            .disabled(model.library.songs.isEmpty)
    }
}

struct TransferMenu: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Menu {
            TransferActions(model: model)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .fixedSize()
        .help("Importa ed esporta brani")
    }
}

struct TransferPresenter: View {
    @EnvironmentObject var model: AppModel
    @State private var selection = Set<UUID>()
    @State private var package: SongPackage?
    @State private var choices: [UUID: SongPackage.Choice] = [:]
    @State private var showing = false
    @State private var failure: String?

    var body: some View {
        Color.clear
            .onChange(of: model.transferRequest) { request in
                guard let request else { return }
                model.transferRequest = nil
                switch request {
                case .importSongs:
                    openPackage()
                case .exportSongs:
                    package = nil
                    selection = Set(model.library.songs.map(\.id))
                    failure = nil
                    showing = true
                }
            }
        .sheet(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 14) {
                Text(package == nil ? "Esporta brani" : "Importa brani").font(.title2.bold())
                Text("Accesso rapido in Preparazione · pulsante ↑↓ accanto a Scaletta")
                    .font(.callout).foregroundColor(.secondary)
                if let package {
                    Text("In fondo alla scaletta · \(package.songs.count) brani")
                    ScrollView {
                        Text(package.songs.map(\.name).joined(separator: " · "))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 80)
                    Text("Groove già disponibili · \(package.items.count - choices.count)").foregroundColor(.secondary)
                    if !choices.isEmpty {
                        Text("Scegli per ogni groove mancante. La scelta vale per tutti i brani importati.")
                        List(package.items.filter { choices[$0.id] != nil }) { item in
                            HStack {
                                Text(item.record.name)
                                Spacer()
                                Picker(item.record.name, selection: Binding(
                                    get: { choices[item.id] ?? .empty },
                                    set: { choices[item.id] = $0 }
                                )) {
                                    if item.midi != nil {
                                        Text("Importa originale").tag(SongPackage.Choice.add)
                                    }
                                    Text("Lascia lo slot vuoto").tag(SongPackage.Choice.empty)
                                    Section(header: Text("Sostituisci con")) {
                                        ForEach(model.library.grooves) { record in
                                            Text(record.name).tag(SongPackage.Choice.replace(record.id))
                                        }
                                    }
                                }.labelsHidden().frame(width: 260)
                            }
                        }
                    }
                } else {
                    HStack {
                        Text("Il file include i groove utilizzati.")
                        Spacer()
                        Button("Tutti") { selection = Set(model.library.songs.map(\.id)) }
                        Button("Nessuno") { selection.removeAll() }
                    }
                    List(model.library.songs) { song in
                        Toggle(song.name, isOn: Binding(get: { selection.contains(song.id) }, set: { selected in
                            if selected { selection.insert(song.id) } else { selection.remove(song.id) }
                        }))
                    }
                }
                if let failure { Text(failure).foregroundColor(.red) }
                HStack {
                    Spacer()
                    Button("Annulla") { showing = false }.keyboardShortcut(.cancelAction)
                    Button(package == nil ? "Esporta…" : "Importa", action: finish)
                        .disabled(package == nil && selection.isEmpty).keyboardShortcut(.defaultAction)
                }
            }.padding(22).frame(width: 600, height: 460)
        }
    }

    private func openPackage() {
        let panel = NSOpenPanel()
        panel.message = "Accesso rapido in Preparazione · pulsante ↑↓ accanto a Scaletta"
        panel.allowedContentTypes = [.json]
        guard let store = model.store, panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let incoming = try JSONDecoder().decode(SongPackage.self, from: Data(contentsOf: url))
            let matches = try incoming.matches(in: store)
            choices = [:]
            for item in incoming.items where matches[item.id] == nil {
                choices[item.id] = item.midi == nil ? .empty : .add
            }
            package = incoming
            failure = nil
            showing = true
        } catch { model.errorMessage = "Impossibile aprire il pacchetto di brani. \(error.localizedDescription)" }
    }

    private func finish() {
        guard let store = model.store else { return }
        do {
            if let package {
                try package.apply(to: store, choices: choices)
                model.library = store.library
            } else {
                let outgoing = try SongPackage(store: store, selection: selection)
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.json]
                panel.nameFieldStringValue = "Brani Disableton.json"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try JSONEncoder().encode(outgoing).write(to: url, options: .atomic)
            }
            showing = false
        } catch { failure = error.localizedDescription }
    }
}
#endif
