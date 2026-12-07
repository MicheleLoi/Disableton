import Foundation

/// Channels in saved settings and the UI are 1-based; MIDIMessage channels are 0-based.
public struct KeyboardRoutingSettings: Codable, Equatable, Sendable {
    public var commandBoundary: Int = 48
    public var splitEnabled: Bool = false
    public var splitPoint: Int = 72
    public var lowerChannel: Int = 1
    public static let transposeRange = -24...24
    public var lowerTranspose = 0
    public var upperTranspose = 0
    public var upperChannel: Int = 2
    public var channelSwitch: InstrumentChannelSwitch?

    public init() {}

    public var normalized: Self {
        var result = self
        result.commandBoundary = min(126, max(0, commandBoundary))
        result.splitPoint = min(127, max(result.commandBoundary + 1, splitPoint))
        result.lowerChannel = min(16, max(1, lowerChannel))
        result.upperChannel = min(16, max(1, upperChannel))
        result.lowerTranspose = min(Self.transposeRange.upperBound, max(Self.transposeRange.lowerBound, lowerTranspose))
        result.upperTranspose = min(Self.transposeRange.upperBound, max(Self.transposeRange.lowerBound, upperTranspose))
        result.channelSwitch = channelSwitch?.normalized
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case commandBoundary, splitEnabled, splitPoint, lowerChannel, upperChannel, lowerTranspose, upperTranspose, channelSwitch
    }

    private enum LegacyKeys: String, CodingKey { case upperOctaveDown }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commandBoundary = try c.decodeIfPresent(Int.self, forKey: .commandBoundary) ?? 48
        splitEnabled = try c.decodeIfPresent(Bool.self, forKey: .splitEnabled) ?? false
        splitPoint = try c.decodeIfPresent(Int.self, forKey: .splitPoint) ?? 72
        lowerChannel = try c.decodeIfPresent(Int.self, forKey: .lowerChannel) ?? 1
        lowerTranspose = try c.decodeIfPresent(Int.self, forKey: .lowerTranspose) ?? 0
        if let value = try c.decodeIfPresent(Int.self, forKey: .upperTranspose) {
            upperTranspose = value
        } else {
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            upperTranspose = (try legacy.decodeIfPresent(Bool.self, forKey: .upperOctaveDown) ?? false) ? -12 : 0
        }
        upperChannel = try c.decodeIfPresent(Int.self, forKey: .upperChannel) ?? 2
        channelSwitch = try c.decodeIfPresent(InstrumentChannelSwitch.self, forKey: .channelSwitch)
        self = normalized
    }
}

public struct InstrumentChannelSwitch: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case hold, instant }
    public var inputChannel: Int
    public var controller: Int
    public var targetChannel: Int
    public var mode: Mode

    public init(inputChannel: Int = 16, controller: Int = 80, targetChannel: Int = 2,
                mode: Mode = .hold) {
        self.inputChannel = inputChannel
        self.controller = controller
        self.targetChannel = targetChannel
        self.mode = mode
    }

    public var normalized: Self {
        Self(inputChannel: min(16, max(1, inputChannel)), controller: min(127, max(0, controller)),
             targetChannel: min(16, max(1, targetChannel)), mode: mode)
    }

    /// Old drum bindings keep priority, including CC releases and wildcard bindings.
    public func conflicts(with map: ControlMap) -> Bool {
        map.bindings.contains {
            $0.kind == .controlChange && $0.channel == inputChannel
                && ($0.number == nil || $0.number == controller)
        }
    }

    public func matches(_ message: MIDIMessage) -> Bool {
        guard case let .controlChange(ch, cc, _) = message else { return false }
        return Int(ch) + 1 == inputChannel && Int(cc) == controller
    }

    public static func learn(from message: MIDIMessage, targetChannel: Int = 2,
                             mode: Mode = .hold) -> Self? {
        guard case let .controlChange(ch, cc, _) = message else { return nil }
        return Self(inputChannel: Int(ch) + 1, controller: Int(cc), targetChannel: targetChannel, mode: mode)
    }
}

