#if canImport(SwiftUI) && os(macOS)
import GrooveCore
import SwiftUI

extension AppModel {
    func keyboardBinding<T>(_ key: WritableKeyPath<KeyboardRoutingSettings, T>) -> Binding<T> {
        Binding(get: { self.library.performance.keyboardRouting[keyPath: key] }, set: { value in
            var settings = self.library.performance.keyboardRouting
            settings[keyPath: key] = value
            self.library.performance.keyboardRouting = settings.normalized
        })
    }
}

struct MIDIChannelPicker: View {
    let title: String
    @Binding var channel: Int
    var body: some View {
        Picker(title, selection: $channel) {
            ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
        }.frame(maxWidth: 250)
    }
}

/// Always visible while preparing or assigning controls; no need to reopen Settings to choose a synth.
struct KeyboardChannelBar: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 16) {
            Text("Strumenti").font(.headline)
            MIDIChannelPicker(title: "Canale MIDI di partenza", channel: model.keyboardBinding(\.lowerChannel))
            Text("In uso: \(model.snapshot?.keyboardChannel ?? model.library.performance.keyboardRouting.lowerChannel)")
                .monospacedDigit()
            if model.library.performance.keyboardRouting.splitEnabled {
                MIDIChannelPicker(title: "Zona alta", channel: model.keyboardBinding(\.upperChannel))
            }
            Spacer()
            Button("Split e cambio strumento…") { model.showSettings = true }
        }
        .font(.callout)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.06))
    }
}

struct KeyboardSettingsView: View {
    @EnvironmentObject var model: AppModel
    private var settings: KeyboardRoutingSettings { model.library.performance.keyboardRouting }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tastiera → strumenti in REAPER").font(.headline)
            Text("Ingresso in REAPER: Disableton. Ogni strumento ascolta il proprio canale MIDI; la tastiera funziona anche con batteria ferma.")
                .font(.caption).foregroundColor(.secondary)
            Text("I comandi assegnati a Disableton hanno la precedenza. Con lo split: CC liberi, mod wheel e pitch bend alla zona alta; sustain alla zona bassa. Senza split seguono lo strumento selezionato. L'aftertouch mantiene la gestione delle zone e delle note tenute.")
                .font(.caption).foregroundColor(.secondary)
            Stepper(value: model.keyboardBinding(\.commandBoundary), in: 0...126) {
                Text("Prima nota suonabile: \(note(settings.commandBoundary))")
            }.frame(maxWidth: 390)
            Text("Le note inferiori restano riservate ai comandi e non arrivano agli strumenti.")
                .font(.caption).foregroundColor(.secondary)
            MIDIChannelPicker(title: "Canale MIDI di partenza", channel: model.keyboardBinding(\.lowerChannel))
            transposeControl("Trasposizione zona bassa", model.keyboardBinding(\.lowerTranspose))
            HStack {
                Button(settings.splitEnabled ? "Disattiva secondo split" : "Attiva secondo split") {
                    model.keyboardBinding(\.splitEnabled).wrappedValue.toggle()
                }
                if settings.splitEnabled {
                    Text("Zona bassa: \(note(settings.commandBoundary)) – \(note(settings.splitPoint - 1))")
                        .font(.caption)
                }
            }
            if settings.splitEnabled {
                Stepper(value: model.keyboardBinding(\.splitPoint), in: (settings.commandBoundary + 1)...127) {
                    Text("Zona alta da: \(note(settings.splitPoint))")
                }.frame(maxWidth: 390)
                transposeControl("Trasposizione zona alta", model.keyboardBinding(\.upperTranspose))
                MIDIChannelPicker(title: "Canale MIDI zona alta", channel: model.keyboardBinding(\.upperChannel))
            }
            Divider()
            HStack {
                Text("Cambio strumento").font(.subheadline.bold())
                Spacer()
                Button(model.learningTarget == .instrumentChannel ? "Annulla Impara" : "Impara CC") {
                    if model.learningTarget == .instrumentChannel { model.cancelLearn() }
                    else { model.learnInstrumentChannel() }
                }.disabled(model.learningTarget != nil && model.learningTarget != .instrumentChannel)
            }.id("instrumentSwitch")
            if model.learningTarget == .instrumentChannel {
                Text("Premi il controllo da assegnare al cambio strumento: verranno letti il numero CC e il canale d'ingresso.")
                    .foregroundColor(.orange)
            }
            if let button = settings.channelSwitch {
                HStack {
                    Picker("CC", selection: switchBinding(\.controller)) {
                        ForEach(0...127, id: \.self) { Text("\($0)").tag($0) }
                    }.frame(width: 150)
                    MIDIChannelPicker(title: "Canale d'ingresso", channel: switchBinding(\.inputChannel))
                    Button("Rimuovi") { model.setInstrumentSwitch(nil) }
                }
                MIDIChannelPicker(title: "Canale richiamato", channel: switchBinding(\.targetChannel))
                Picker("Modalità", selection: switchBinding(\.mode)) {
                    Text("Hold").tag(InstrumentChannelSwitch.Mode.hold)
                    Text("Instant").tag(InstrumentChannelSwitch.Mode.instant)
                }.pickerStyle(.segmented).frame(width: 250)
                Text(button.mode == .hold
                     ? "Premi per passare allo strumento alternativo; premi di nuovo per tornare allo strumento di partenza."
                     : "Usi lo strumento alternativo mentre tieni premuto; al rilascio torni allo strumento di partenza.")
                    .font(.caption).foregroundColor(.secondary)
                Text("Si applica solo alla zona bassa. Il controllo assegnato deve inviare un CC alto alla pressione e basso al rilascio (Momentary).")
                    .font(.caption).foregroundColor(.secondary)
                Text("Ultimo CC ricevuto: " + (model.snapshot?.lastInstrumentCC ?? "in attesa"))
                    .font(.caption).monospacedDigit()
                if button.conflicts(with: model.library.controlMap) {
                    Text("Questo CC è già assegnato in Comandi: il cambio strumento è sospeso. Scegli un altro CC.")
                        .foregroundColor(.orange).font(.caption)
                }
            } else {
                Button("Imposta CC manualmente") { model.setInstrumentSwitch(InstrumentChannelSwitch()) }
            }
            if model.instrumentChannels.contains(model.library.outputChannel), model.library.performance.soundOutput == .virtualPort {
                Text("Uno strumento e la batteria usano lo stesso canale MIDI: in REAPER le loro note arriveranno allo stesso ingresso. Puoi scegliere canali diversi.")
                    .font(.caption).foregroundColor(.orange)
            }
            Divider()
            InstrumentVolumeControls()
        }
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear { if model.learningTarget == .instrumentChannel { model.cancelLearn() } }
    }

    private func transposeControl(_ title: String, _ amount: Binding<Int>) -> some View {
        let value = amount.wrappedValue
        let label = value > 0 ? "+\(value)" : String(value)
        return Stepper(value: amount, in: KeyboardRoutingSettings.transposeRange) {
            Text("\(title): \(label) semitoni")
        }.frame(maxWidth: 390)
    }

    private func note(_ value: Int) -> String { "\(NoteName.korg(UInt8(value))) (\(value))" }

    private func switchBinding<T>(_ key: WritableKeyPath<InstrumentChannelSwitch, T>) -> Binding<T> {
        Binding(get: { (settings.channelSwitch ?? InstrumentChannelSwitch())[keyPath: key] }, set: { value in
            var next = settings.channelSwitch ?? InstrumentChannelSwitch()
            next[keyPath: key] = value
            model.setInstrumentSwitch(next)
        })
    }
}

