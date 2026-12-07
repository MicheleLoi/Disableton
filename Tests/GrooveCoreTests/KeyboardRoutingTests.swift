import XCTest
@testable import GrooveCore

final class KeyboardRoutingTests: XCTestCase {
    private func on(_ note: UInt8, _ channel: UInt8 = 0, _ velocity: UInt8 = 100) -> MIDIMessage {
        .noteOn(channel: channel, note: note, velocity: velocity)
    }
    private func off(_ note: UInt8, _ channel: UInt8 = 0) -> MIDIMessage {
        .noteOff(channel: channel, note: note, velocity: 0)
    }
    private func cc(_ number: UInt8, _ value: UInt8, _ channel: UInt8 = 0) -> MIDIMessage {
        .controlChange(channel: channel, controller: number, value: value)
    }
    private func settings(split: Bool = false, mode: InstrumentChannelSwitch.Mode = .hold) -> KeyboardRoutingSettings {
        var s = KeyboardRoutingSettings()
        s.splitEnabled = split
        s.channelSwitch = InstrumentChannelSwitch(inputChannel: 1, mode: mode)
        return s
    }

    func testDefaultBoundaryAndUnsplitKeyboardWithoutTransport() {
        let router = KeyboardRouter()
        let command = router.route(on(47, 15))
        XCTAssertTrue(command.forwardsToCommands)
        XCTAssertTrue(command.messages.isEmpty)
        XCTAssertEqual(router.route(on(48, 15)).messages, [on(48)])
        XCTAssertEqual(router.route(on(72, 15)).messages, [on(72)])
        XCTAssertFalse(router.route(on(60)).forwardsToCommands)
    }

    func testNewSwitchUsesCommandChannel16AndLearnCanOverrideIt() {
        var s = KeyboardRoutingSettings()
        s.channelSwitch = InstrumentChannelSwitch()
        let router = KeyboardRouter(settings: s)
        XCTAssertEqual(s.channelSwitch?.inputChannel, 16)
        XCTAssertEqual(router.route(cc(80, 127)).messages, [cc(80, 127)])
        XCTAssertEqual(router.lowerChannel, 1)
        XCTAssertTrue(router.route(cc(80, 127, 15)).messages.isEmpty)
        XCTAssertEqual(router.lowerChannel, 2)
        XCTAssertEqual(InstrumentChannelSwitch.learn(from: cc(82, 127, 3))?.inputChannel, 4)
    }

    func testFreeCCAndModWheelStayOnUpperZoneInHoldAndInstant() {
        for mode in InstrumentChannelSwitch.Mode.allCases {
            var s = settings(split: true, mode: mode)
            s.upperChannel = 3; s.channelSwitch?.inputChannel = 16
            let router = KeyboardRouter(settings: s)
            _ = router.route(on(60)); _ = router.route(on(72))
            XCTAssertEqual(router.route(cc(74, 100)).messages, [cc(74, 100, 2)])
            XCTAssertTrue(router.route(cc(80, 127, 15)).messages.isEmpty)
            _ = router.route(on(62))
            // Changing the lower instrument never redirects the upper zone's controls.
            for value: UInt8 in [0, 63, 64, 127] {
                let result = router.route(cc(74, value, 7))
                XCTAssertEqual(result.messages, [cc(74, value, 2)])
                XCTAssertFalse(result.forwardsToCommands)
            }
            _ = router.route(cc(80, 0, 15))
            if mode == .hold { _ = router.route(cc(80, 127, 15)) }
            XCTAssertEqual(router.route(cc(1, 127, 15)).messages, [cc(1, 127, 2)])
            XCTAssertEqual(router.route(cc(1, 0, 15)).messages, [cc(1, 0, 2)])
            XCTAssertEqual(router.route(off(62)).messages, [off(62, 1)])
            XCTAssertEqual(router.route(off(60)).messages, [off(60)])
            XCTAssertEqual(router.route(off(72)).messages, [off(72, 2)])
        }
    }

