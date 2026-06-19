import Foundation

public enum PCMFrameRenderer {
    public static func renderFrame(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        if abs(gain - 1.0) < 0.000_001 {
            memcpy(destination, source, Int(format.bytesPerFrame))
            return
        }

        switch (format.sampleFormat, format.bitsPerChannel) {
        case (.signedInteger, 16):
            renderInt16(format: format, source: source, destination: destination, gain: gain)
        case (.signedInteger, 24):
            renderInt24(format: format, source: source, destination: destination, gain: gain)
        case (.signedInteger, 32):
            renderInt32(format: format, source: source, destination: destination, gain: gain)
        case (.floatingPoint, 32):
            renderFloat32(format: format, source: source, destination: destination, gain: gain)
        case (.floatingPoint, 64):
            renderFloat64(format: format, source: source, destination: destination, gain: gain)
        default:
            memset(destination, 0, Int(format.bytesPerFrame))
        }
    }

    public static func renderCrossfadeFrame(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromGain: Float,
        toGain: Float,
        mix: Float
    ) {
        let clippedMix = clip(mix, min: 0, max: 1)
        let fromWeight = (1 - clippedMix) * fromGain
        let toWeight = clippedMix * toGain

        switch (format.sampleFormat, format.bitsPerChannel) {
        case (.signedInteger, 16):
            crossfadeInt16(format: format, from: from, to: to, destination: destination, fromWeight: fromWeight, toWeight: toWeight)
        case (.signedInteger, 24):
            crossfadeInt24(format: format, from: from, to: to, destination: destination, fromWeight: fromWeight, toWeight: toWeight)
        case (.signedInteger, 32):
            crossfadeInt32(format: format, from: from, to: to, destination: destination, fromWeight: fromWeight, toWeight: toWeight)
        case (.floatingPoint, 32):
            crossfadeFloat32(format: format, from: from, to: to, destination: destination, fromWeight: fromWeight, toWeight: toWeight)
        case (.floatingPoint, 64):
            crossfadeFloat64(format: format, from: from, to: to, destination: destination, fromWeight: fromWeight, toWeight: toWeight)
        default:
            memset(destination, 0, Int(format.bytesPerFrame))
        }
    }

