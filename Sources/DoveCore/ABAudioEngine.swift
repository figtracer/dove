import AudioToolbox
import DoveRealtime
import Foundation

public enum AudioSlot: Int32, Equatable {
    case a = 0
    case b = 1

    public var label: String {
        self == .a ? "A" : "B"
    }
}

public enum ABSwitchMode: Int32, Equatable {
    case strict = 0
    case clickless = 1
}

public enum ABAudioEngineError: Error, LocalizedError, Equatable {
    case missingFiles
    case incompatibleFormats(String, String)
    case deviceSampleRateMismatch(file: Double, device: Double)
    case audioComponentUnavailable
    case audioUnitFailure(String, OSStatus)
    case stateAllocationFailed

    public var errorDescription: String? {
        switch self {
        case .missingFiles:
            return "load WAV A and WAV B first"
        case .incompatibleFormats(let a, let b):
            return "WAV formats must match exactly. A: \(a). B: \(b)"
        case .deviceSampleRateMismatch(let file, let device):
            return "output device is \(Int(device.rounded())) Hz but WAV is \(Int(file.rounded())) Hz"
        case .audioComponentUnavailable:
            return "CoreAudio default output component is unavailable"
        case .audioUnitFailure(let operation, let status):
            return "\(operation) failed with OSStatus \(status)"
        case .stateAllocationFailed:
            return "could not allocate realtime audio state"
        }
    }
}

public final class ABAudioEngine {
    public private(set) var fileA: WavFile?
    public private(set) var fileB: WavFile?
    public private(set) var sampleRateStatus: DeviceSampleRateStatus?

    private let state: OpaquePointer
    private var audioUnit: AudioUnit?
    private var configuredFormat: WavFormat?
    private var transitionFromSlot: Int32 = -1
    private var transitionToSlot: Int32 = -1
    private var transitionFrame: UInt32 = 0
    private let clicklessSwitchFrames: UInt32 = 128

    public init() throws {
        guard let state = DoveAudioStateCreate() else {
            throw ABAudioEngineError.stateAllocationFailed
        }
        self.state = state
    }

    deinit {
        teardownAudioUnit()
        DoveAudioStateDestroy(state)
    }

    public var selectedSlot: AudioSlot {
        AudioSlot(rawValue: DoveAudioStateGetSelected(state)) ?? .a
    }

    public var switchMode: ABSwitchMode {
        ABSwitchMode(rawValue: DoveAudioStateGetSwitchMode(state)) ?? .strict
    }

    public var isPlaying: Bool {
        DoveAudioStateGetPlaying(state)
    }

    public var currentFrame: UInt64 {
        DoveAudioStateGetFrame(state)
    }

    public var currentTime: TimeInterval {
        guard let format = activeFormat else {
            return 0
        }
        return Double(currentFrame) / format.sampleRate
    }

    public var activeFormat: WavFormat? {
        fileA?.format ?? fileB?.format
    }

    public var duration: TimeInterval {
        guard let a = fileA, let b = fileB else {
            return 0
        }
        let frames = min(a.frameCount, b.frameCount)
        return Double(frames) / a.format.sampleRate
    }

    public func load(_ url: URL, into slot: AudioSlot) throws {
        let wav = try WavFile.read(from: url)
        stop()

        switch slot {
        case .a:
            fileA = wav
        case .b:
            fileB = wav
        }

        if fileA != nil, fileB != nil {
            try validatePair()
        }
    }

    public func play() throws {
        try validatePair()
        let format = try requiredFormat()
        if audioUnit == nil || configuredFormat != format {
            try configureAudioUnit(format: format)
        }

        DoveAudioStateSetPlaying(state, true)
        if let audioUnit {
            let status = AudioOutputUnitStart(audioUnit)
            try throwIfNeeded(status, operation: "AudioOutputUnitStart")
        }
    }

    public func pause() {
        DoveAudioStateSetPlaying(state, false)
        if let audioUnit {
            AudioOutputUnitStop(audioUnit)
        }
    }

    public func stop() {
        DoveAudioStateSetPlaying(state, false)
        DoveAudioStateSetFrame(state, 0)
        teardownAudioUnit()
        resetTransition()
    }

    public func switchAB() {
        let next: AudioSlot = selectedSlot == .a ? .b : .a
        if isPlaying && switchMode == .clickless {
            DoveAudioStateRequestSelected(state, next.rawValue)
        } else {
            DoveAudioStateSetSelected(state, next.rawValue)
        }
    }

