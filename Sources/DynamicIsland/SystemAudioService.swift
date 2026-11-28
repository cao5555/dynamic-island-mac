import Foundation
import CoreAudio
import Combine

/// System output volume (the device volume shown in the menu bar).
final class SystemAudioService: ObservableObject {
    @Published private(set) var volume: Double = 0.5
    @Published private(set) var isMuted = false
    @Published private(set) var isAvailable = false

    private var deviceID: AudioObjectID = 0
    private var timer: Timer?

    private static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        refresh()
    }

    func refresh() {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &size, &id) == noErr, id != 0 else {
            setAvailable(false)
            return
        }
        var vol: Float32 = 0
        size = UInt32(MemoryLayout<Float32>.size)
        var addr = Self.volumeAddress
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &vol) == noErr else {
            setAvailable(false)
            return
        }
        deviceID = id
        var muted: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var newMuted = false
        if AudioObjectGetPropertyData(id, &muteAddr, 0, nil, &size, &muted) == noErr {
            newMuted = muted != 0
        }
        if abs(volume - Double(vol)) > 0.001 { volume = Double(vol) }
        if isMuted != newMuted { isMuted = newMuted }
        if !isAvailable {
            isAvailable = true
            Log.audio.info("volume available, device=\(id)")
        }
    }

    private func setAvailable(_ value: Bool) {
        if isAvailable != value { isAvailable = value }
    }

    func setVolume(_ value: Double) {
        let clamped = min(1, max(0, value))
        var f = Float32(clamped)
        var addr = Self.volumeAddress
        AudioObjectSetPropertyData(deviceID, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &f)
        volume = clamped
    }
}
