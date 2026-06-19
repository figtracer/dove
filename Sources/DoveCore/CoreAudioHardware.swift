import AudioToolbox
import CoreAudio
import Foundation

public struct DeviceSampleRateStatus: Equatable {
    public let requested: Double
    public let before: Double?
    public let after: Double?
    public let changed: Bool

    public var displayText: String {
        guard let after else {
            return "default output rate unavailable"
        }

        let afterText = "\(Int(after.rounded())) Hz"
        if abs(after - requested) < 0.5 {
            return "device \(afterText)"
        }

        return "device \(afterText), file \(Int(requested.rounded())) Hz"
    }
}

enum CoreAudioHardware {
    static func alignDefaultOutputSampleRate(to requestedRate: Double) -> DeviceSampleRateStatus {
        guard let deviceID = defaultOutputDeviceID(),
              let before = nominalSampleRate(deviceID: deviceID) else {
            return DeviceSampleRateStatus(requested: requestedRate, before: nil, after: nil, changed: false)
        }

        if abs(before - requestedRate) < 0.5 {
            return DeviceSampleRateStatus(requested: requestedRate, before: before, after: before, changed: false)
        }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var isSettable = DarwinBoolean(false)
        let settableStatus = AudioObjectIsPropertySettable(deviceID, &address, &isSettable)
        if settableStatus == noErr, isSettable.boolValue {
            var rate = requestedRate
            let size = UInt32(MemoryLayout<Double>.size)
            _ = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &rate)
        }

        let after = nominalSampleRate(deviceID: deviceID)
        return DeviceSampleRateStatus(
            requested: requestedRate,
            before: before,
            after: after,
            changed: after.map { abs($0 - before) >= 0.5 } ?? false
        )
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != 0 else {
            return nil
        }
        return deviceID
    }

    private static func nominalSampleRate(deviceID: AudioDeviceID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate = Double(0)
        var size = UInt32(MemoryLayout<Double>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &rate)
        guard status == noErr, rate > 0 else {
            return nil
        }
        return rate
    }
}
