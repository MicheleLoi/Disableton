import Foundation

/// Provenienza di un groove.
public enum GrooveSource: String, Codable, Sendable {
    /// Groove arrivato da un altro programma (valore delle librerie precedenti).
    case imported
    case user

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = GrooveSource(rawValue: value) ?? (value == "user" ? .user : .imported)
    }
}

public struct GrooveRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    /// Nome del file copiato nella cartella `grooves` della libreria.
    public var fileName: String
    public var source: GrooveSource
    /// Lunghezza forzata in battute (nil = automatica).
    public var lengthBars: Int?
    public var trimLeadingEmptyBars: Bool
    public var timeSignature: TimeSignature?
    public var noteMap: NoteMap?

    public init(id: UUID = UUID(), name: String, fileName: String, source: GrooveSource,
                lengthBars: Int? = nil, trimLeadingEmptyBars: Bool = true,
                timeSignature: TimeSignature? = nil, noteMap: NoteMap? = nil) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.source = source
        self.lengthBars = lengthBars
        self.trimLeadingEmptyBars = trimLeadingEmptyBars
        self.timeSignature = timeSignature
        self.noteMap = noteMap
    }

    enum CodingKeys: String, CodingKey {
        case id, name, fileName, source, lengthBars, trimLeadingEmptyBars, timeSignature, noteMap
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        fileName = try c.decode(String.self, forKey: .fileName)
        source = try c.decodeIfPresent(GrooveSource.self, forKey: .source) ?? .user
        lengthBars = try c.decodeIfPresent(Int.self, forKey: .lengthBars)
        trimLeadingEmptyBars = try c.decodeIfPresent(Bool.self, forKey: .trimLeadingEmptyBars) ?? true
        timeSignature = try c.decodeIfPresent(TimeSignature.self, forKey: .timeSignature)
        noteMap = try c.decodeIfPresent(NoteMap.self, forKey: .noteMap)
    }

    public var importOptions: GrooveImportOptions {
        GrooveImportOptions(lengthBars: lengthBars, trimLeadingEmptyBars: trimLeadingEmptyBars,
                            timeSignature: timeSignature, noteMap: noteMap)
    }
}

public struct SlotRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String?
    public var grooveID: UUID
    public var mode: SlotMode
    public var quantize: Quantize

    public init(id: UUID = UUID(), name: String? = nil, grooveID: UUID, mode: SlotMode = .loop, quantize: Quantize = .bar) {
        self.id = id
        self.name = name
        self.grooveID = grooveID
        self.mode = mode
        self.quantize = quantize
    }

    enum CodingKeys: String, CodingKey { case id, name, grooveID, mode, quantize }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name)
        grooveID = try c.decode(UUID.self, forKey: .grooveID)
        mode = try c.decodeIfPresent(SlotMode.self, forKey: .mode) ?? .loop
        quantize = try c.decodeIfPresent(Quantize.self, forKey: .quantize) ?? .bar
    }
}

public struct SongRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var timeSignature: TimeSignature
    public var slots: [SlotRecord]
    /// Slot (0-based) avviato allo Start; nil = attende un comando.
    public var autoStartSlot: Int?

    public init(id: UUID = UUID(), name: String, timeSignature: TimeSignature = .fourFour,
                slots: [SlotRecord] = [], autoStartSlot: Int? = 0) {
        self.id = id
        self.name = name
        self.timeSignature = timeSignature
        self.slots = slots
        self.autoStartSlot = autoStartSlot
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(timeSignature, forKey: .timeSignature)
        try c.encode(slots, forKey: .slots)
        try c.encode(autoStartSlot, forKey: .autoStartSlot)
    }

    enum CodingKeys: String, CodingKey { case id, name, timeSignature, slots, autoStartSlot }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        timeSignature = try c.decodeIfPresent(TimeSignature.self, forKey: .timeSignature) ?? .fourFour
        slots = try c.decodeIfPresent([SlotRecord].self, forKey: .slots) ?? []
        if c.contains(.autoStartSlot) {
            autoStartSlot = try c.decodeIfPresent(Int.self, forKey: .autoStartSlot)
        } else {
            autoStartSlot = 0
        }
    }
}

