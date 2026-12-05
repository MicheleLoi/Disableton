import Foundation
import GrooveCore

#if canImport(CoreMIDI)
import MIDIHost

/// Fixed expected messages through actual CoreMIDI endpoints, without a keyboard or a DAW.
func runKeyboardEndToEnd() throws {
    let identifier = UUID().uuidString
    // The receiver searches for the real output name "Disableton". Its input simulator
    // must not share that substring, otherwise it would also hear the unfiltered input.
    let sourceName = "Tastiera simulata X \(identifier)"
    let destinationName = "Disableton drum test \(identifier)"
    let workstation = try MIDIBackend(clientName: sourceName)
    try workstation.createVirtualSource(named: sourceName)
    var config = KeyboardRoutingSettings()
    config.channelSwitch = InstrumentChannelSwitch()
    var map = ControlMap.default
    for channel in 1...3 {
        map.bindings.append(ControlBinding(kind: .controlChange, channel: 1, number: 19 + channel,
                                          action: .instrumentIntensity(channel)))
    }
    let beat = Groove(name: "Beat", timeSignature: .fourFour, lengthTicks: 3840,
                      events: [GrooveEvent(tick: 0, kind: .noteOn(note: 36, velocity: 90)),
                               GrooveEvent(tick: 240, kind: .noteOff(note: 36))])
    let songs = [EngineSong(name: "Test", slots: [EngineSlot(name: "Beat", groove: beat)])]
    let host = try LiveHost(songs: songs, controlMap: map, outputChannel: 10,
                            settings: PlaybackController.Settings(), inputFilter: sourceName,
                            keyboardRouting: config)
    defer { host.shutdown() }
    let instrument = try MIDIBackend(clientName: "Keyboard receiver")
    let drums = try MIDIBackend(clientName: "Drum receiver")
    try drums.createVirtualDestination(named: destinationName)
    let mutex = NSLock()
    var received: [MIDIMessage] = []
    var drumMessages: [MIDIMessage] = []
    instrument.onMessage = { message, _ in mutex.lock(); received.append(message); mutex.unlock() }
    drums.onMessage = { message, _ in mutex.lock(); drumMessages.append(message); mutex.unlock() }
    _ = try instrument.connectSources(matching: LiveHost.virtualPortName)

    func settle(_ duration: Double = 0.08) { RunLoop.current.run(until: Date().addingTimeInterval(duration)) }
    func capture() -> [MIDIMessage] { mutex.lock(); defer { mutex.unlock() }; return received }
    func clear() { settle(); mutex.lock(); received.removeAll(); drumMessages.removeAll(); mutex.unlock() }
    func check(_ condition: Bool, _ label: String) throws {
        if !condition { throw CLIError("routing-selftest: \(label)") }
        print("OK: \(label)")
    }
    func send(_ messages: [MIDIMessage], expecting expected: [MIDIMessage], _ label: String) throws {
        clear()
        for message in messages { workstation.send(message, atNanos: 0) }
        settle()
        let actual = capture()
        try check(actual == expected, "\(label)\(actual == expected ? "" : " — attesi: \(expected), ricevuti: \(actual)")")
    }
    func update() { host.update(songs: songs, controlMap: map, outputChannel: 10,
                                settings: PlaybackController.Settings(), keyboardRouting: config) }
    func on(_ note: UInt8, _ channel: UInt8 = 0, _ velocity: UInt8 = 100) -> MIDIMessage {
        .noteOn(channel: channel, note: note, velocity: velocity)
    }
    func off(_ note: UInt8, _ channel: UInt8 = 0) -> MIDIMessage { .noteOff(channel: channel, note: note, velocity: 0) }
    func cc(_ number: UInt8, _ value: UInt8, _ channel: UInt8 = 0) -> MIDIMessage {
        .controlChange(channel: channel, controller: number, value: value)
    }

    try send([on(47, 15), off(47, 15), on(48), off(48), on(72), off(72)],
             expecting: [on(48), off(48), on(72), off(72)], "confine C3, split disattivato, batteria ferma")
    try send([on(60), cc(80, 127, 15), cc(80, 100, 15), cc(80, 0, 15), on(62), off(60), off(62)],
             expecting: [on(60), on(62, 1), off(60), off(62, 1)], "Hold, ripetizioni CC e rilascio sul canale originale")
    try send([cc(74, 90), cc(1, 0)], expecting: [cc(74, 90, 1), cc(1, 0, 1)],
             "senza split i CC liberi seguono lo strumento selezionato")
    try send([cc(80, 127, 15), cc(80, 0, 15), on(64), off(64)],
             expecting: [on(64), off(64)], "seconda pressione Hold torna al canale 1")

    config.splitEnabled = true; config.upperChannel = 3; update()
    try send([on(71), on(72), off(71), off(72)],
             expecting: [on(71), on(72, 2), off(71), off(72, 2)], "split C5 con canali indipendenti")
    config.channelSwitch?.mode = .instant; update()
    try send([cc(80, 127, 15), on(60), on(72), cc(80, 0, 15), off(60), off(72), on(62), off(62)],
             expecting: [on(60, 1), on(72, 2), off(60, 1), off(72, 2), on(62), off(62)],
             "Instant interessa solo la zona bassa e torna al rilascio")

    map.bindings.append(ControlBinding(kind: .controlChange, channel: 16, number: 74, action: .fill))
    update()
    try send([cc(74, 127, 15), cc(74, 0, 15), cc(74, 90), cc(1, 127), .pitchBend(channel: 0, value: 9000)],
             expecting: [cc(74, 90, 2), cc(1, 127, 2), .pitchBend(channel: 2, value: 9000)],
             "comandi sul canale 16 prioritari; CC liberi, mod wheel e bend solo alla zona alta")
    try send([cc(64, 127), on(60), on(72), cc(80, 127, 15), on(62),
              .channelPressure(channel: 0, pressure: 20), cc(80, 0, 15),
              off(60), off(62), off(72), cc(64, 0)],
             expecting: [cc(64, 127), on(60), .pitchBend(channel: 2, value: 9000), on(72, 2),
                         cc(64, 127, 1), on(62, 1), .channelPressure(channel: 0, pressure: 20),
                         .channelPressure(channel: 1, pressure: 20), .channelPressure(channel: 2, pressure: 20),
                         off(60), off(62, 1), off(72, 2), cc(64, 0), cc(64, 0, 1)],
             "sustain solo alla zona bassa anche dopo Cambio strumento; aftertouch invariato")
    try check(!host.hasActiveKeyboardNotes, "split senza note sospese dopo rilascio del sustain")
    host.panic(); clear()

    try send([cc(20, 1), cc(21, 127), cc(22, 1), on(60), off(60), cc(80, 127, 15), on(62), off(62), on(72), off(72), cc(80, 0, 15)],
             expecting: [on(60, 0, 50), off(60), on(62, 1, 127), off(62, 1), on(72, 2, 50), off(72, 2)],
             "tre volumi indipendenti via CC, senza inoltrare i CC di comando")
    config.upperOctaveDown = true; update()
    try send([on(72), cc(22, 0), on(74), cc(74, 91), off(72), cc(22, 1), off(74), on(75), off(75)],
             expecting: [on(60, 2, 50), cc(74, 91, 2), off(60, 2), on(63, 2, 50), off(63, 2)],
             "ottava alta trasposta: volume zero filtra solo i nuovi attacchi, CC e rilasci passano")
    config.upperOctaveDown = false; update()
    for channel in 1...3 { host.setInstrumentIntensity(1, channel: channel) }

    config.splitEnabled = false; config.channelSwitch?.mode = .hold; update()
    try send([on(60), cc(64, 127), off(60), cc(80, 127, 15), cc(80, 0, 15), on(62), off(62), cc(64, 0)],
             expecting: [on(60), cc(64, 127), off(60), cc(64, 127, 1), on(62, 1), off(62, 1), cc(64, 0), cc(64, 0, 1)],
             "sustain rilasciato anche sullo strumento precedente")
    try check(!host.hasActiveKeyboardNotes, "nessuna nota sospesa dopo sustain")
    host.panic(); clear()

    var learned: MIDIMessage?
    host.learnNextCC(waitForRelease: true) { learned = $0 }
    try send([on(60), off(60), cc(82, 127), cc(82, 0)], expecting: [on(60), off(60)],
             "Impara CC ignora le note e consuma il gesto del pulsante")
    try check(learned == cc(82, 127), "Impara cattura il CC e il canale corretti")
    config.channelSwitch = InstrumentChannelSwitch.learn(from: learned!)
    update()
    try send([cc(82, 127), cc(82, 0), on(60), off(60)], expecting: [on(60, 1), off(60, 1)],
             "il CC imparato cambia strumento")

    host.panic(); clear()
    var knob: MIDIMessage?
    host.learnNextCC { knob = $0 }
    try send([cc(23, 100)], expecting: [], "Impara volume cattura un CC sopra metà corsa")
    guard let knob, let volumeBinding = ControlBinding.learn(from: knob, action: .instrumentIntensity(1)) else {
        throw CLIError("Impara volume non ha catturato la manopola")
    }
    map.bindings.append(volumeBinding); update()
    try send([cc(23, 127), on(60), off(60)], expecting: [on(60, 0, 127), off(60)],
             "il volume imparato funziona subito senza dover riportare la manopola a zero")
    host.setInstrumentIntensity(1, channel: 1)
    host.panic(); clear()
    _ = host.configureOutput(.midiDestination, destinationFilter: destinationName)
    clear()
    workstation.send(.start, atNanos: 0)
    workstation.send(.timingClock, atNanos: HostClock.nowNanos())
    workstation.send(on(60), atNanos: 0)
    settle()
    let keyboardMessages = capture()
    mutex.lock(); let separateDrums = drumMessages; mutex.unlock()
    try check(keyboardMessages.contains(on(60)) && !keyboardMessages.contains(on(36, 9, 90)),
              "tastiera sulla porta Disableton anche con batteria diretta altrove")
    try check(separateDrums.contains(on(36, 9, 90)) && !separateDrums.contains(on(60)),
              "groove sul canale 10, tastiera esclusa dall'uscita batteria")
    workstation.send(.stop, atNanos: 0)
    settle(); clear()
    _ = try host.reconnect(inputFilter: sourceName)
    settle()
    try check(capture().contains(off(60)) && !host.hasActiveKeyboardNotes, "riconnessione rilascia le note tenute")
    try send([on(62), off(62)], expecting: [on(62), off(62)], "tastiera funziona dopo la riconnessione")

    let removableName = "Korg removibile \(identifier)"
    var removable: MIDIBackend? = try MIDIBackend(clientName: removableName)
    try removable?.createVirtualSource(named: removableName)
    _ = try host.reconnect(inputFilter: removableName)
    clear(); removable?.send(on(65), atNanos: 0); settle()
    try check(capture() == [on(65)], "nota tenuta dalla sorgente che verrà scollegata")
    clear(); removable = nil; settle(1.3)
    try check(capture().contains(off(65)) && !host.hasActiveKeyboardNotes,
              "scomparsa della sorgente MIDI rilascia automaticamente le note")
    removable = try MIDIBackend(clientName: removableName)
    try removable?.createVirtualSource(named: removableName)
    settle(1.3); clear()
    removable?.send(on(67), atNanos: 0); removable?.send(off(67), atNanos: 0); settle()
    try check(capture() == [on(67), off(67)], "sorgente ricomparsa ricollegata automaticamente")
    _ = try host.reconnect(inputFilter: sourceName)
    clear(); workstation.send(on(60), atNanos: 0); settle(); clear()
    host.shutdown(); settle()
    try check(capture().contains(off(60)), "chiusura rilascia le note della tastiera")
    try send([on(64)], expecting: [], "nessun nuovo invio dopo shutdown")
    print("Esito: OK — instradamento Disableton X attraverso CoreMIDI")
}
#else
func runKeyboardEndToEnd() throws { throw CLIError("comando disponibile solo su macOS") }
#endif
