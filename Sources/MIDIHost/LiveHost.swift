#if canImport(CoreMIDI)
import CoreMIDI
import Foundation
import GrooveCore

/// Fotografia dello stato, letta periodicamente dall'interfaccia.
public struct LiveSnapshot: Equatable {
    public var status: PlaybackStatus
    public var bar: Int?
    /// Battito nella battuta (1-based).
    public var beat: Int?
    public var beatsPerBar: Int
    /// Tempo arrotondato a 0,1 BPM.
    public var tempoBPM: Double?
    /// Clock della workstation ricevuto negli ultimi 300 ms.
    public var clockReceiving: Bool
    /// Clock interno attivo (prova senza workstation).
    public var internalClock: Bool
    public var lastCommand: String?
    /// Ultimo messaggio MIDI ricevuto non associato ad alcun comando (es. canale sbagliato).
    public var lastUnmapped: String?
    /// Ascolto di un singolo groove in corso.
    public var previewing: Bool
    public var learning: Bool
    /// Il thread di generazione ha ottenuto la priorità tempo reale di macOS.
    public var realtimePriority: Bool
    public var output: SoundOutput
    /// Descrizione della destinazione del suono (o del problema).
    public var outputDescription: String
    /// Intensità dal vivo (1 = colpi originali).
    public var intensity: Double = 1
    /// Unità del metro in vigore (4 = quarti, 8 = ottavi).
    public var beatUnit: Int = 4
    public var keyboardChannel: Int? = nil
    public var keyboardActive: Bool = false
    public var keyboardIntensities: [Int: Double] = [:]
    public var lastInstrumentCC: String? = nil

    /// Nei metri composti (6/8, 9/8, 12/8) il battito percepito è la semiminima puntata:
    /// il suo tempo è 2/3 di quello in quarti mandato dal clock.
    public var dottedQuarterBPM: Double? {
        guard beatUnit == 8, beatsPerBar % 3 == 0, let bpm = tempoBPM else { return nil }
        return bpm * 2 / 3
    }
}

/// Motore dal vivo completo: ingresso dalla workstation, uscita verso la porta virtuale / sintetizzatore di
/// macOS / workstation, thread di generazione ad alta priorità, clock interno, ascolto e MIDI Learn.
/// Tutti i metodi pubblici sono sicuri da chiamare dal thread principale.
public final class LiveHost {
    public static let virtualPortName = "Disableton"

    /// Nomi delle sorgenti MIDI disponibili (esclusa la porta virtuale di Disableton).
    public static func sourceNames() -> [String] {
        MIDIBackend.sources.map { $0.name }.filter { $0 != virtualPortName }
    }

    /// Nomi delle destinazioni MIDI disponibili (per inviare la batteria alla workstation).
    public static func destinationNames() -> [String] {
        MIDIBackend.destinations.map { $0.name }
    }

    private enum InternalMode { case none, preview, transport }

    private let backend: MIDIBackend
    private let controller: PlaybackController
    private let lock = NSLock()
    private var keepRunning = true
    private var internalClock: ClockGenerator?
    private var internalMode = InternalMode.none
    private var learning = false
    private var connected: [String] = []
    private var realtimeGranted = false
    private var output = SoundOutput.virtualPort
    private var outputDescription = ""
    private var synth: AnyObject?
    private var lastUnmapped: MIDIMessage?
    private var keyboard: KeyboardRouter?
    private var inputFilter: String?
    private var lastInputScan: UInt64 = 0
    private var ccLearnCapture: ((MIDIMessage) -> Void)?
    private var ccLearnWaitsForRelease = false
    private var learnedCCAwaitingRelease: InstrumentChannelSwitch?

    public init(songs: [EngineSong], controlMap: ControlMap, outputChannel: Int,
                settings: PlaybackController.Settings, inputFilter: String?,
                output: SoundOutput = .virtualPort, destinationFilter: String? = nil,
                keyboardRouting: KeyboardRoutingSettings? = nil) throws {
        let backend = try MIDIBackend(clientName: "Disableton")
        try backend.createVirtualSource(named: LiveHost.virtualPortName)
        self.backend = backend
        self.inputFilter = inputFilter
        self.keyboard = keyboardRouting.map { KeyboardRouter(settings: $0) }
        self.controller = PlaybackController(songs: songs, controlMap: controlMap,
                                             outputChannel: LiveHost.channelIndex(outputChannel),
                                             settings: settings) { _, _ in }
        controller.output = { [weak self] message, time in
            self?.route(message, at: time)
        }
        controller.onReaperCommand = { [weak self] message in
            self?.backend.sendToVirtualSource(message)
        }
        backend.onMessage = { [weak self] message, time in
            self?.receive(message, at: time)
        }
        controller.onUnmappedMessage = { [weak self] message in
            self?.lastUnmapped = message
        }
        // «Stop» (F2 o pulsante STOP) spegne anche il clock interno: si torna ad ascoltare la
        // workstation. Chiamato con il lock già acquisito.
        controller.onStopNow = { [weak self] in
            self?.stopInternalLocked(now: HostClock.nowNanos())
        }
        connected = try backend.connectSources(matching: inputFilter)
        configureOutput(output, destinationFilter: destinationFilter)
        PerformanceGuard.begin(reason: "Riproduzione groove sincronizzata alla workstation")
        startWorker()
    }