/// Dove vanno le note della batteria.
public enum SoundOutput: String, Codable, Sendable, CaseIterable {
    /// Porta virtuale "Disableton", da selezionare come ingresso nello strumento software o nella DAW.
    case virtualPort
    /// Sintetizzatore General MIDI integrato in macOS (suoni di prova).
    case builtInSynth
    /// Una destinazione MIDI esterna, per esempio la workstation con un kit di batteria.
    case midiDestination

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        // Le librerie precedenti chiamavano la porta virtuale con il nome di un prodotto.
        self = SoundOutput(rawValue: value) ?? .virtualPort
    }
}

/// Impostazioni di esecuzione salvate con la libreria.
public struct PerformanceSettings: Codable, Equatable, Sendable {
    /// Parte del nome della sorgente MIDI da ascoltare (nil = tutte).
    public var inputFilter: String?
    /// Anticipo della batteria per compensare la latenza audio (ms).
    public var latencyMs: Double
    /// Anticipo di programmazione degli eventi (ms).
    public var lookaheadMs: Double
    /// Destinazione del suono.
    public var soundOutput: SoundOutput
    /// Parte del nome della destinazione MIDI esterna (per `midiDestination`).
    public var destinationFilter: String?
    /// Tempo del clock interno (prove senza workstation e ascolto).
    public var internalBPM: Double
    public var keyboardRouting: KeyboardRoutingSettings

    public init(inputFilter: String? = nil, latencyMs: Double = 0, lookaheadMs: Double = 2,
                soundOutput: SoundOutput = .virtualPort, destinationFilter: String? = nil,
                internalBPM: Double = 120, keyboardRouting: KeyboardRoutingSettings = KeyboardRoutingSettings()) {
        self.inputFilter = inputFilter
        self.latencyMs = latencyMs
        self.lookaheadMs = lookaheadMs
        self.soundOutput = soundOutput
        self.destinationFilter = destinationFilter
        self.internalBPM = internalBPM
        self.keyboardRouting = keyboardRouting
    }

    enum CodingKeys: String, CodingKey {
        case inputFilter, latencyMs, lookaheadMs, soundOutput, destinationFilter, internalBPM, keyboardRouting
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        inputFilter = try c.decodeIfPresent(String.self, forKey: .inputFilter)
        latencyMs = try c.decodeIfPresent(Double.self, forKey: .latencyMs) ?? 0
        lookaheadMs = try c.decodeIfPresent(Double.self, forKey: .lookaheadMs) ?? 2
        soundOutput = try c.decodeIfPresent(SoundOutput.self, forKey: .soundOutput) ?? .virtualPort
        destinationFilter = try c.decodeIfPresent(String.self, forKey: .destinationFilter)
        internalBPM = try c.decodeIfPresent(Double.self, forKey: .internalBPM) ?? 120
        keyboardRouting = try c.decodeIfPresent(KeyboardRoutingSettings.self, forKey: .keyboardRouting) ?? KeyboardRoutingSettings()
    }

    public var playbackSettings: PlaybackController.Settings {
        var s = PlaybackController.Settings()
        s.latencyCompensationNs = UInt64(max(0, latencyMs) * 1_000_000)
        s.lookaheadNs = UInt64(max(0.1, lookaheadMs) * 1_000_000)
        return s
    }
}

public struct Library: Codable, Equatable, Sendable {
    public var formatVersion: Int
    public var installedShortIntros = false
    public var grooves: [GrooveRecord]
    public var songs: [SongRecord]
    public var controlMap: ControlMap
    /// Canale MIDI della batteria in uscita, 1-16.
    public var outputChannel: Int
    public var performance: PerformanceSettings