    func testFreeCCFollowsUpperChannelWithSplitAndSelectedChannelWithoutSplit() {
        for split in [false, true] {
            var s = settings(split: split)
            s.lowerChannel = 4; s.upperChannel = 3
            let router = KeyboardRouter(settings: s)
            _ = router.route(on(60))
            s.lowerChannel = 12
            router.configure(s, controlMap: .default)
            XCTAssertEqual(router.route(cc(11, 80)).messages, [cc(11, 80, split ? 2 : 11)])
            s.upperChannel = 5
            router.configure(s, controlMap: .default)
            XCTAssertEqual(router.route(cc(11, 0)).messages, [cc(11, 0, split ? 4 : 11)])
            XCTAssertEqual(router.route(off(60)).messages, [off(60, 3)])
        }
    }

    func testCommandAssignmentsTakePrecedenceOverInstrumentModulation() {
        var s = settings(split: true)
        s.lowerChannel = 4; s.upperChannel = 3; s.channelSwitch?.inputChannel = 16
        let router = KeyboardRouter(settings: s)
        let map = ControlMap(bindings: [
            ControlBinding(kind: .controlChange, channel: 16, number: 74, action: .fill),
            ControlBinding(kind: .controlChange, channel: 16, number: 20, action: .instrumentIntensity(3))
        ])
        for value: UInt8 in [127, 0] {
            let command = router.route(cc(74, value, 15), controlMap: map)
            XCTAssertTrue(command.forwardsToCommands)
            XCTAssertTrue(command.messages.isEmpty)
            XCTAssertTrue(router.route(cc(20, value, 15), controlMap: map).messages.isEmpty)
            // The same CC number on another input channel has no command assignment.
            XCTAssertEqual(router.route(cc(74, value), controlMap: map).messages, value == 0 ? [] : [cc(74, value, 2)])
        }
        XCTAssertTrue(router.route(cc(80, 127, 15), controlMap: map).messages.isEmpty)
        XCTAssertTrue(router.route(cc(74, 100), controlMap: map).messages.isEmpty)
        XCTAssertEqual(router.intensities[3], 0)
    }