    public func setSelectedSlot(_ slot: AudioSlot) {
        DoveAudioStateSetSelected(state, slot.rawValue)
    }

    public func setSwitchMode(_ mode: ABSwitchMode) {
        DoveAudioStateSetSwitchMode(state, mode.rawValue)
        if mode == .strict {
            DoveAudioStateSetSelected(state, selectedSlot.rawValue)
        }
    }

    public func setGainDB(_ gainDB: Float, for slot: AudioSlot) {
        let linear = powf(10.0, gainDB / 20.0)
        DoveAudioStateSetGain(state, slot.rawValue, linear)
    }

    public func validatePair() throws {
        guard let a = fileA, let b = fileB else {
            throw ABAudioEngineError.missingFiles
        }

        guard a.format == b.format else {
            throw ABAudioEngineError.incompatibleFormats(a.format.displayName, b.format.displayName)
        }
    }

    private func requiredFormat() throws -> WavFormat {
        guard let format = fileA?.format, fileB != nil else {
            throw ABAudioEngineError.missingFiles
        }
        return format
    }

    private func configureAudioUnit(format: WavFormat) throws {
        teardownAudioUnit()
        sampleRateStatus = CoreAudioHardware.alignDefaultOutputSampleRate(to: format.sampleRate)
        if let deviceRate = sampleRateStatus?.after, abs(deviceRate - format.sampleRate) >= 0.5 {
            throw ABAudioEngineError.deviceSampleRateMismatch(file: format.sampleRate, device: deviceRate)
        }

        var description = AudioComponentDescription(
            componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_DefaultOutput,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )

        guard let component = AudioComponentFindNext(nil, &description) else {
            throw ABAudioEngineError.audioComponentUnavailable
        }

        var newUnit: AudioUnit?
        try throwIfNeeded(AudioComponentInstanceNew(component, &newUnit), operation: "AudioComponentInstanceNew")
        guard let unit = newUnit else {
            throw ABAudioEngineError.audioComponentUnavailable
        }

        var streamDescription = format.streamDescription
        try throwIfNeeded(
            AudioUnitSetProperty(
                unit,
                kAudioUnitProperty_StreamFormat,
                kAudioUnitScope_Input,
                0,
                &streamDescription,
                UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            ),
            operation: "AudioUnitSetProperty(StreamFormat)"
        )

        var callback = AURenderCallbackStruct(
            inputProc: renderCallback,
            inputProcRefCon: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        )
        try throwIfNeeded(
            AudioUnitSetProperty(
                unit,
                kAudioUnitProperty_SetRenderCallback,
                kAudioUnitScope_Input,
                0,
                &callback,
                UInt32(MemoryLayout<AURenderCallbackStruct>.size)
            ),
            operation: "AudioUnitSetProperty(RenderCallback)"
        )

        try throwIfNeeded(AudioUnitInitialize(unit), operation: "AudioUnitInitialize")
        audioUnit = unit
        configuredFormat = format
    }

    private func teardownAudioUnit() {
        guard let unit = audioUnit else {
            return
        }
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
        audioUnit = nil
        configuredFormat = nil
    }

    private func throwIfNeeded(_ status: OSStatus, operation: String) throws {
        guard status == noErr else {
            throw ABAudioEngineError.audioUnitFailure(operation, status)
        }
    }

    fileprivate func render(frameCount: UInt32, ioData: UnsafeMutablePointer<AudioBufferList>?) -> OSStatus {
        guard let ioData else {
            return noErr
        }

        guard DoveAudioStateGetPlaying(state),
              let a = fileA,
              let b = fileB,
              a.format == b.format else {
            clear(ioData: ioData)
            return noErr
        }

        let format = a.format
        let bytesPerFrame = Int(format.bytesPerFrame)
        let requestedBytes = Int(frameCount) * bytesPerFrame

        guard ioData.pointee.mNumberBuffers == 1,
              let destination = ioData.pointee.mBuffers.mData else {
            clear(ioData: ioData)
            return noErr
        }

        ioData.pointee.mBuffers.mDataByteSize = UInt32(requestedBytes)

        let startFrame = DoveAudioStateFetchAddFrame(state, frameCount)
        let maxFrames = min(a.frameCount, b.frameCount)
        if startFrame >= maxFrames {
            DoveAudioStateSetPlaying(state, false)
            memset(destination, 0, requestedBytes)
            return noErr
        }

        a.audioData.withUnsafeBytes { aBytes in
            b.audioData.withUnsafeBytes { bBytes in
                guard let aBase = aBytes.baseAddress, let bBase = bBytes.baseAddress else {
                    memset(destination, 0, requestedBytes)
                    return
                }

                for frameOffset in 0..<Int(frameCount) {
                    let absoluteFrame = startFrame + UInt64(frameOffset)
                    let destinationFrame = destination.advanced(by: frameOffset * bytesPerFrame)

                    guard absoluteFrame < maxFrames else {
                        memset(destinationFrame, 0, bytesPerFrame)
                        continue
                    }

                    renderFrame(
                        absoluteFrame: absoluteFrame,
                        format: format,
                        aBase: aBase,
                        bBase: bBase,
                        destinationFrame: destinationFrame
                    )
                }
            }
        }

        return noErr
    }