struct InstrumentVolumeControls: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Volumi degli strumenti").font(.headline)
            ForEach(model.instrumentChannels, id: \.self) { channel in
                HStack {
                    Text("Canale \(channel)").frame(width: 85, alignment: .leading)
                    Slider(value: Binding(get: {
                        let factor = model.snapshot?.keyboardIntensities[channel] ?? 1
                        return factor > 0 ? (64 + 63 * log2(factor)).rounded() : 0
                    }, set: { model.setInstrumentIntensity(KeyboardRouter.instrumentFactor(UInt8($0.rounded())), channel: channel) }), in: 0...127, step: 1)
                        .frame(maxWidth: 220)
                        .accessibilityLabel("Volume strumento canale \(channel)")
                    Text("\(Int(((model.snapshot?.keyboardIntensities[channel] ?? 1) * 100).rounded()))%")
                        .monospacedDigit().frame(width: 50)
                    Button("100%") { model.setInstrumentIntensity(1, channel: channel) }
                    Button("Impara") { model.learnNew(action: .instrumentIntensity(channel)) }
                        .disabled(model.learningTarget != nil)
                }
            }
            Text("A zero si fermano le nuove note e i CC diretti allo strumento. Il pitch bend e il comando volume restano attivi. Da 1 a 127 regoli la forza delle nuove note dal 50% al 200%. Per una manopola usa Comandi → Aggiungi comando → Volume strumento. I volumi sono separati per canale e ripartono da 100% all'avvio.")
                .font(.caption).foregroundColor(.secondary)
            if case let .new(.instrumentIntensity(channel))? = model.learningTarget {
                HStack {
                    Text("Gira la manopola per il volume del canale \(channel)…").foregroundColor(.orange)
                    Button("Annulla") { model.cancelLearn() }
                }
            }
        }
    }
}
#endif
