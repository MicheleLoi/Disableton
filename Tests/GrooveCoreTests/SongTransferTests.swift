import XCTest
import TestMaterial
@testable import GrooveCore

final class SongTransferTests: XCTestCase {
    func testTransfer() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try LibraryStore(root: root.appendingPathComponent("source"))
        let grooves = TestGrooves.grooves()
        let slots = try grooves.prefix(4).map { groove in
            SlotRecord(grooveID: try source.importGroove(data: groove.midiData(), name: groove.name, source: .user).id)
        }
        let song = SongRecord(name: "Prova", slots: slots, autoStartSlot: 3)
        source.library.songs = [song, SongRecord(name: "Altro")]
        let data = try JSONEncoder().encode(SongPackage(store: source, selection: [song.id]))
        let package = try JSONDecoder().decode(SongPackage.self, from: data)
        let target = try LibraryStore(root: root.appendingPathComponent("target"))
        let local = try target.importGroove(data: grooves[0].midiData(), name: "Locale", source: .user)
        let original = SongRecord(name: "Prova")
        target.library.songs = [original]
        XCTAssertThrowsError(try package.apply(to: target, choices: [:]))
        XCTAssertEqual(target.library.songs, [original])
        try package.apply(to: target, choices: [slots[1].grooveID: .add, slots[2].grooveID: .replace(local.id), slots[3].grooveID: .empty])
        let saved = try LibraryStore(root: target.root)
        XCTAssertEqual(saved.library.songs.map(\.name), ["Prova", "Prova (2)"])
        XCTAssertEqual(saved.library.songs.first, original)
        XCTAssertEqual(saved.library.grooves.count, 2)
        XCTAssertEqual(saved.library.songs[1].slots.map(\.grooveID), [local.id, saved.library.grooves[1].id, local.id, SlotRecord.emptyID])
        let live = try saved.engineSongs()
        XCTAssertNil(live[1].autoStartSlot)
        XCTAssertTrue(live[1].slots[3].isEmpty)
    }
}