/// Live keyboard routing, independent of the drum transport. Serialize calls in the host.
public final class KeyboardRouter {
    public struct Result {
        public var messages: [MIDIMessage] = []
        public var forwardsToCommands = false
    }

    private struct Note: Hashable { var channel: UInt8; var number: UInt8 }
    private struct Voice {
        var destination: Note?
        var isLowerZone: Bool
        var command = false
        var output: UInt8? { destination?.channel }
    }

    /// MIDI values 1, 64 and 127 give 50%, 100% and 200% respectively.
    public static func instrumentFactor(_ value: UInt8) -> Double {
        value == 0 ? 0 : pow(2, (Double(value) - 64) / 63)
    }
    public private(set) var settings: KeyboardRoutingSettings
    public private(set) var switchActive = false
    public private(set) var lastSwitchMessage: MIDIMessage?
    public private(set) var intensities: [Int: Double] = [:]
    private var switchDown = false
    private var previousSwitchAwaitingRelease: InstrumentChannelSwitch?
    // Keep every press, even a command note: changing a split cannot retarget its release.
    private var pressed: [Note: [Voice]] = [:]
    private var sounding: [Note: Int] = [:]
    private var sustainedChannels: [UInt8: Set<UInt8>] = [:]
    private var sustain: [UInt8: UInt8] = [:]
    private var bends: [UInt8: UInt16] = [:]
    private var bentChannels: [UInt8: Set<UInt8>] = [:]
    private var usedChannels = Set<UInt8>()

    public init(settings: KeyboardRoutingSettings = KeyboardRoutingSettings()) {
        self.settings = settings.normalized
    }

    public var lowerChannel: Int {
        switchActive ? (settings.channelSwitch?.targetChannel ?? settings.lowerChannel) : settings.lowerChannel
    }

    public var hasActiveNotes: Bool {
        !sounding.isEmpty || sustainedChannels.values.contains { !$0.isEmpty }
    }

    @discardableResult
    public func setIntensity(_ factor: Double, channel: Int) -> [MIDIMessage] {
        guard (1...16).contains(channel), factor.isFinite else { return [] }
        intensities[channel] = factor == 0 ? 0 : min(2, max(0.5, factor))
        let output = UInt8(channel - 1)
        guard factor == 0, sustainedChannels.values.contains(where: { $0.contains(output) }) else { return [] }
        for input in Array(sustainedChannels.keys) {
            sustainedChannels[input]?.remove(output)
        }
        return [.controlChange(channel: output, controller: 64, value: 0)]
    }

    public func configure(_ newSettings: KeyboardRoutingSettings, controlMap: ControlMap) {
        let next = newSettings.normalized
        if next.channelSwitch?.inputChannel != settings.channelSwitch?.inputChannel
            || next.channelSwitch?.controller != settings.channelSwitch?.controller {
            if switchDown { previousSwitchAwaitingRelease = settings.channelSwitch }
            switchDown = false
        }
        if next.lowerChannel != settings.lowerChannel || next.channelSwitch != settings.channelSwitch
            || next.channelSwitch?.conflicts(with: controlMap) == true {
            switchActive = false
        }
        settings = next
    }

