import AudioToolbox
import Foundation

public enum WavSampleFormat: Equatable {
    case signedInteger
    case floatingPoint
}

public struct WavFormat: Equatable {
    public let sampleRate: Double
    public let channelCount: UInt32
    public let bitsPerChannel: UInt32
    public let bytesPerFrame: UInt32
    public let sampleFormat: WavSampleFormat

    public init(
        sampleRate: Double,
        channelCount: UInt32,
        bitsPerChannel: UInt32,
        bytesPerFrame: UInt32,
        sampleFormat: WavSampleFormat
    ) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.bitsPerChannel = bitsPerChannel
        self.bytesPerFrame = bytesPerFrame
        self.sampleFormat = sampleFormat
    }

    public var streamDescription: AudioStreamBasicDescription {
        var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
        switch sampleFormat {
        case .signedInteger:
            flags |= kAudioFormatFlagIsSignedInteger
        case .floatingPoint:
            flags |= kAudioFormatFlagIsFloat
        }

        return AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: flags,
            mBytesPerPacket: bytesPerFrame,
            mFramesPerPacket: 1,
            mBytesPerFrame: bytesPerFrame,
            mChannelsPerFrame: channelCount,
            mBitsPerChannel: bitsPerChannel,
            mReserved: 0
        )
    }

    public var displayName: String {
        let kind = sampleFormat == .signedInteger ? "PCM" : "float"
        return "\(Int(sampleRate)) Hz, \(bitsPerChannel)-bit \(kind), \(channelCount) ch"
    }
}

public struct WavFile {
    public let url: URL
    public let format: WavFormat
    public let audioData: Data

    public var frameCount: UInt64 {
        UInt64(audioData.count / Int(format.bytesPerFrame))
    }

    init(url: URL, format: WavFormat, audioData: Data) {
        self.url = url
        self.format = format
        self.audioData = audioData
    }

    public static func read(from url: URL) throws -> WavFile {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        return try parse(data: data, url: url)
    }

    public static func parse(data: Data, url: URL = URL(fileURLWithPath: "/memory.wav")) throws -> WavFile {
        guard data.count >= 12,
              data.ascii(0, 4) == "RIFF",
              data.ascii(8, 4) == "WAVE" else {
            throw WavFileError.notWaveFile
        }

        var offset = 12
        var parsedFormat: WavFormat?
        var parsedData: Data?

        while offset + 8 <= data.count {
            let chunkID = data.ascii(offset, 4)
            let chunkSize = Int(data.leUInt32(offset + 4))
            let chunkStart = offset + 8
            let chunkEnd = chunkStart + chunkSize

            guard chunkEnd <= data.count else {
                throw WavFileError.truncatedChunk(chunkID)
            }

            if chunkID == "fmt " {
                parsedFormat = try parseFormatChunk(data: data, start: chunkStart, size: chunkSize)
            } else if chunkID == "data" {
                parsedData = data.subdata(in: chunkStart..<chunkEnd)
            }

            offset = chunkEnd + (chunkSize % 2)
        }

        guard let format = parsedFormat else {
            throw WavFileError.missingFormatChunk
        }
        guard let audioData = parsedData else {
            throw WavFileError.missingDataChunk
        }
        guard audioData.count % Int(format.bytesPerFrame) == 0 else {
            throw WavFileError.dataSizeNotFrameAligned
        }

        return WavFile(url: url, format: format, audioData: audioData)
    }

    private static func parseFormatChunk(data: Data, start: Int, size: Int) throws -> WavFormat {
        guard size >= 16 else {
            throw WavFileError.invalidFormatChunk
        }

        var formatTag = data.leUInt16(start)
        let channels = data.leUInt16(start + 2)
        let sampleRate = data.leUInt32(start + 4)
        let blockAlign = data.leUInt16(start + 12)
        let bitsPerSample = data.leUInt16(start + 14)

        if formatTag == 0xFFFE {
            guard size >= 40 else {
                throw WavFileError.invalidFormatChunk
            }
            formatTag = data.leUInt16(start + 24)
        }

        guard channels > 0, sampleRate > 0, blockAlign > 0, bitsPerSample > 0 else {
            throw WavFileError.invalidFormatChunk
        }

        let sampleFormat: WavSampleFormat
        switch formatTag {
        case 0x0001:
            sampleFormat = .signedInteger
            guard bitsPerSample == 16 || bitsPerSample == 24 || bitsPerSample == 32 else {
                throw WavFileError.unsupportedBitDepth(UInt32(bitsPerSample))
            }
        case 0x0003:
            sampleFormat = .floatingPoint
            guard bitsPerSample == 32 || bitsPerSample == 64 else {
                throw WavFileError.unsupportedBitDepth(UInt32(bitsPerSample))
            }
        default:
            throw WavFileError.unsupportedFormatTag(formatTag)
        }

        let expectedBlockAlign = UInt32(channels) * UInt32(bitsPerSample) / 8
        guard UInt32(blockAlign) == expectedBlockAlign else {
            throw WavFileError.invalidBlockAlign
        }

        return WavFormat(
            sampleRate: Double(sampleRate),
            channelCount: UInt32(channels),
            bitsPerChannel: UInt32(bitsPerSample),
            bytesPerFrame: UInt32(blockAlign),
            sampleFormat: sampleFormat
        )
    }
}

public enum WavFileError: Error, LocalizedError, Equatable {
    case notWaveFile
    case truncatedChunk(String)
    case missingFormatChunk
    case missingDataChunk
    case invalidFormatChunk
    case unsupportedFormatTag(UInt16)
    case unsupportedBitDepth(UInt32)
    case invalidBlockAlign
    case dataSizeNotFrameAligned

    public var errorDescription: String? {
        switch self {
        case .notWaveFile:
            return "not a RIFF/WAVE file"
        case .truncatedChunk(let chunk):
            return "truncated WAV chunk: \(chunk)"
        case .missingFormatChunk:
            return "missing fmt chunk"
        case .missingDataChunk:
            return "missing data chunk"
        case .invalidFormatChunk:
            return "invalid fmt chunk"
        case .unsupportedFormatTag(let tag):
            return "unsupported WAV format tag \(tag)"
        case .unsupportedBitDepth(let bits):
            return "unsupported WAV bit depth \(bits)"
        case .invalidBlockAlign:
            return "invalid WAV block alignment"
        case .dataSizeNotFrameAligned:
            return "WAV data is not frame aligned"
        }
    }
}

private extension Data {
    func ascii(_ offset: Int, _ count: Int) -> String {
        guard offset >= 0, offset + count <= self.count else {
            return ""
        }
        return String(decoding: self[offset..<offset + count], as: UTF8.self)
    }

    func leUInt16(_ offset: Int) -> UInt16 {
        let b0 = UInt16(self[offset])
        let b1 = UInt16(self[offset + 1]) << 8
        return b0 | b1
    }

    func leUInt32(_ offset: Int) -> UInt32 {
        let b0 = UInt32(self[offset])
        let b1 = UInt32(self[offset + 1]) << 8
        let b2 = UInt32(self[offset + 2]) << 16
        let b3 = UInt32(self[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }
}