    func testSustainOnlyReachesLowerVoicesAndResetStillReachesAllInstruments() {
        var s = settings(split: true); s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        _ = router.route(on(60)); _ = router.route(on(72))
        XCTAssertEqual(router.route(cc(64, 127)).messages, [cc(64, 127)])
        XCTAssertEqual(router.route(on(74)).messages, [on(74, 2)])
        _ = router.route(off(74)); _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(on(62)).messages, [cc(64, 127, 1), on(62, 1)])
        XCTAssertEqual(router.route(cc(74, 100)).messages, [cc(74, 100, 2)])
        XCTAssertEqual(router.route(cc(64, 0)).messages, [cc(64, 0), cc(64, 0, 1)])
        XCTAssertEqual(router.route(cc(121, 0)).messages, [cc(121, 0), cc(121, 0, 1), cc(121, 0, 2)])
        _ = router.route(off(60)); _ = router.route(off(62)); _ = router.route(off(72))
        XCTAssertFalse(router.hasActiveNotes)
    }

    func testMovingSplitWhilePedalIsDownDoesNotSustainNewUpperNotes() {
        var s = settings(split: true); s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        _ = router.route(on(60)); _ = router.route(cc(64, 127)); _ = router.route(off(60))
        s.splitPoint = 60; s.lowerChannel = 4
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(on(60)).messages, [on(60, 2)])
        XCTAssertEqual(router.route(cc(64, 0)).messages, [cc(64, 0), cc(64, 0, 3)])
        XCTAssertEqual(router.route(off(60)).messages, [off(60, 2)])
        XCTAssertFalse(router.hasActiveNotes)
    }

    func testC5SplitAndIndependentChannels() {
        let router = KeyboardRouter(settings: settings(split: true))
        XCTAssertEqual(router.route(on(71)).messages, [on(71)])
        XCTAssertEqual(router.route(on(72)).messages, [on(72, 1)])
        XCTAssertEqual(router.route(on(127)).messages, [on(127, 1)])
    }

    func testMovedBoundariesAndChannel16() {
        var s = settings(split: true)
        s.commandBoundary = 36; s.splitPoint = 60; s.lowerChannel = 16; s.upperChannel = 7
        let router = KeyboardRouter(settings: s)
        XCTAssertTrue(router.route(on(35)).messages.isEmpty)
        XCTAssertEqual(router.route(on(36)).messages, [on(36, 15)])
        XCTAssertEqual(router.route(on(59)).messages, [on(59, 15)])
        XCTAssertEqual(router.route(on(60)).messages, [on(60, 6)])
    }

    func testHoldTogglesOnlyOnRisingEdgesAndOnlyLowerZone() {
        var s = settings(split: true)
        s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        XCTAssertTrue(router.route(cc(80, 127)).messages.isEmpty)
        XCTAssertEqual(router.lowerChannel, 2)
        _ = router.route(cc(80, 90)); _ = router.route(cc(80, 127))
        XCTAssertEqual(router.lowerChannel, 2)
        _ = router.route(cc(80, 0))
        XCTAssertEqual(router.lowerChannel, 2)
        XCTAssertEqual(router.route(on(60)).messages, [on(60, 1)])
        XCTAssertEqual(router.route(on(72)).messages, [on(72, 2)])
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.lowerChannel, 1)
    }

    func testInstantReturnsToSelectedBaseOnRelease() {
        var s = settings(mode: .instant)
        s.lowerChannel = 4; s.channelSwitch?.targetChannel = 12
        let router = KeyboardRouter(settings: s)
        _ = router.route(cc(80, 0))
        XCTAssertEqual(router.lowerChannel, 4)
        _ = router.route(cc(80, 64))
        XCTAssertEqual(router.lowerChannel, 12)
        _ = router.route(cc(80, 63))
        XCTAssertEqual(router.lowerChannel, 4)
    }

    func testCCValuesNeverSelectSixteenChannelsAndWrongInputDoesNotSwitch() {
        let router = KeyboardRouter(settings: settings())
        for value in UInt8(0)...UInt8(127) { _ = router.route(cc(80, value)) }
        XCTAssertEqual(router.lowerChannel, 2)
        _ = router.route(cc(80, 0, 3)); _ = router.route(cc(80, 127, 3))
        XCTAssertEqual(router.lowerChannel, 2)
        let result = router.route(.programChange(channel: 15, program: 8))
        XCTAssertTrue(result.forwardsToCommands)
        XCTAssertTrue(result.messages.isEmpty)
        XCTAssertEqual(router.lowerChannel, 2)
    }

    func testHeldNotesReleaseOnOriginalChannelsAcrossSwitch() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60))
        _ = router.route(cc(80, 127))
        _ = router.route(on(62))
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
        XCTAssertEqual(router.route(off(62)).messages, [off(62, 1)])
        XCTAssertFalse(router.hasActiveNotes)
    }

    func testSplitEditsDoNotLosePlayableOrCommandReleases() {
        let router = KeyboardRouter()
        _ = router.route(on(47)); _ = router.route(on(60))
        var s = settings(split: true)
        s.commandBoundary = 36; s.splitPoint = 55
        router.configure(s, controlMap: .default)
        XCTAssertTrue(router.route(off(47)).messages.isEmpty)
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
        _ = router.route(on(60))
        s.commandBoundary = 65
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(off(60)).messages, [off(60, 1)])
    }

    func testVelocityZeroReleasesAndUnknownReleaseDoesNotAffectOtherInstrument() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60))
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(on(60, 0, 0)).messages, [off(60)])
        XCTAssertTrue(router.route(off(60)).messages.isEmpty)
    }

    func testOverlappingInputNotesDoNotCutOffEachOther() {
        let router = KeyboardRouter()
        _ = router.route(on(60, 0)); _ = router.route(on(60, 1))
        XCTAssertTrue(router.route(off(60, 0)).messages.isEmpty)
        XCTAssertEqual(router.route(off(60, 1)).messages, [off(60)])
    }

    func testRepeatedNoteIsReleasedInOrderAcrossChannelChange() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60)); _ = router.route(cc(80, 127)); _ = router.route(on(60))
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
        XCTAssertEqual(router.route(off(60)).messages, [off(60, 1)])
    }

    func testSustainFollowsNewNotesAndReleasesOldInstrument() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60)); _ = router.route(cc(64, 127)); _ = router.route(off(60))
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(on(62)).messages, [cc(64, 127, 1), on(62, 1)])
        XCTAssertEqual(Set(router.route(cc(64, 0)).messages), Set([cc(64, 0), cc(64, 0, 1)]))
        _ = router.route(off(62))
        XCTAssertFalse(router.hasActiveNotes)
    }

    func testSustainReleaseAfterManualChannelChangeWithNoNewNotes() {
        let router = KeyboardRouter()
        _ = router.route(cc(64, 127)); _ = router.route(on(60)); _ = router.route(off(60))
        var s = KeyboardRoutingSettings(); s.lowerChannel = 8
        router.configure(s, controlMap: .default)
        XCTAssertEqual(Set(router.route(cc(64, 0)).messages), Set([cc(64, 0), cc(64, 0, 7)]))
        XCTAssertFalse(router.hasActiveNotes)
    }

    func testPitchBendPressureAndPolyPressureReachHeldVoices() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60)); _ = router.route(cc(80, 127))
        XCTAssertEqual(Set(router.route(.pitchBend(channel: 0, value: 9000)).messages),
                       Set([.pitchBend(channel: 0, value: 9000), .pitchBend(channel: 1, value: 9000)]))
        XCTAssertEqual(router.route(.polyPressure(channel: 0, note: 60, pressure: 30)).messages,
                       [.polyPressure(channel: 0, note: 60, pressure: 30)])
        XCTAssertEqual(router.route(on(62)).messages, [.pitchBend(channel: 1, value: 9000), on(62, 1)])
        XCTAssertEqual(router.route(.channelPressure(channel: 0, pressure: 20)).messages.count, 2)
    }

    func testSplitPitchBendOnlyReachesUpperVoicesAndAftertouchIsUnchanged() {
        var s = settings(split: true); s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        _ = router.route(on(60)); _ = router.route(on(72)); _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 9000)).messages,
                       [.pitchBend(channel: 2, value: 9000)])
        XCTAssertEqual(router.route(on(62)).messages, [on(62, 1)])
        XCTAssertEqual(router.route(on(74)).messages, [.pitchBend(channel: 2, value: 9000), on(74, 2)])
        XCTAssertEqual(router.route(.polyPressure(channel: 0, note: 60, pressure: 30)).messages,
                       [.polyPressure(channel: 0, note: 60, pressure: 30)])
        XCTAssertEqual(router.route(.channelPressure(channel: 0, pressure: 20)).messages,
                       [.channelPressure(channel: 0, pressure: 20), .channelPressure(channel: 1, pressure: 20),
                        .channelPressure(channel: 2, pressure: 20)])
        s.upperChannel = 5
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 8192)).messages,
                       [.pitchBend(channel: 2, value: 8192), .pitchBend(channel: 4, value: 8192)])
    }

    func testCenteringBendAfterSplitOrChannelEditRestoresPreviousInstruments() {
        var s = settings(); s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 9000)).messages,
                       [.pitchBend(channel: 0, value: 9000)])
        s.splitEnabled = true
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 10000)).messages,
                       [.pitchBend(channel: 2, value: 10000)])
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 8192)).messages,
                       [.pitchBend(channel: 0, value: 8192), .pitchBend(channel: 2, value: 8192)])
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 9000)).messages,
                       [.pitchBend(channel: 2, value: 9000)])
        s.upperChannel = 5
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(cc(121, 0)).messages, [cc(121, 0), cc(121, 0, 2), cc(121, 0, 4)])
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 8192)).messages,
                       [.pitchBend(channel: 4, value: 8192)])
    }

    func testCommandCCConflictIncludesReleaseAndWildcard() {
        let router = KeyboardRouter(settings: settings())
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 1, number: nil, action: .fill)])
        XCTAssertTrue(settings().channelSwitch!.conflicts(with: map))
        for value: UInt8 in [127, 0] {
            let result = router.route(cc(80, value), controlMap: map)
            XCTAssertTrue(result.forwardsToCommands)
            XCTAssertTrue(result.messages.isEmpty)
        }
        XCTAssertEqual(router.lowerChannel, 1)
    }

    func testCommandSustainIsNotForwardedToInstruments() {
        let router = KeyboardRouter()
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 1, number: 64, action: .fill)])
        XCTAssertTrue(router.route(cc(64, 127), controlMap: map).messages.isEmpty)
        XCTAssertEqual(router.route(on(60), controlMap: map).messages, [on(60)])
    }

    func testPanicReleasesAllUsedChannelsAndResetsSwitch() {
        let router = KeyboardRouter(settings: settings())
        _ = router.route(on(60)); _ = router.route(cc(64, 127)); _ = router.route(cc(80, 127)); _ = router.route(on(62))
        let messages = router.panic()
        XCTAssertTrue(messages.contains(off(60)))
        XCTAssertTrue(messages.contains(off(62, 1)))
        XCTAssertTrue(messages.contains(cc(64, 0)))
        XCTAssertTrue(messages.contains(cc(64, 0, 1)))
        XCTAssertFalse(router.hasActiveNotes)
        XCTAssertEqual(router.lowerChannel, 1)
        XCTAssertTrue(router.panic().isEmpty)
        XCTAssertTrue(router.route(off(62)).messages.isEmpty)
    }

    func testSystemResetAndAllNotesOffCleanUp() {
        for message in [MIDIMessage.systemReset, cc(123, 0), cc(120, 0)] {
            let router = KeyboardRouter()
            _ = router.route(on(60))
            XCTAssertTrue(router.route(message).messages.contains(off(60)))
            XCTAssertFalse(router.hasActiveNotes)
        }
    }

    func testLearnAcceptsOnlyCCAndKeepsModeAndTarget() {
        XCTAssertNil(InstrumentChannelSwitch.learn(from: on(60)))
        XCTAssertNil(InstrumentChannelSwitch.learn(from: .programChange(channel: 0, program: 2)))
        let learned = InstrumentChannelSwitch.learn(from: cc(82, 0, 15), targetChannel: 5, mode: .instant)
        XCTAssertEqual(learned, InstrumentChannelSwitch(inputChannel: 16, controller: 82, targetChannel: 5, mode: .instant))
    }

    func testEditingBaseChannelDoesNotTreatRepeatedHighCCAsAnotherPress() {
        var s = settings()
        let router = KeyboardRouter(settings: s)
        _ = router.route(cc(80, 127))
        s.lowerChannel = 5
        router.configure(s, controlMap: .default)
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.lowerChannel, 5)
        _ = router.route(cc(80, 0)); _ = router.route(cc(80, 127))
        XCTAssertEqual(router.lowerChannel, 2)
    }

    func testRemovingButtonWhilePressedConsumesItsRelease() {
        var s = settings()
        let router = KeyboardRouter(settings: s)
        _ = router.route(cc(80, 127))
        s.channelSwitch = nil
        router.configure(s, controlMap: .default)
        XCTAssertTrue(router.route(cc(80, 127)).messages.isEmpty)
        XCTAssertTrue(router.route(cc(80, 0)).messages.isEmpty)
        XCTAssertEqual(router.lowerChannel, 1)
    }

    func testPedalAssignedToCommandWhileDownStillReleasesOldSustain() {
        let router = KeyboardRouter()
        _ = router.route(on(60)); _ = router.route(cc(64, 127)); _ = router.route(off(60))
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 1, number: 64, action: .fill)])
        let result = router.route(cc(64, 0), controlMap: map)
        XCTAssertTrue(result.forwardsToCommands)
        XCTAssertEqual(result.messages, [cc(64, 0)])
        XCTAssertFalse(router.hasActiveNotes)
        XCTAssertTrue(router.route(cc(64, 127), controlMap: map).messages.isEmpty)
    }

    func testExistingLibrariesLoadAndNewSettingsRoundTrip() throws {
        let decoder = JSONDecoder()
        let old = try decoder.decode(Library.self, from: Data("{\"performance\":{\"internalBPM\":87}}".utf8))
        XCTAssertEqual(old.performance.internalBPM, 87)
        XCTAssertEqual(old.performance.keyboardRouting, KeyboardRoutingSettings())
        var edited = old
        edited.performance.keyboardRouting = settings(split: true, mode: .instant)
        edited.controlMap.bindings.append(ControlBinding(kind: .controlChange, channel: 1, number: 20, action: .instrumentIntensity(2)))
        XCTAssertEqual(try decoder.decode(Library.self, from: JSONEncoder().encode(edited)), edited)
    }

    func testIncompleteAndOutOfRangeSettingsAreNormalized() throws {
        let data = Data("{\"commandBoundary\":200,\"splitPoint\":-1,\"lowerChannel\":0,\"upperChannel\":90}".utf8)
        let s = try JSONDecoder().decode(KeyboardRoutingSettings.self, from: data)
        XCTAssertEqual(s.commandBoundary, 126); XCTAssertEqual(s.splitPoint, 127)
        XCTAssertEqual(s.lowerChannel, 1); XCTAssertEqual(s.upperChannel, 16)
        XCTAssertFalse(s.splitEnabled)
    }

    func testIndependentInstrumentVolumesAndVelocityClamping() {
        var s = settings(split: true); s.upperChannel = 3
        let router = KeyboardRouter(settings: s)
        router.setIntensity(0.5, channel: 1)
        router.setIntensity(1.5, channel: 2)
        router.setIntensity(2, channel: 3)
        XCTAssertEqual(router.route(on(60)).messages, [on(60, 0, 50)])
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(on(61, 0, 40)).messages, [on(61, 1, 60)])
        XCTAssertEqual(router.route(on(72)).messages, [on(72, 2, 127)])
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
        router.setIntensity(0.5, channel: 2)
        XCTAssertEqual(router.route(on(62, 0, 1)).messages, [on(62, 1, 1)])
    }

    func testSilentPressCannotReleaseLaterNoteAndSustainStillWorks() {
        let router = KeyboardRouter()
        _ = router.route(on(60))
        _ = router.route(cc(64, 127))
        XCTAssertEqual(router.setIntensity(0, channel: 1), [cc(64, 0)])
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
        XCTAssertTrue(router.route(cc(74, 91)).messages.isEmpty)
        let bend = MIDIMessage.pitchBend(channel: 0, value: 9100)
        XCTAssertEqual(router.route(bend).messages, [bend])
        XCTAssertTrue(router.route(cc(64, 0)).messages.isEmpty)
        _ = router.route(.pitchBend(channel: 0, value: 8192))
        XCTAssertTrue(router.route(on(60)).messages.isEmpty)
        router.setIntensity(1, channel: 1)
        XCTAssertEqual(router.route(cc(74, 91)).messages, [cc(74, 91)])
        XCTAssertEqual(router.route(on(60)).messages.last, on(60))
        let silentRelease = router.route(off(60))
        XCTAssertTrue(silentRelease.messages.isEmpty)
        XCTAssertFalse(silentRelease.forwardsToCommands)
        XCTAssertEqual(router.route(off(60)).messages, [off(60)])
    }

    func testLearnedVolumeGatesOnlyItsSplitDestination() {
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 1, number: 20, action: .instrumentIntensity(2))])
        let router = KeyboardRouter(settings: settings(split: true))
        _ = router.route(cc(20, 0), controlMap: map)
        XCTAssertTrue(router.route(cc(1, 100)).messages.isEmpty)
        XCTAssertEqual(router.route(cc(64, 127)).messages, [cc(64, 127)])
        XCTAssertEqual(router.route(.pitchBend(channel: 0, value: 9000)).messages,
                       [.pitchBend(channel: 1, value: 9000)])
        _ = router.route(cc(20, 1), controlMap: map)
        XCTAssertEqual(router.route(cc(1, 100)).messages, [cc(1, 100, 1)])
    }

    func testTransposeByZoneSwitchAndUnsplitKeyboard() {
        var s = settings(split: true)
        s.lowerTranspose = 12
        s.upperTranspose = 7
        let router = KeyboardRouter(settings: s)
        XCTAssertEqual(router.route(on(71)).messages, [on(83)])
        XCTAssertEqual(router.route(on(72)).messages, [on(79, 1)])
        XCTAssertTrue(router.route(on(121)).messages.isEmpty)
        _ = router.route(cc(80, 127))
        XCTAssertEqual(router.route(on(60)).messages, [on(72, 1)])
        s.splitEnabled = false
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(on(80)).messages, [on(92, 1)])
        XCTAssertEqual(router.route(off(71)).messages, [off(83)])
        XCTAssertEqual(router.route(off(72)).messages, [off(79, 1)])
    }

    func testLegacyAndCurrentTransposeSettings() throws {
        for (json, expected) in [(#"{"upperOctaveDown":true}"#, -12),
                                 (#"{"upperOctaveDown":false}"#, 0), ("{}", 0),
                                 (#"{"upperOctaveDown":true,"upperTranspose":7}"#, 7)] {
            let s = try JSONDecoder().decode(KeyboardRoutingSettings.self, from: Data(json.utf8))
            XCTAssertEqual(s.upperTranspose, expected)
            XCTAssertEqual(s.lowerTranspose, 0)
            XCTAssertEqual(try JSONDecoder().decode(KeyboardRoutingSettings.self, from: JSONEncoder().encode(s)), s)
        }
    }

    func testUpperOctaveEditsPreserveOriginalReleaseAndPolyPressurePitch() {
        var s = settings(split: true)
        s.upperTranspose = -12
        let router = KeyboardRouter(settings: s)
        XCTAssertEqual(router.route(on(71)).messages, [on(71)])
        XCTAssertEqual(router.route(on(72)).messages, [on(60, 1)])
        s.upperTranspose = 0
        router.configure(s, controlMap: .default)
        XCTAssertEqual(router.route(.polyPressure(channel: 0, note: 72, pressure: 30)).messages,
                       [.polyPressure(channel: 1, note: 60, pressure: 30)])
        XCTAssertEqual(router.route(off(72)).messages, [off(60, 1)])
        XCTAssertEqual(router.route(on(72)).messages, [on(72, 1)])
    }

    func testInstrumentVolumeLearnedCCUsesEntireRangeAndDoesNotReachSynth() {
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 4, number: 20, action: .instrumentIntensity(1))])
        let router = KeyboardRouter()
        for (value, velocity): (UInt8, UInt8) in [(1, 40), (64, 80), (127, 127), (1, 40)] {
            let result = router.route(cc(20, value, 3), controlMap: map)
            XCTAssertTrue(result.messages.isEmpty)
            XCTAssertFalse(result.forwardsToCommands)
            XCTAssertEqual(router.route(on(60, 0, 80)).messages, [on(60, 0, velocity)])
            _ = router.route(off(60))
        }
        XCTAssertEqual(ControlAction(string: "instrumentIntensity:16"), .instrumentIntensity(16))
        XCTAssertNil(ControlAction(string: "instrumentIntensity:17"))
    }

    func testKeyboardVolumeDoesNotChangeGrooveIntensityOrChannel() {
        let map = ControlMap(bindings: [ControlBinding(kind: .controlChange, channel: 1, number: 20, action: .instrumentIntensity(1))])
        var output: [MIDIMessage] = []
        let controller = PlaybackController(songs: [EngineSong(name: "Test", slots: [EngineSlot(name: "Beat", groove: groove("beat", [(0, 36)]))])], controlMap: map) { message, _ in output.append(message) }
        let router = KeyboardRouter()
        let result = router.route(cc(20, 0), controlMap: map)
        if result.forwardsToCommands { controller.handle(cc(20, 0), at: 0, now: 0) }
        XCTAssertEqual(controller.engine.velocityScale, 1)
        XCTAssertEqual(controller.engine.outputChannel, 9)
        controller.handle(.start, at: 0, now: 0)
        controller.handle(.timingClock, at: 0, now: 0)
        XCTAssertTrue(output.contains { if case let .noteOn(ch, _, _) = $0 { return ch == 9 }; return false })
    }
}