    public init(grooves: [GrooveRecord] = [], songs: [SongRecord] = [],
                controlMap: ControlMap = .default, outputChannel: Int = 10,
                performance: PerformanceSettings = PerformanceSettings()) {
        self.formatVersion = 1
        self.grooves = grooves
        self.songs = songs
        self.controlMap = controlMap
        self.outputChannel = outputChannel
        self.performance = performance
    }

    enum CodingKeys: String, CodingKey { case formatVersion, installedShortIntros, grooves, songs, controlMap, outputChannel, performance }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        installedShortIntros = try c.decodeIfPresent(Bool.self, forKey: .installedShortIntros) ?? false
        formatVersion = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        grooves = try c.decodeIfPresent([GrooveRecord].self, forKey: .grooves) ?? []
        songs = try c.decodeIfPresent([SongRecord].self, forKey: .songs) ?? []
        controlMap = try c.decodeIfPresent(ControlMap.self, forKey: .controlMap) ?? .default
        outputChannel = try c.decodeIfPresent(Int.self, forKey: .outputChannel) ?? 10
        performance = try c.decodeIfPresent(PerformanceSettings.self, forKey: .performance) ?? PerformanceSettings()
    }

    public func groove(named name: String) -> GrooveRecord? {
        grooves.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    public func groove(id: UUID) -> GrooveRecord? {
        grooves.first { $0.id == id }
    }
}

public enum LibraryError: Error, CustomStringConvertible {
    case missingGroove(song: String, id: UUID)
    case grooveNotFound(String)
    case songNotFound(Int)

    public var description: String {
        switch self {
        case let .missingGroove(song, id): return "il brano \"\(song)\" usa un groove inesistente (\(id))"
        case let .grooveNotFound(name): return "groove non trovato: \(name)"
        case let .songNotFound(i): return "brano \(i) non trovato"
        }
    }
}

/// Libreria su disco: `library.json` più la cartella `grooves/` con le copie dei file MIDI.
public final class LibraryStore {
    public let root: URL
    public var library: Library

    private var grooveCache: [UUID: (record: GrooveRecord, groove: Groove)] = [:]

    public var libraryURL: URL { root.appendingPathComponent("library.json") }
    public var groovesDirectory: URL { root.appendingPathComponent("grooves", isDirectory: true) }

