import DoveCore
import Darwin
import Foundation

enum DoveSelfTest {
    static func run() {
        do {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }

            let a = directory.appendingPathComponent("a.wav")
            let b = directory.appendingPathComponent("b.wav")
            try makeTestWav(url: a, sample: 1_000)
            try makeTestWav(url: b, sample: -1_000)

            let engine = try ABAudioEngine()
            try engine.load(a, into: .a)
            try engine.load(b, into: .b)
            try engine.validatePair()
            engine.setGainDB(0, for: .a)
            engine.setGainDB(0, for: .b)
            engine.setSwitchMode(.clickless)
            engine.switchAB()

            print("dove self-test ok")
        } catch {
            fputs("dove self-test failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func makeTestWav(url: URL, sample: Int16) throws {
        var data = Data()
        let frames = 128
        let channels = 2
        let sampleRate = 44_100
        let bits = 16
        let blockAlign = channels * bits / 8
        let byteRate = sampleRate * blockAlign
        let dataBytes = frames * blockAlign

        data.appendASCII("RIFF")
        data.appendLE32(UInt32(36 + dataBytes))
        data.appendASCII("WAVE")
        data.appendASCII("fmt ")
        data.appendLE32(16)
        data.appendLE16(1)
        data.appendLE16(UInt16(channels))
        data.appendLE32(UInt32(sampleRate))
        data.appendLE32(UInt32(byteRate))
        data.appendLE16(UInt16(blockAlign))
        data.appendLE16(UInt16(bits))
        data.appendASCII("data")
        data.appendLE32(UInt32(dataBytes))

        for _ in 0..<frames {
            for _ in 0..<channels {
                data.appendLE16(UInt16(bitPattern: sample))
            }
        }

        try data.write(to: url)
    }
}

private extension Data {
    mutating func appendASCII(_ string: String) {
        append(contentsOf: string.utf8)
    }

    mutating func appendLE16(_ value: UInt16) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
    }

    mutating func appendLE32(_ value: UInt32) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 24) & 0xff))
    }
}
