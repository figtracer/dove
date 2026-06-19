import DoveCore
import Foundation

@main
enum DoveCheck {
    static func main() throws {
        try parsesSixteenBitStereoWav()
        try rejectsMismatchedFormats()
        unityGainCopiesBytesExactly()
        gainClipsSignedIntegerSamples()
        clicklessCrossfadeSmoothsWorstCaseStep()
        print("dove checks ok")
    }

    private static func parsesSixteenBitStereoWav() throws {
        let wav = try WavFile.parse(data: makeWav(bits: 16, samples: [0, 1, 255, 127]))
        try expect(wav.format.sampleRate == 44_100, "sample rate")
        try expect(wav.format.channelCount == 2, "channels")
        try expect(wav.format.bitsPerChannel == 16, "bit depth")
        try expect(wav.format.bytesPerFrame == 4, "bytes per frame")
        try expect(wav.frameCount == 1, "frame count")
        try expect(Array(wav.audioData) == [0, 1, 255, 127], "audio bytes")
    }

    private static func rejectsMismatchedFormats() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let a = directory.appendingPathComponent("a.wav")
        let b = directory.appendingPathComponent("b.wav")
        try makeWav(bits: 16, sampleRate: 44_100, samples: [0, 0, 0, 0]).write(to: a)
        try makeWav(bits: 16, sampleRate: 48_000, samples: [0, 0, 0, 0]).write(to: b)

        let engine = try ABAudioEngine()
        try engine.load(a, into: .a)

        do {
            try engine.load(b, into: .b)
            throw CheckError.failed("expected incompatible format error")
        } catch ABAudioEngineError.incompatibleFormats {
        }
    }

    private static func unityGainCopiesBytesExactly() {
        let format = WavFormat(
            sampleRate: 44_100,
            channelCount: 2,
            bitsPerChannel: 24,
            bytesPerFrame: 6,
            sampleFormat: .signedInteger
        )
        let source: [UInt8] = [0x01, 0x02, 0x03, 0xfe, 0xfd, 0xfc]
        var output = [UInt8](repeating: 0, count: source.count)

        source.withUnsafeBytes { sourceBytes in
            output.withUnsafeMutableBytes { outputBytes in
                PCMFrameRenderer.renderFrame(
                    format: format,
                    source: sourceBytes.baseAddress!,
                    destination: outputBytes.baseAddress!,
                    gain: 1
                )
            }
        }

        precondition(output == source, "unity gain did not copy bytes exactly")
    }

    private static func gainClipsSignedIntegerSamples() {
        let format = WavFormat(
            sampleRate: 44_100,
            channelCount: 1,
            bitsPerChannel: 16,
            bytesPerFrame: 2,
            sampleFormat: .signedInteger
        )
        let source: [UInt8] = [0xff, 0x7f]
        var output = [UInt8](repeating: 0, count: 2)

        source.withUnsafeBytes { sourceBytes in
            output.withUnsafeMutableBytes { outputBytes in
                PCMFrameRenderer.renderFrame(
                    format: format,
                    source: sourceBytes.baseAddress!,
                    destination: outputBytes.baseAddress!,
                    gain: 2
                )
            }
        }

        precondition(output == [0xff, 0x7f], "gain clipping failed")
    }

    private static func clicklessCrossfadeSmoothsWorstCaseStep() {
        let format = WavFormat(
            sampleRate: 44_100,
            channelCount: 1,
            bitsPerChannel: 16,
            bytesPerFrame: 2,
            sampleFormat: .signedInteger
        )
        let positive: [UInt8] = [0xff, 0x7f]
        let negative: [UInt8] = [0x00, 0x80]
        var previous = Int16.max
        var maxStep = 0

        for frame in 0..<128 {
            var output = [UInt8](repeating: 0, count: 2)
            positive.withUnsafeBytes { positiveBytes in
                negative.withUnsafeBytes { negativeBytes in
                    output.withUnsafeMutableBytes { outputBytes in
                        PCMFrameRenderer.renderCrossfadeFrame(
                            format: format,
                            from: positiveBytes.baseAddress!,
                            to: negativeBytes.baseAddress!,
                            destination: outputBytes.baseAddress!,
                            fromGain: 1,
                            toGain: 1,
                            mix: Float(frame + 1) / 128.0
                        )
                    }
                }
            }

            let current = readInt16LE(output)
            maxStep = max(maxStep, abs(Int(current) - Int(previous)))
            previous = current
        }

        precondition(previous == Int16.min, "clickless crossfade did not reach target")
        precondition(maxStep < 2_000, "clickless crossfade step too large: \(maxStep)")
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        if !condition {
            throw CheckError.failed(message)
        }
    }

    private static func makeWav(bits: UInt16, sampleRate: UInt32 = 44_100, samples: [UInt8]) -> Data {
        var data = Data()
        let channels: UInt16 = 2
        let blockAlign = channels * bits / 8
        let byteRate = sampleRate * UInt32(blockAlign)

        data.appendASCII("RIFF")
        data.appendLE32(UInt32(36 + samples.count))
        data.appendASCII("WAVE")
        data.appendASCII("fmt ")
        data.appendLE32(16)
        data.appendLE16(1)
        data.appendLE16(channels)
        data.appendLE32(sampleRate)
        data.appendLE32(byteRate)
        data.appendLE16(blockAlign)
        data.appendLE16(bits)
        data.appendASCII("data")
        data.appendLE32(UInt32(samples.count))
        data.append(contentsOf: samples)
        return data
    }
}

private func readInt16LE(_ bytes: [UInt8]) -> Int16 {
    Int16(bitPattern: UInt16(bytes[0]) | (UInt16(bytes[1]) << 8))
}

private enum CheckError: Error, CustomStringConvertible {
    case failed(String)

    var description: String {
        switch self {
        case .failed(let message):
            return message
        }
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