    private func renderFrame(
        absoluteFrame: UInt64,
        format: WavFormat,
        aBase: UnsafeRawPointer,
        bBase: UnsafeRawPointer,
        destinationFrame: UnsafeMutableRawPointer
    ) {
        if transitionToSlot >= 0 && DoveAudioStateGetSwitchMode(state) != ABSwitchMode.clickless.rawValue {
            resetTransition()
        }

        if transitionToSlot < 0 {
            let pending = DoveAudioStateConsumePendingSelected(state)
            if pending >= 0 {
                let audible = DoveAudioStateGetAudibleSelected(state)
                if pending != audible && DoveAudioStateGetSwitchMode(state) == ABSwitchMode.clickless.rawValue {
                    transitionFromSlot = audible
                    transitionToSlot = pending
                    transitionFrame = 0
                } else {
                    resetTransition()
                    DoveAudioStateSetAudibleSelected(state, pending)
                }
            }
        }

        if transitionToSlot >= 0 {
            renderCrossfadeFrame(
                absoluteFrame: absoluteFrame,
                format: format,
                aBase: aBase,
                bBase: bBase,
                destinationFrame: destinationFrame
            )
            return
        }

        let selected = DoveAudioStateGetAudibleSelected(state)
        let gain = DoveAudioStateGetGain(state, selected)
        let sourceBase = selected == AudioSlot.b.rawValue ? bBase : aBase
        let sourceFrame = sourceBase.advanced(by: Int(absoluteFrame) * Int(format.bytesPerFrame))
        PCMFrameRenderer.renderFrame(
            format: format,
            source: sourceFrame,
            destination: destinationFrame,
            gain: gain
        )
    }

    private func renderCrossfadeFrame(
        absoluteFrame: UInt64,
        format: WavFormat,
        aBase: UnsafeRawPointer,
        bBase: UnsafeRawPointer,
        destinationFrame: UnsafeMutableRawPointer
    ) {
        let bytesPerFrame = Int(format.bytesPerFrame)
        let fromBase = transitionFromSlot == AudioSlot.b.rawValue ? bBase : aBase
        let toBase = transitionToSlot == AudioSlot.b.rawValue ? bBase : aBase
        let sourceOffset = Int(absoluteFrame) * bytesPerFrame
        let fromFrame = fromBase.advanced(by: sourceOffset)
        let toFrame = toBase.advanced(by: sourceOffset)
        let mix = Float(min(transitionFrame + 1, clicklessSwitchFrames)) / Float(clicklessSwitchFrames)

        PCMFrameRenderer.renderCrossfadeFrame(
            format: format,
            from: fromFrame,
            to: toFrame,
            destination: destinationFrame,
            fromGain: DoveAudioStateGetGain(state, transitionFromSlot),
            toGain: DoveAudioStateGetGain(state, transitionToSlot),
            mix: mix
        )

        transitionFrame += 1
        if transitionFrame >= clicklessSwitchFrames {
            DoveAudioStateSetAudibleSelected(state, transitionToSlot)
            resetTransition()
        }
    }

    private func resetTransition() {
        transitionFromSlot = -1
        transitionToSlot = -1
        transitionFrame = 0
    }

    private func clear(ioData: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(ioData)
        for index in buffers.indices {
            if let data = buffers[index].mData {
                memset(data, 0, Int(buffers[index].mDataByteSize))
            }
        }
    }
}

private let renderCallback: AURenderCallback = { refCon, _, _, _, inNumberFrames, ioData in
    let engine = Unmanaged<ABAudioEngine>.fromOpaque(refCon).takeUnretainedValue()
    return engine.render(frameCount: inNumberFrames, ioData: ioData)
}
