import DoveCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var keyMonitor: Any?
    private let refreshTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Button("Load WAV A") { model.load(.a) }
                Text(model.fileNameA)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 12) {
                Button("Load WAV B") { model.load(.b) }
                Text(model.fileNameB)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                gainRow(title: "Gain A", value: $model.gainA, action: model.updateGainA)
                gainRow(title: "Gain B", value: $model.gainB, action: model.updateGainB)
                Toggle("Clickless switch", isOn: $model.clicklessSwitching)
                    .onChange(of: model.clicklessSwitching) { _, _ in model.updateSwitchMode() }
            }

            Divider()

            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.timeText)
                        .font(.system(size: 30, weight: .medium, design: .monospaced))
                    Text("duration \(model.durationText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("active \(model.selected)")
                        .font(.headline)
                    Text(model.statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            HStack(spacing: 10) {
                Button("Play") { model.play() }
                Button("Pause") { model.pause() }
                Button("Stop") { model.stop() }
                Button("Switch A/B") { model.switchAB() }
                    .keyboardShortcut(.tab, modifiers: [])
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(model.formatText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !model.deviceText.isEmpty {
                    Text(model.deviceText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !model.errorText.isEmpty {
                    Text(model.errorText)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .onAppear(perform: installKeyboardMonitor)
        .onDisappear(perform: removeKeyboardMonitor)
        .onReceive(refreshTimer) { _ in
            model.refreshMeters()
        }
    }

    private func gainRow(title: String, value: Binding<Double>, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 54, alignment: .leading)
            Slider(value: value, in: -12...12, step: 0.1)
                .onChange(of: value.wrappedValue) { _, _ in action() }
            Text(String(format: "%+.1f dB", value.wrappedValue))
                .font(.system(.body, design: .monospaced))
                .frame(width: 72, alignment: .trailing)
        }
    }

    private func installKeyboardMonitor() {
        guard keyMonitor == nil else {
            return
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty else {
                return event
            }

            switch event.keyCode {
            case 49:
                model.playPause()
                return nil
            case 48:
                model.switchAB()
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyboardMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}