    /// Cartella predefinita: ~/Library/Application Support/Disableton
    public static var defaultRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base.appendingPathComponent("Disableton", isDirectory: true)
    }

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root.appendingPathComponent("grooves", isDirectory: true),
                                                withIntermediateDirectories: true)
        let url = root.appendingPathComponent("library.json")
        if FileManager.default.fileExists(atPath: url.path) {
            library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
        } else {
            library = Library()
        }
    }

    public func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: libraryURL, options: .atomic)
    }

    /// Installa la raccolta una volta per libreria, anche dopo un aggiornamento dell'app.
    public func installShortIntros(from directory: URL) throws {
        guard !library.installedShortIntros else { return }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "mid" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { throw GrooveError.noNotes }
        let previous = library
        var added: [URL] = []
        do {
            for file in files {
                let name = file.deletingPathExtension().lastPathComponent
                if let existing = library.groove(named: name),
                   FileManager.default.contentsEqual(atPath: file.path,
                                                      andPath: groovesDirectory.appendingPathComponent(existing.fileName).path) {
                    continue
                }
                let record = try importGroove(from: file, source: .imported)
                added.append(groovesDirectory.appendingPathComponent(record.fileName))
            }
            library.installedShortIntros = true
            try save()
        } catch {
            library = previous
            for file in added { try? FileManager.default.removeItem(at: file) }
            throw error
        }
    }

    /// Copia un file MIDI nella libreria dopo averlo verificato.
    @discardableResult
    public func importGroove(from url: URL, name: String? = nil, source: GrooveSource,
                             lengthBars: Int? = nil, timeSignature: TimeSignature? = nil) throws -> GrooveRecord {
        try importGroove(data: try Data(contentsOf: url), name: name ?? url.deletingPathExtension().lastPathComponent,
                         source: source, lengthBars: lengthBars, timeSignature: timeSignature)
    }

    /// Importa un groove dal contenuto di un file MIDI.
    @discardableResult
    public func importGroove(data: Data, name: String, source: GrooveSource,
                             lengthBars: Int? = nil, timeSignature: TimeSignature? = nil) throws -> GrooveRecord {
        let options = GrooveImportOptions(lengthBars: lengthBars, timeSignature: timeSignature)
        _ = try Groove(midiFile: MIDIFile(data: data), name: name, options: options)
        let id = UUID()
        let fileName = "\(id.uuidString).mid"
        try data.write(to: groovesDirectory.appendingPathComponent(fileName), options: .atomic)
        let record = GrooveRecord(id: id, name: library.uniqueGrooveName(name), fileName: fileName, source: source,
                                  lengthBars: lengthBars, timeSignature: timeSignature)
        library.grooves.append(record)
        return record
    }

    /// Cartella dove finiscono i file dei groove eliminati (per poter annullare l'eliminazione).
    public var deletedDirectory: URL { groovesDirectory.appendingPathComponent("eliminati", isDirectory: true) }

    /// Elimina un groove e i suoi slot nei brani. Il file viene spostato in `grooves/eliminati`,
    /// così l'eliminazione si può annullare.
    public func deleteGroove(id: UUID) throws {
        guard let record = library.groove(id: id) else { return }
        library.removeGroove(id: id)
        grooveCache[id] = nil
        let url = groovesDirectory.appendingPathComponent(record.fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.createDirectory(at: deletedDirectory, withIntermediateDirectories: true)
        let target = deletedDirectory.appendingPathComponent(record.fileName)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: url, to: target)
    }

    /// Riporta nella libreria i file di groove eliminati che la libreria usa di nuovo (dopo un "Annulla").
    public func restoreDeletedFiles() {
        for record in library.grooves {
            let url = groovesDirectory.appendingPathComponent(record.fileName)
            let deleted = deletedDirectory.appendingPathComponent(record.fileName)
            if !FileManager.default.fileExists(atPath: url.path), FileManager.default.fileExists(atPath: deleted.path) {
                try? FileManager.default.moveItem(at: deleted, to: url)
            }
        }
    }

    /// Groove pronto per la riproduzione (in cache finché il record non cambia).
    public func loadGroove(_ record: GrooveRecord) throws -> Groove {
        if let cached = grooveCache[record.id], cached.record == record { return cached.groove }
        let groove = try Groove(contentsOf: groovesDirectory.appendingPathComponent(record.fileName),
                                name: record.name, options: record.importOptions)
        grooveCache[record.id] = (record, groove)
        return groove
    }

    /// Brani pronti per il motore, con tutti i groove caricati in memoria.
    public func engineSongs() throws -> [EngineSong] {
        try library.songs.map { song in
            let slots = try song.slots.map { slot -> EngineSlot in
                if slot.grooveID == SlotRecord.emptyID {
                    let silence = Groove(name: "Vuoto", timeSignature: song.timeSignature, lengthTicks: 1, events: [])
                    var empty = EngineSlot(name: "Vuoto", groove: silence)
                    empty.isEmpty = true
                    return empty
                }
                guard let record = library.groove(id: slot.grooveID) else {
                    throw LibraryError.missingGroove(song: song.name, id: slot.grooveID)
                }
                return EngineSlot(name: slot.name ?? record.name, groove: try loadGroove(record),
                                  mode: slot.mode, quantize: slot.quantize)
            }
            return EngineSong(name: song.name, timeSignature: song.timeSignature, slots: slots,
                              autoStartSlot: song.autoStartSlot.flatMap { slots.indices.contains($0) && !slots[$0].isEmpty ? $0 : nil })
        }
    }
}
