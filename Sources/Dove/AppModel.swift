import AppKit
import DoveCore
import Foundation
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    @Published var fileNameA = "no file"
    @Published var fileNameB = "no file"
    @Published var gainA: Double = 0
    @Published var gainB: Double = 0
    @Published var selected = "A"
    @Published var timeText = "00:00.000"
    @Published var durationText = "00:00.000"
    @Published var formatText = "load two matching WAV files"
    @Published var deviceText = ""
    @Published var statusText = "stopped"
    @Published var errorText = ""

    private let engine: ABAudioEngine
    private var timer: Timer?

    init() {
        do {
            engine = try ABAudioEngine()
        } catch {
            fatalError(error.localizedDescription)
        }

        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMeters()
            }
        }
    }

    deinit {
        timer?.invalidate()
    }

    func load(_ slot: AudioSlot) {
        let panel = NSOpenPanel()
        if let wavType = UTType(filenameExtension: "wav") {
            panel.allowedContentTypes = [wavType]
        }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        do {
            try engine.load(url, into: slot)
            switch slot {
            case .a:
                fileNameA = url.lastPathComponent
            case .b:
                fileNameB = url.lastPathComponent
            }
            errorText = ""
            refreshStaticInfo()
        } catch {
            errorText = error.localizedDescription
            statusText = "error"
        }
    }

    func playPause() {
        engine.isPlaying ? pause() : play()
    }

    func play() {
        do {
            try engine.play()
            statusText = "playing"
            errorText = ""
            refreshStaticInfo()
        } catch {
            errorText = error.localizedDescription
            statusText = "error"
        }
    }

    func pause() {
        engine.pause()
        statusText = "paused"
        refreshMeters()
    }

    func stop() {
        engine.stop()
        statusText = "stopped"
        refreshMeters()
    }

    func switchAB() {
        engine.switchAB()
        selected = engine.selectedSlot.label
    }

    func updateGainA() {
        engine.setGainDB(Float(gainA), for: .a)
    }

    func updateGainB() {
        engine.setGainDB(Float(gainB), for: .b)
    }

    func refreshMeters() {
        timeText = Self.format(time: engine.currentTime)
        selected = engine.selectedSlot.label
        if engine.isPlaying {
            statusText = "playing"
        } else if statusText == "playing" {
            statusText = "stopped"
        }
    }

    private func refreshStaticInfo() {
        if let format = engine.activeFormat {
            formatText = format.displayName
        }
        durationText = Self.format(time: engine.duration)
        if let rateStatus = engine.sampleRateStatus {
            deviceText = rateStatus.displayText
        }
    }

    private static func format(time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else {
            return "00:00.000"
        }

        let minutes = Int(time / 60)
        let seconds = Int(time) % 60
        let millis = Int((time - floor(time)) * 1000)
        return String(format: "%02d:%02d.%03d", minutes, seconds, millis)
    }
}