    deinit {
        shutdown()
    }

    // MARK: - Stato

    public var connectedInputs: [String] {
        lock.lock(); defer { lock.unlock() }
        return connected
    }

    public func snapshot() -> LiveSnapshot {
        lock.lock(); defer { lock.unlock() }
        let now = HostClock.nowNanos()
        let receiving = internalMode == .none
            && (controller.lastClockTime.map { now > $0 ? now - $0 < 300_000_000 : true } ?? false)
        let bpm = controller.tempoBPM.map { ($0 * 10).rounded() / 10 }
        // Metro in vigore (cambia quando parte il primo groove del brano nuovo) e battito
        // contato dall'ultimo cambio di metro.
        let ts = controller.engine.meter
        let beat = controller.currentBeat
        return LiveSnapshot(status: controller.status,
                            bar: controller.currentBar,
                            beat: beat,
                            beatsPerBar: ts.beatsPerBar,
                            tempoBPM: receiving || internalMode != .none ? bpm : nil,
                            clockReceiving: receiving,
                            internalClock: internalMode == .transport,
                            lastCommand: controller.lastCommand?.description,
                            lastUnmapped: lastUnmapped?.description,
                            previewing: internalMode == .preview,
                            learning: learning,
                            realtimePriority: realtimeGranted,
                            output: output,
                            outputDescription: outputDescription,
                            intensity: controller.engine.velocityScale,
                            beatUnit: ts.beatUnit,
                            keyboardChannel: keyboard?.lowerChannel,
                            keyboardActive: keyboard?.hasActiveNotes ?? false,
                            keyboardIntensities: keyboard?.intensities ?? [:],
                            lastInstrumentCC: keyboard?.lastSwitchMessage?.description)
    }

    // MARK: - Configurazione

    /// Aggiorna brani, comandi e impostazioni. Se sta suonando, i nuovi brani diventano
    /// effettivi allo Stop, per non disturbare l'esecuzione.
    public func update(songs: [EngineSong], controlMap: ControlMap, outputChannel: Int,
                       settings: PlaybackController.Settings, keyboardRouting: KeyboardRoutingSettings? = nil) {
        lock.lock(); defer { lock.unlock() }
        controller.controlMap = controlMap
        controller.settings = settings
        controller.engine.outputChannel = LiveHost.channelIndex(outputChannel)
        controller.replaceSongs(songs)
        if let keyboardRouting {
            if keyboard == nil { keyboard = KeyboardRouter(settings: keyboardRouting) }
            keyboard?.configure(keyboardRouting, controlMap: controlMap)
        } else if keyboard != nil {
            silenceKeyboard()
            keyboard = nil
        }
    }

    /// Ricollega l'ingresso MIDI (nil = tutte le sorgenti).
    @discardableResult
    public func reconnect(inputFilter: String?) throws -> [String] {
        lock.lock(); defer { lock.unlock() }
        silenceKeyboard()
        self.inputFilter = inputFilter
        backend.disconnectAll()
        connected = try backend.connectSources(matching: inputFilter)
        return connected
    }

    /// Sceglie dove suonare la batteria. Restituisce la descrizione dell'uscita.
    @discardableResult
    public func configureOutput(_ output: SoundOutput, destinationFilter: String?) -> String {
        lock.lock(); defer { lock.unlock() }
        for m in controller.engine.panic() { route(m, at: 0) }
        self.output = output
        backend.sendsToVirtualSource = output == .virtualPort
        backend.setDestinations(matching: nil)
        if output != .builtInSynth, let old = synth {
            stopSynth(old)
            synth = nil
        }
        switch output {
        case .virtualPort:
            outputDescription = "Porta virtuale \"\(LiveHost.virtualPortName)\""
        case .midiDestination:
            let names = backend.setDestinations(matching: destinationFilter)
            outputDescription = names.isEmpty
                ? "Nessuna destinazione MIDI con nome \"\(destinationFilter ?? "")\""
                : names.joined(separator: ", ")
        case .builtInSynth:
            if synth == nil { synth = makeSynth() }
            outputDescription = synth == nil ? "Sintetizzatore di macOS non disponibile" : "Sintetizzatore di macOS"
        }
        return outputDescription
    }

