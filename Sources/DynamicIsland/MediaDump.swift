#if DEBUG
import Foundation
import AppKit

/// Debug helper: `DynamicIsland --media-dump <seconds> [output.log]` writes everything the system
/// reports about "Now Playing" to a log file, so it can be checked which players publish metadata.
@MainActor
enum MediaDump {
    static func run(seconds: Double, outPath: String) {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) else {
            print("MediaRemote not loadable")
            return
        }
        typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]?) -> Void) -> Void
        typealias GetPIDFn = @convention(c) (DispatchQueue, @escaping (Int32) -> Void) -> Void
        func sym<T>(_ name: String) -> T? {
            guard let p = dlsym(h, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        guard let getInfo: GetInfoFn = sym("MRMediaRemoteGetNowPlayingInfo") else {
            print("MRMediaRemoteGetNowPlayingInfo missing")
            return
        }
        let getPID: GetPIDFn? = sym("MRMediaRemoteGetNowPlayingApplicationPID")

        try? "".write(toFile: outPath, atomically: true, encoding: .utf8)
        func write(_ line: String) {
            print(line)
            if let fh = FileHandle(forWritingAtPath: outPath) {
                fh.seekToEndOfFile()
                fh.write((line + "\n").data(using: .utf8)!)
                try? fh.close()
            }
        }

        let audio = SystemAudioService()
        write("--- media dump started, watching \(Int(seconds))s ---")
        let deadline = Date().addingTimeInterval(seconds)
        var last = ""

        while Date() < deadline {
            var dict: [String: Any]?
            var pid: Int32 = 0
            let sem = DispatchSemaphore(value: 0)
            getInfo(DispatchQueue.global()) { d in
                dict = d
                sem.signal()
            }
            _ = sem.wait(timeout: .now() + 2)
            if let getPID {
                let sem2 = DispatchSemaphore(value: 0)
                getPID(DispatchQueue.global()) { p in
                    pid = p
                    sem2.signal()
                }
                _ = sem2.wait(timeout: .now() + 2)
            }
            var lines: [String] = []
            let title = dict?["kMRMediaRemoteNowPlayingInfoTitle"] as? String
            let artist = dict?["kMRMediaRemoteNowPlayingInfoArtist"] as? String
            let rate = (dict?["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue
            let keys = (dict?.keys.sorted() ?? []).joined(separator: ",")
            lines.append("info title=\(title ?? "nil") artist=\(artist ?? "nil") rate=\(rate.map { String($0) } ?? "nil") pid=\(pid) keys=[\(keys)]")
            if pid > 0, let app = NSRunningApplication(processIdentifier: pid) {
                lines.append("   player=\(app.localizedName ?? "?") bundle=\(app.bundleIdentifier ?? "?")")
            }
            lines.append("   audio available=\(audio.isAvailable) volume=\(audio.volume)")

            // Anything running a CoreAudio output stream, regardless of Now Playing support.
            let playing = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy != .prohibited }
                .map { "\($0.localizedName ?? "?") [\($0.bundleIdentifier ?? "?")]" }
            lines.append("   apps=\(playing.joined(separator: " | "))")

            let cur = lines.joined(separator: "\n")
            if cur != last {
                write(cur)
                last = cur
            }
            RunLoop.main.run(until: Date().addingTimeInterval(1))
        }
        write("--- media dump finished ---")
    }
}
#endif