    private static func renderInt16(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 2
            let value = Int32(readInt16LE(source.advanced(by: offset)))
            let scaled = clip(Int32(roundf(Float(value) * gain)), min: -32_768, max: 32_767)
            writeInt16LE(Int16(scaled), to: destination.advanced(by: offset))
        }
    }

    private static func renderInt24(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 3
            let value = readInt24LE(source.advanced(by: offset))
            let scaled = clip(Int32(roundf(Float(value) * gain)), min: -8_388_608, max: 8_388_607)
            writeInt24LE(scaled, to: destination.advanced(by: offset))
        }
    }

    private static func renderInt32(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 4
            let value = Int64(readInt32LE(source.advanced(by: offset)))
            let scaled = clip(Int64(round(Double(value) * Double(gain))), min: Int64(Int32.min), max: Int64(Int32.max))
            writeInt32LE(Int32(scaled), to: destination.advanced(by: offset))
        }
    }

    private static func renderFloat32(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 4
            let sample = readFloat32LE(source.advanced(by: offset)) * gain
            writeFloat32LE(sample, to: destination.advanced(by: offset))
        }
    }

    private static func renderFloat64(
        format: WavFormat,
        source: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        gain: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 8
            let sample = readFloat64LE(source.advanced(by: offset)) * Double(gain)
            writeFloat64LE(sample, to: destination.advanced(by: offset))
        }
    }

    private static func crossfadeInt16(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromWeight: Float,
        toWeight: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 2
            let fromValue = Float(readInt16LE(from.advanced(by: offset)))
            let toValue = Float(readInt16LE(to.advanced(by: offset)))
            let scaled = clip(Int32(roundf(fromValue * fromWeight + toValue * toWeight)), min: -32_768, max: 32_767)
            writeInt16LE(Int16(scaled), to: destination.advanced(by: offset))
        }
    }

    private static func crossfadeInt24(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromWeight: Float,
        toWeight: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 3
            let fromValue = Float(readInt24LE(from.advanced(by: offset)))
            let toValue = Float(readInt24LE(to.advanced(by: offset)))
            let scaled = clip(Int32(roundf(fromValue * fromWeight + toValue * toWeight)), min: -8_388_608, max: 8_388_607)
            writeInt24LE(scaled, to: destination.advanced(by: offset))
        }
    }

    private static func crossfadeInt32(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromWeight: Float,
        toWeight: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 4
            let fromValue = Double(readInt32LE(from.advanced(by: offset)))
            let toValue = Double(readInt32LE(to.advanced(by: offset)))
            let scaled = clip(Int64(round(fromValue * Double(fromWeight) + toValue * Double(toWeight))), min: Int64(Int32.min), max: Int64(Int32.max))
            writeInt32LE(Int32(scaled), to: destination.advanced(by: offset))
        }
    }

    private static func crossfadeFloat32(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromWeight: Float,
        toWeight: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 4
            let sample = readFloat32LE(from.advanced(by: offset)) * fromWeight + readFloat32LE(to.advanced(by: offset)) * toWeight
            writeFloat32LE(sample, to: destination.advanced(by: offset))
        }
    }

    private static func crossfadeFloat64(
        format: WavFormat,
        from: UnsafeRawPointer,
        to: UnsafeRawPointer,
        destination: UnsafeMutableRawPointer,
        fromWeight: Float,
        toWeight: Float
    ) {
        for channel in 0..<Int(format.channelCount) {
            let offset = channel * 8
            let sample = readFloat64LE(from.advanced(by: offset)) * Double(fromWeight) + readFloat64LE(to.advanced(by: offset)) * Double(toWeight)
            writeFloat64LE(sample, to: destination.advanced(by: offset))
        }
    }

    private static func readInt16LE(_ pointer: UnsafeRawPointer) -> Int16 {
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        let value = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        return Int16(bitPattern: value)
    }

    private static func writeInt16LE(_ value: Int16, to pointer: UnsafeMutableRawPointer) {
        let bitPattern = UInt16(bitPattern: value)
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        bytes[0] = UInt8(bitPattern & 0xff)
        bytes[1] = UInt8((bitPattern >> 8) & 0xff)
    }

    private static func readInt24LE(_ pointer: UnsafeRawPointer) -> Int32 {
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        var value = Int32(bytes[0]) | (Int32(bytes[1]) << 8) | (Int32(bytes[2]) << 16)
        if (value & 0x0080_0000) != 0 {
            value |= ~0x00ff_ffff
        }
        return value
    }

    private static func writeInt24LE(_ value: Int32, to pointer: UnsafeMutableRawPointer) {
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        bytes[0] = UInt8(value & 0xff)
        bytes[1] = UInt8((value >> 8) & 0xff)
        bytes[2] = UInt8((value >> 16) & 0xff)
    }

    private static func readInt32LE(_ pointer: UnsafeRawPointer) -> Int32 {
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        let value = UInt32(bytes[0])
            | (UInt32(bytes[1]) << 8)
            | (UInt32(bytes[2]) << 16)
            | (UInt32(bytes[3]) << 24)
        return Int32(bitPattern: value)
    }

    private static func writeInt32LE(_ value: Int32, to pointer: UnsafeMutableRawPointer) {
        let bitPattern = UInt32(bitPattern: value)
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        bytes[0] = UInt8(bitPattern & 0xff)
        bytes[1] = UInt8((bitPattern >> 8) & 0xff)
        bytes[2] = UInt8((bitPattern >> 16) & 0xff)
        bytes[3] = UInt8((bitPattern >> 24) & 0xff)
    }

    private static func readFloat32LE(_ pointer: UnsafeRawPointer) -> Float {
        Float(bitPattern: UInt32(bitPattern: readInt32LE(pointer)))
    }

    private static func writeFloat32LE(_ value: Float, to pointer: UnsafeMutableRawPointer) {
        writeInt32LE(Int32(bitPattern: value.bitPattern), to: pointer)
    }

    private static func readFloat64LE(_ pointer: UnsafeRawPointer) -> Double {
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        let value = UInt64(bytes[0])
            | (UInt64(bytes[1]) << 8)
            | (UInt64(bytes[2]) << 16)
            | (UInt64(bytes[3]) << 24)
            | (UInt64(bytes[4]) << 32)
            | (UInt64(bytes[5]) << 40)
            | (UInt64(bytes[6]) << 48)
            | (UInt64(bytes[7]) << 56)
        return Double(bitPattern: value)
    }

    private static func writeFloat64LE(_ value: Double, to pointer: UnsafeMutableRawPointer) {
        let bitPattern = value.bitPattern
        let bytes = pointer.assumingMemoryBound(to: UInt8.self)
        bytes[0] = UInt8(bitPattern & 0xff)
        bytes[1] = UInt8((bitPattern >> 8) & 0xff)
        bytes[2] = UInt8((bitPattern >> 16) & 0xff)
        bytes[3] = UInt8((bitPattern >> 24) & 0xff)
        bytes[4] = UInt8((bitPattern >> 32) & 0xff)
        bytes[5] = UInt8((bitPattern >> 40) & 0xff)
        bytes[6] = UInt8((bitPattern >> 48) & 0xff)
        bytes[7] = UInt8((bitPattern >> 56) & 0xff)
    }

    private static func clip<T: Comparable>(_ value: T, min minimum: T, max maximum: T) -> T {
        Swift.max(minimum, Swift.min(maximum, value))
    }
}
