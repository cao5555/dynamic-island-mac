import Foundation
import AppKit
import CoreAudio
import Combine

/// An app that is currently rendering audio but does not publish a "Now Playing" session to the
/// system, so MediaRemote cannot see it (Electron players such as 汽水音乐 behave this way).
struct AudioActivity: Equatable {
    /// Process that owns the audio stream; usually a helper of the app.
    let pid: pid_t
    /// Bundle id of the owning application.
    let bundleID: String
    let appName: String
    /// Process id of the owning application, used to bring it to the front.
    let appPID: pid_t
    let icon: NSImage?

    static func == (lhs: AudioActivity, rhs: AudioActivity) -> Bool {
        lhs.pid == rhs.pid && lhs.bundleID == rhs.bundleID && lhs.appPID == rhs.appPID
    }
}

/// Finds the app that is playing sound right now by asking Core Audio which processes own a running
/// output stream. This works for players that never report anything to the system, and it needs no
/// special permission. Track title, artwork and progress are not exposed by Core Audio, so only the
/// app itself can be shown for those players.
final class AudioActivityService: ObservableObject {
    @Published private(set) var activity: AudioActivity?
    /// False once the system turns out not to support the per-process properties (macOS < 14.4).
    @Published private(set) var isAvailable = true

    private var timer: Timer?
    /// Bundle ids are cached per audio object: reading a CFString property hands back a reference
    /// that would otherwise leak, and process objects are stable for the life of a process.
    private var bundleCache: [AudioObjectID: String] = [:]

    // MARK: Lifecycle

    func start() {
        guard timer == nil else { return }
        refresh()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: Detection

    func refresh() {
        let detected = detect()
        guard detected != activity else { return }
        activity = detected
        if let d = detected {
            Log.media.info("external playback: \(d.appName) [\(d.bundleID)] pid=\(d.pid) app=\(d.appPID)")
        } else {
            Log.media.info("external playback: none")
        }
    }

    private func detect() -> AudioActivity? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = HAL.address(HAL.processList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else {
            // Older systems have no per-process objects at all.
            if isAvailable { isAvailable = false }
            return nil
        }
        if !isAvailable { isAvailable = true }

        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return nil }
        pruneCache(keeping: Set(objects))

        let apps = NSWorkspace.shared.runningApplications
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownBundle = Bundle.main.bundleIdentifier

        for object in objects {
            guard Self.outputRunning(object), let pid = Self.pid(of: object), pid != ownPID else { continue }
            guard let rawBundle = bundleID(of: object), !rawBundle.isEmpty, !Self.isSystemNoise(rawBundle) else { continue }
            guard let app = Self.ownerApp(for: rawBundle, pid: pid, in: apps) else { continue }
            // Never report the island itself.
            if app.bundleIdentifier == ownBundle && app.processIdentifier == ownPID { continue }
            return AudioActivity(pid: pid,
                                 bundleID: app.bundleIdentifier ?? rawBundle,
                                 appName: app.localizedName ?? rawBundle,
                                 appPID: app.processIdentifier,
                                 icon: app.icon)
        }
        return nil
    }

    /// Maps a helper process to the application that owns it, e.g.
    /// `com.soda.music.helper` -> `com.soda.music`, `com.google.Chrome.helper.renderer` -> `com.google.Chrome`.
    private static func ownerApp(for bundleID: String, pid: pid_t, in apps: [NSRunningApplication]) -> NSRunningApplication? {
        func regular(_ app: NSRunningApplication) -> Bool { app.activationPolicy == .regular }

        if let exact = apps.first(where: { $0.bundleIdentifier == bundleID && regular($0) }) { return exact }
        var candidate = bundleID
        while let dot = candidate.lastIndex(of: ".") {
            candidate = String(candidate[candidate.startIndex..<dot])
            if let app = apps.first(where: { $0.bundleIdentifier == candidate && regular($0) }) { return app }
        }
        // Some players render audio from their own process.
        if let self1 = NSRunningApplication(processIdentifier: pid), regular(self1) { return self1 }
        return nil
    }

    /// System daemons and speech/Siri helpers also own audio streams; they are never "the player".
    private static func isSystemNoise(_ bundleID: String) -> Bool {
        let blocked = ["com.apple.audio.", "com.apple.mediaremoted", "systemsoundserverd",
                       "com.apple.coreaudio", "com.apple.accessibility.", "com.apple.CoreSpeech",
                       "com.apple.speech", "com.apple.assistant", "com.apple.Siri"]
        return blocked.contains { bundleID.hasPrefix($0) }
    }

    // MARK: Bringing the player forward

    func openApp() {
        guard let a = activity,
              let app = NSRunningApplication(processIdentifier: a.appPID) ?? NSRunningApplication(processIdentifier: a.pid)
        else { return }
        app.activate()
    }

    // MARK: Core Audio plumbing

    private enum HAL {
        // FourCC selectors from AudioHardware.h. The per-process ones exist since macOS 14.4; on
        // older systems reading them simply fails and detection stays inactive.
        static let processList: AudioObjectPropertySelector = 0x70727323      // 'prs#'
        static let pid: AudioObjectPropertySelector = 0x70706964             // 'ppid'
        static let bundleID: AudioObjectPropertySelector = 0x70626964        // 'pbid'
        static let isRunningOutput: AudioObjectPropertySelector = 0x7069726F // 'piro'

        static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector,
                                       mScope: kAudioObjectPropertyScopeGlobal,
                                       mElement: kAudioObjectPropertyElementMain)
        }
    }

    private func bundleID(of object: AudioObjectID) -> String? {
        if let cached = bundleCache[object] { return cached }
        let value = Self.string(of: object, HAL.bundleID)
        bundleCache[object] = value
        return value
    }

    private func pruneCache(keeping objects: Set<AudioObjectID>) {
        guard bundleCache.count > objects.count else { return }
        bundleCache = bundleCache.filter { objects.contains($0.key) }
    }

    private static func outputRunning(_ object: AudioObjectID) -> Bool {
        var address = HAL.address(HAL.isRunningOutput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return false }
        return value != 0
    }

    private static func pid(of object: AudioObjectID) -> pid_t? {
        var address = HAL.address(HAL.pid)
        var value: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr, value > 0 else { return nil }
        return value
    }

    /// Reads a CFString property. The returned reference is intentionally kept alive by the caller
    /// cache instead of being released, because the ownership rule of the HAL getters is not
    /// documented for every property.
    private static func string(of object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = HAL.address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var raw: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &raw) { pointer in
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer)
        }
        guard status == noErr, let value = raw else { return nil }
        return value.takeUnretainedValue() as String
    }

    #if DEBUG
    func injectForPreview(_ sample: AudioActivity?) {
        activity = sample
    }
    #endif
}