    public func route(_ message: MIDIMessage, controlMap: ControlMap = .default) -> Result {
        switch message {
        case let .noteOn(ch, note, velocity) where velocity > 0:
            let input = Note(channel: ch, number: note)
            guard Int(note) >= settings.commandBoundary else {
                pressed[input, default: []].append(Voice(destination: nil, isLowerZone: false, command: true))
                return Result(forwardsToCommands: true)
            }
            let isLowerZone = !settings.splitEnabled || Int(note) < settings.splitPoint
            let output = UInt8((isLowerZone ? lowerChannel : settings.upperChannel) - 1)
            let factor = intensities[Int(output) + 1] ?? 1
            let pitch = Int(note) + (isLowerZone ? settings.lowerTranspose : settings.upperTranspose)
            guard factor > 0, (0...127).contains(pitch) else {
                pressed[input, default: []].append(Voice(destination: nil, isLowerZone: isLowerZone))
                return Result()
            }
            let number = UInt8(pitch)
            let destination = Note(channel: output, number: number)
            pressed[input, default: []].append(Voice(destination: destination, isLowerZone: isLowerZone))
            sounding[destination, default: 0] += 1
            usedChannels.insert(output)
            var messages: [MIDIMessage] = []
            if isLowerZone, let value = sustain[ch], value >= 64,
               !sustainedChannels[ch, default: []].contains(output) {
                messages.append(.controlChange(channel: output, controller: 64, value: value))
                sustainedChannels[ch, default: []].insert(output)
            }
            if !settings.splitEnabled || !isLowerZone, let value = bends[ch] {
                messages.append(.pitchBend(channel: output, value: value))
                if value != 8192 { bentChannels[ch, default: []].insert(output) }
            }
            let scaled = UInt8(min(127, max(1, Int((Double(velocity) * factor).rounded()))))
            messages.append(.noteOn(channel: output, note: number, velocity: scaled))
            return Result(messages: messages)
        case let .noteOff(ch, note, velocity), let .noteOn(ch, note, velocity):
            let input = Note(channel: ch, number: note)
            guard var voices = pressed[input], !voices.isEmpty else { return Result() }
            let voice = voices.removeFirst()
            pressed[input] = voices.isEmpty ? nil : voices
            guard let destination = voice.destination else { return Result(forwardsToCommands: voice.command) }
            let count = max(0, (sounding[destination] ?? 1) - 1)
            sounding[destination] = count == 0 ? nil : count
            return Result(messages: count == 0 ? [.noteOff(channel: destination.channel, note: destination.number, velocity: velocity)] : [])
        case let .polyPressure(ch, note, pressure):
            let notes = Set(pressed[Note(channel: ch, number: note), default: []].compactMap { $0.destination })
            return Result(messages: notes.sorted { ($0.channel, $0.number) < ($1.channel, $1.number) }
                .map { .polyPressure(channel: $0.channel, note: $0.number, pressure: pressure) })
        case let .controlChange(ch, cc, value):
            if let previous = previousSwitchAwaitingRelease, previous.matches(message) {
                if value < 64 { previousSwitchAwaitingRelease = nil }
                return Result()
            }
            if let output = controlMap.instrumentIntensityChannel(for: message) {
                let releases = setIntensity(Self.instrumentFactor(value), channel: output)
                return Result(messages: releases + releaseReservedSustain(channel: ch, controller: cc, value: value))
            }
            if controlMap.bindings.contains(where: {
                $0.kind == .controlChange && $0.channel == Int(ch) + 1 && ($0.number == nil || $0.number == Int(cc))
            }) {
                if settings.channelSwitch?.matches(message) == true { switchActive = false; switchDown = false }
                return Result(messages: releaseReservedSustain(channel: ch, controller: cc, value: value), forwardsToCommands: true)
            }
            if let binding = settings.channelSwitch, binding.matches(message) {
                lastSwitchMessage = message
                let down = value >= 64
                if binding.mode == .instant { switchActive = down }
                else if down && !switchDown { switchActive.toggle() }
                switchDown = down
                return Result(messages: releaseReservedSustain(channel: ch, controller: cc, value: value))
            }
            if cc == 120 || cc == 123 { return Result(messages: panic()) }
            // With a split, parameter CCs (including mod wheel) belong to the upper
            // instrument; sustain belongs to lower voices, including previous ones.
            var channels: Set<UInt8>
            if cc == 64 { channels = sustainDestinations(for: ch) }
            else if cc == 121 { channels = destinations(for: ch).union(bentChannels[ch, default: []]) }
            else { channels = [UInt8((settings.splitEnabled ? settings.upperChannel : lowerChannel) - 1)] }
            channels = channels.filter { intensities[Int($0) + 1] != 0 }
            usedChannels.formUnion(channels)
            if cc == 64 {
                sustain[ch] = value
                sustainedChannels[ch] = value >= 64 ? channels : nil
            } else if cc == 121 {
                sustain[ch] = nil
                sustainedChannels[ch] = nil
                bends[ch] = nil
                bentChannels[ch]?.subtract(channels)
            }
            return Result(messages: channels.sorted().map { .controlChange(channel: $0, controller: cc, value: value) })
        case let .pitchBend(ch, value):
            bends[ch] = value
            var channels = pitchBendDestinations(for: ch)
            if value == 8192 {
                // A split/channel edit while bending must not leave the old synth detuned.
                channels.formUnion(bentChannels.removeValue(forKey: ch) ?? [])
            } else {
                bentChannels[ch, default: []].formUnion(channels)
            }
            usedChannels.formUnion(channels)
            return Result(messages: channels.sorted().map { .pitchBend(channel: $0, value: value) })
        case let .channelPressure(ch, pressure):
            let channels = destinations(for: ch)
            usedChannels.formUnion(channels)
            return Result(messages: channels.sorted().map { .channelPressure(channel: $0, pressure: pressure) })
        case .systemReset:
            return Result(messages: panic(), forwardsToCommands: true)
        case .programChange, .timingClock, .start, .stop, .continuePlayback, .songPosition, .songSelect:
            // Program Change retains existing drum commands, never selects keyboard instruments.
            return Result(forwardsToCommands: true)
        default:
            return Result()
        }
    }

