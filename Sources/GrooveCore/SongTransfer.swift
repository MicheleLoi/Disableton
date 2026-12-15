import Foundation

extension SlotRecord {
    public static let emptyID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
}

public struct SongPackage: Codable {
    public struct Item: Codable, Identifiable {
        public let record: GrooveRecord
        public let midi: Data?
        public var id: UUID { record.id }
    }
    public let songs: [SongRecord]
    public let items: [Item]

    public init(store: LibraryStore, selection: Set<UUID>) throws {
        songs = store.library.songs.filter { selection.contains($0.id) }
        var seen: Set<UUID> = [SlotRecord.emptyID]
        var result: [Item] = []
        for slot in songs.flatMap(\.slots) where seen.insert(slot.grooveID).inserted {
            guard let record = store.library.groove(id: slot.grooveID) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let url = store.groovesDirectory.appendingPathComponent(record.fileName)
            let data = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
            result.append(Item(record: record, midi: data))
        }
        items = result
    }

    public enum Choice: Hashable {
        case add, replace(UUID), empty
    }

    private func equivalent(_ item: Item, in candidates: [Item]) -> UUID? {
        candidates.first { other in
            var adjusted = item.record
            adjusted.id = other.id
            adjusted.name = other.record.name
            adjusted.fileName = other.record.fileName
            adjusted.source = other.record.source
            return adjusted == other.record && (item.midi == nil ? item.id == other.id : item.midi == other.midi)
        }?.id
    }

    public func matches(in store: LibraryStore) throws -> [UUID: UUID] {
        let needed = Set(songs.flatMap(\.slots).map(\.grooveID)).subtracting([SlotRecord.emptyID])
        guard !songs.isEmpty, Set(items.map(\.id)) == needed, items.count == needed.count,
              songs.allSatisfy({ $0.timeSignature.beatsPerBar <= 1024 }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let local = store.library.grooves.compactMap { record -> Item? in
            guard let bytes = try? Data(contentsOf: store.groovesDirectory.appendingPathComponent(record.fileName))
            else { return nil }
            return Item(record: record, midi: bytes)
        }
        var result: [UUID: UUID] = [:]
        for item in items { result[item.id] = equivalent(item, in: local) }
        return result
    }

    public func apply(to store: LibraryStore, choices: [UUID: Choice]) throws {
        var mapping = try matches(in: store)
        mapping[SlotRecord.emptyID] = SlotRecord.emptyID
        var next = store.library
        var additions: [Item] = []
        for item in items where mapping[item.id] == nil {
            switch choices[item.id] {
            case .empty: mapping[item.id] = SlotRecord.emptyID
            case .replace(let id):
                guard let record = next.groove(id: id) else { throw CocoaError(.fileNoSuchFile) }
                _ = try store.loadGroove(record)
                mapping[item.id] = id
            case .add:
                if let id = equivalent(item, in: additions) {
                    mapping[item.id] = id
                    continue
                }
                var record = item.record
                guard let data = item.midi, (1...100000).contains(record.lengthBars ?? 1),
                      (record.timeSignature?.beatsPerBar ?? 1) <= 1024 else { throw CocoaError(.fileReadCorruptFile) }
                _ = try Groove(midiFile: MIDIFile(data: data), name: record.name, options: record.importOptions)
                record.id = UUID()
                record.fileName = record.id.uuidString + ".mid"
                record.name = unique(record.name, existing: next.grooves.map(\.name))
                additions.append(Item(record: record, midi: data))
                next.grooves.append(record)
                mapping[item.id] = record.id
            case nil: throw CocoaError(.fileReadCorruptFile)
            }
        }
        for var song in songs {
            song.id = UUID()
            song.name = unique(song.name, existing: next.songs.map(\.name))
            for i in song.slots.indices {
                song.slots[i].id = UUID()
                guard let target = mapping[song.slots[i].grooveID] else { throw CocoaError(.fileReadCorruptFile) }
                song.slots[i].grooveID = target
            }
            next.songs.append(song)
        }
        var written: [URL] = []
        let previous = store.library
        do {
            for addition in additions {
                let url = store.groovesDirectory.appendingPathComponent(addition.record.fileName)
                try addition.midi?.write(to: url, options: .withoutOverwriting)
                written.append(url)
            }
            store.library = next
            try store.save()
        } catch {
            store.library = previous
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    private func unique(_ title: String, existing: [String]) -> String {
        var candidate = title
        var number = 2
        while existing.contains(candidate) {
            candidate = "\(title) (\(number))"
            number += 1
        }
        return candidate
    }
}