    // MARK: - Comandi dall'interfaccia

    public func perform(_ action: ControlAction) {
        lock.lock(); defer { lock.unlock() }
        if action == .panic { silenceKeyboard() }
        controller.perform(action, now: HostClock.nowNanos())
    }

    /// Intensità dal vivo (0,5–2): moltiplica la forza dei colpi da qui in avanti.
    public func setIntensity(_ factor: Double) {
        lock.lock(); defer { lock.unlock() }
        controller.engine.velocityScale = min(2, max(0.5, factor))
    }

    public func setInstrumentIntensity(_ factor: Double, channel: Int) {
        lock.lock(); defer { lock.unlock() }
        for event in keyboard?.setIntensity(factor, channel: channel) ?? [] {
            backend.sendToVirtualSource(event)
        }
    }

    public var hasActiveKeyboardNotes: Bool {
        lock.lock(); defer { lock.unlock() }
        return keyboard?.hasActiveNotes ?? false
    }

    /// Emergenza: silenzio immediato. Ferma ascolto e clock interno; con la workstation il groove
    /// si ferma subito (il trasporto della workstation continua, un nuovo comando fa ripartire).
    public func panic() {
        lock.lock(); defer { lock.unlock() }
        silenceKeyboard()
        stopInternalLocked(now: HostClock.nowNanos())
        for m in controller.engine.silenceNow() { route(m, at: 0) }
    }

    /// Cambia il tempo del clock interno (o dell'ascolto) senza ricominciare.
    public func setInternalBPM(_ bpm: Double) {
        lock.lock(); defer { lock.unlock() }
        if let clock = internalClock { internalClock = clock.retimed(bpm: bpm) }
    }

    // MARK: - Clock interno

    /// Avvia il brano corrente con il clock interno (prova senza workstation). I comandi dalla workstation
    /// continuano a funzionare; clock e trasporto della workstation vengono ignorati.
    public func startInternalClock(bpm: Double) {
        lock.lock(); defer { lock.unlock() }
        let now = HostClock.nowNanos()
        stopInternalLocked(now: now)
        if controller.engine.isRunning { controller.handle(.stop, at: now, now: now) }
        internalMode = .transport
        controller.handle(.start, at: now, now: now)
        internalClock = ClockGenerator(bpm: bpm, startTime: now + 5_000_000)
    }

    public func stopInternalClock() {
        lock.lock(); defer { lock.unlock() }
        stopInternalLocked(now: HostClock.nowNanos())
    }

    /// Suona un groove in ripetizione al tempo indicato, senza la workstation.
    public func startPreview(groove: Groove, bpm: Double) {
        lock.lock(); defer { lock.unlock() }
        let now = HostClock.nowNanos()
        stopInternalLocked(now: now)
        if controller.engine.isRunning { controller.handle(.stop, at: now, now: now) }
        controller.engine.load(song: EngineSong(name: "Ascolto: \(groove.name)", timeSignature: groove.timeSignature,
                                                slots: [EngineSlot(name: groove.name, groove: groove)], autoStartSlot: 0))
        internalMode = .preview
        controller.handle(.start, at: now, now: now)
        internalClock = ClockGenerator(bpm: bpm, startTime: now + 5_000_000)
    }

    public func stopPreview() {
        lock.lock(); defer { lock.unlock() }
        guard internalMode == .preview else { return }
        stopInternalLocked(now: HostClock.nowNanos())
    }

    private func stopInternalLocked(now: UInt64) {
        guard internalMode != .none else { return }
        let wasPreview = internalMode == .preview
        internalClock = nil
        controller.handle(.stop, at: now, now: now)
        internalMode = .none
        if wasPreview, let i = controller.currentSongIndex { controller.selectSong(i) }
    }

    // MARK: - MIDI Learn

    /// Il prossimo Note On / CC / Program Change ricevuto viene passato a `handler`
    /// (sulla coda principale) invece di essere eseguito.
    public func learnNext(_ handler: @escaping (MIDIMessage) -> Void) {
        lock.lock(); defer { lock.unlock() }
        ccLearnCapture = nil
        learning = true
        controller.learnCapture = { [weak self] message in
            self?.learning = false
            DispatchQueue.main.async { handler(message) }
        }
    }

    /// Only CC is captured; playing notes and releasing held notes remain possible.
    public func learnNextCC(waitForRelease: Bool = false, _ handler: @escaping (MIDIMessage) -> Void) {
        lock.lock(); defer { lock.unlock() }
        controller.learnCapture = nil
        learning = true
        ccLearnWaitsForRelease = waitForRelease
        ccLearnCapture = handler
    }