    private func destinations(for inputChannel: UInt8) -> Set<UInt8> {
        var channels: Set<UInt8> = [UInt8(lowerChannel - 1)]
        if settings.splitEnabled { channels.insert(UInt8(settings.upperChannel - 1)) }
        for (note, voices) in pressed where note.channel == inputChannel {
            channels.formUnion(voices.compactMap { $0.output })
        }
        channels.formUnion(sustainedChannels[inputChannel, default: []])
        return channels
    }

    private func sustainDestinations(for inputChannel: UInt8) -> Set<UInt8> {
        var channels: Set<UInt8> = [UInt8(lowerChannel - 1)]
        for (note, voices) in pressed where note.channel == inputChannel {
            channels.formUnion(voices.filter { $0.isLowerZone }.compactMap { $0.output })
        }
        channels.formUnion(sustainedChannels[inputChannel, default: []])
        return channels
    }

    private func pitchBendDestinations(for inputChannel: UInt8) -> Set<UInt8> {
        guard settings.splitEnabled else { return destinations(for: inputChannel) }
        var channels: Set<UInt8> = [UInt8(settings.upperChannel - 1)]
        for (note, voices) in pressed where note.channel == inputChannel {
            channels.formUnion(voices.filter { !$0.isLowerZone }.compactMap { $0.output })
        }
        return channels
    }

    /// A pedal may have become a command while it was down. Its release must still reach
    /// instruments that already received sustain, without forwarding new command gestures.
    private func releaseReservedSustain(channel: UInt8, controller: UInt8, value: UInt8) -> [MIDIMessage] {
        guard controller == 64, value < 64 else { return [] }
        let channels = sustainedChannels.removeValue(forKey: channel) ?? []
        sustain[channel] = nil
        return channels.sorted().map { .controlChange(channel: $0, controller: 64, value: value) }
    }

    /// Release every output used by the keyboard. Called for Panic, disconnection and shutdown.
    public func panic() -> [MIDIMessage] {
        var messages = sounding.keys.sorted {
            $0.channel == $1.channel ? $0.number < $1.number : $0.channel < $1.channel
        }.map { MIDIMessage.noteOff(channel: $0.channel, note: $0.number, velocity: 0) }
        for channel in usedChannels.sorted() {
            messages += [.controlChange(channel: channel, controller: 64, value: 0),
                         .controlChange(channel: channel, controller: 123, value: 0),
                         .pitchBend(channel: channel, value: 8192)]
        }
        pressed.removeAll(); sounding.removeAll(); sustainedChannels.removeAll()
        sustain.removeAll(); bends.removeAll(); bentChannels.removeAll(); usedChannels.removeAll()
        switchActive = false; switchDown = false
        previousSwitchAwaitingRelease = nil
        return messages
    }
}