    public func cancelLearn() {
        lock.lock(); defer { lock.unlock() }
        learning = false
        controller.learnCapture = nil
        ccLearnCapture = nil
    }

    // MARK: - Interni

    public func shutdown() {
        lock.lock()
        let wasRunning = keepRunning
        keepRunning = false
        if wasRunning {
            silenceKeyboard()
            for m in controller.engine.panic() { route(m, at: 0) }
        }
        if let s = synth { stopSynth(s) }
        synth = nil
        lock.unlock()
    }

    /// Invio verso l'uscita scelta. Chiamato con il lock acquisito.
    private func route(_ message: MIDIMessage, at time: UInt64) {
        switch output {
        case .virtualPort, .midiDestination:
            backend.send(message, atNanos: time)
        case .builtInSynth:
            sendToSynth(message, at: time)
        }
    }

    private func receive(_ message: MIDIMessage, at time: UInt64) {
        lock.lock(); defer { lock.unlock() }
        guard keepRunning else { return }
        if let suppressed = learnedCCAwaitingRelease, suppressed.matches(message),
           case let .controlChange(_, _, value) = message {
            if value < 64 { learnedCCAwaitingRelease = nil }
            return
        }
        if let capture = ccLearnCapture, case let .controlChange(_, _, value) = message {
            ccLearnCapture = nil
            learning = false
            if ccLearnWaitsForRelease && value >= 64 { learnedCCAwaitingRelease = InstrumentChannelSwitch.learn(from: message) }
            DispatchQueue.main.async { capture(message) }
            return
        }
        if controller.learnCapture != nil, ControlBinding.learn(from: message, action: .fill) != nil {
            if case let .noteOn(_, _, velocity) = message, velocity == 0 {
                // A zero-velocity Note On is a release, not a learn gesture.
            } else {
                controller.handle(message, at: time, now: HostClock.nowNanos())
                return
            }
        }
        if let keyboard {
            let result = keyboard.route(message, controlMap: controller.controlMap)
            for event in result.messages { backend.sendToVirtualSource(event) }
            guard result.forwardsToCommands else { return }
            if controller.controlMap.action(for: message) == .panic { silenceKeyboard() }
        }
        if internalMode != .none && LiveHost.isTransport(message) { return }
        controller.handle(message, at: time, now: HostClock.nowNanos())
    }

    private func silenceKeyboard() {
        for message in keyboard?.panic() ?? [] { backend.sendToVirtualSource(message) }
        learnedCCAwaitingRelease = nil
    }

    /// Un passo del thread di generazione; false = il thread deve terminare.
    private func step() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard keepRunning else { return false }
        let now = HostClock.nowNanos()
        if keyboard != nil, now - lastInputScan > 1_000_000_000 {
            lastInputScan = now
            if backend.hasDisconnectedSource {
                silenceKeyboard()
                backend.disconnectAll()
            }
            _ = try? backend.connectSources(matching: inputFilter)
            connected = backend.connectedSourceNames
        }
        if var clock = internalClock {
            let ticks = clock.ticks(upTo: now)
            internalClock = clock
            for t in ticks { controller.handle(.timingClock, at: t, now: now) }
        }
        controller.process(now: now)
        return true
    }

    private func startWorker() {
        let thread = Thread { [weak self] in
            let granted = RealtimeThread.promoteCurrentThread(periodNs: LiveHost.cycleNs,
                                                              computationNs: 100_000,
                                                              constraintNs: LiveHost.cycleNs)
            if let host = self {
                host.lock.lock()
                host.realtimeGranted = granted
                host.lock.unlock()
            }
            while true {
                guard let host = self, host.step() else { return }
                HostClock.wait(untilNanos: HostClock.nowNanos() + LiveHost.cycleNs)
            }
        }
        thread.name = "Disableton groove"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Periodo del thread di generazione.
    static let cycleNs: UInt64 = 500_000

    private static func channelIndex(_ channel: Int) -> UInt8 {
        UInt8(min(max(channel, 1), 16) - 1)
    }

    private static func isTransport(_ message: MIDIMessage) -> Bool {
        switch message {
        case .timingClock, .start, .continuePlayback, .stop, .songPosition: return true
        default: return false
        }
    }

    // MARK: - Sintetizzatore (facoltativo)

    private func makeSynth() -> AnyObject? {
        #if canImport(AVFoundation)
        return try? BuiltInSynth()
        #else
        return nil
        #endif
    }

    private func sendToSynth(_ message: MIDIMessage, at time: UInt64) {
        #if canImport(AVFoundation)
        (synth as? BuiltInSynth)?.send(message, atNanos: time)
        #endif
    }

    private func stopSynth(_ object: AnyObject) {
        #if canImport(AVFoundation)
        (object as? BuiltInSynth)?.stop()
        #endif
    }
}
#endif
