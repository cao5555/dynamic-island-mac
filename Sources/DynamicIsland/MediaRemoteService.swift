import Foundation
import AppKit
import Combine

/// Remote-control commands of the private MediaRemote framework.
enum MRCommand: UInt {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case stop = 3
    case nextTrack = 4
    case previousTrack = 5
    case volumeUp = 6
    case volumeDown = 7
    case toggleMute = 8
}

struct NowPlayingInfo: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval?
    var elapsedTime: TimeInterval?
    var playbackRate: Double
    var identifier: String?
}

/// Reads "Now Playing" and sends control commands to any player through the system MediaRemote
/// framework, the same channel used by Control Center and the keyboard media keys.
final class MediaRemoteService: ObservableObject {
    @Published private(set) var info: NowPlayingInfo?
    @Published private(set) var isPlaying = false
    @Published private(set) var appPID: pid_t = 0
    @Published private(set) var appName: String?
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var lastUpdate = Date()
    @Published private(set) var isAvailable = false
    @Published var statusMessage: String?

    private enum Key {
        static let title = "kMRMediaRemoteNowPlayingInfoTitle"
        static let artist = "kMRMediaRemoteNowPlayingInfoArtist"
        static let album = "kMRMediaRemoteNowPlayingInfoAlbum"
        static let duration = "kMRMediaRemoteNowPlayingInfoDuration"
        static let elapsed = "kMRMediaRemoteNowPlayingInfoElapsedTime"
        static let rate = "kMRMediaRemoteNowPlayingInfoPlaybackRate"
        static let identifier = "kMRMediaRemoteNowPlayingInfoUniqueIdentifier"
        static let artwork = "kMRMediaRemoteNowPlayingInfoArtworkData"
        static let pidUserInfo = "kMRMediaRemoteNowPlayingApplicationPIDUserInfoKey"
        static let displayNameUserInfo = "kMRMediaRemoteNowPlayingApplicationDisplayNameUserInfoKey"
        static let playingUserInfo = "kMRMediaRemoteNowPlayingApplicationIsPlayingUserInfoKey"
    }

    // Signatures verified against the MediaRemote binary on macOS 27.3 (arm64). The getter
    // functions take a queue and a completion block and return their result as an object.
    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]?) -> Void) -> Void
    private typealias SendFn = @convention(c) (UInt, NSDictionary?) -> Void

    private var handle: UnsafeMutableRawPointer?
    private var registerFn: RegisterFn?
    private var getInfoFn: GetInfoFn?
    private var sendFn: SendFn?
    private let queue = DispatchQueue(label: "dynamicisland.mediaromote", qos: .utility)
    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?
    private var lastArtworkData: Data?
    private var lastIdentifier: String?
    private var didLogFirstResponse = false

    init() {
        load()
    }

    // MARK: Loading

    private func load() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) else {
            statusMessage = L10n.t("media.unavailable.load")
            return
        }
        handle = h
        func sym<T>(_ name: String) -> T? {
            guard let p = dlsym(h, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        registerFn = sym("MRMediaRemoteRegisterForNowPlayingNotifications")
        getInfoFn = sym("MRMediaRemoteGetNowPlayingInfo")
        sendFn = sym("MRMediaRemoteSendCommand") ?? sym("MRMediaRemoteSendRemoteCommand")
        isAvailable = getInfoFn != nil && registerFn != nil
        if !isAvailable {
            statusMessage = L10n.t("media.unavailable.api")
        } else if sendFn == nil {
            statusMessage = L10n.t("media.unavailable.send")
        }
        Log.media.info("MediaRemote available=\(self.isAvailable) send=\(self.sendFn != nil)")
    }

    /// Resolves an exported NSString constant symbol to its real value, falling back to the symbol name.
    private func resolved(_ symbol: String) -> String {
        guard let h = handle, let p = dlsym(h, symbol) else { return symbol }
        let objectPointer = p.assumingMemoryBound(to: UnsafeRawPointer.self).pointee
        return unsafeBitCast(objectPointer, to: NSString.self) as String
    }

    func start() {
        guard isAvailable, observers.isEmpty else { return }
        let names = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationClientStateDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
        ]
        for raw in names {
            let name = Notification.Name(resolved(raw))
            let handler: (Notification) -> Void = { [weak self] note in
                self?.consume(userInfo: note.userInfo)
                self?.refresh()
            }
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: handler))
            observers.append(DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main, using: handler))
        }
        registerFn?(queue)
        Log.media.info("registered for now playing notifications")
        refresh()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    // MARK: Reading

    func refresh() {
        guard let getInfo = getInfoFn else { return }
        getInfo(queue) { [weak self] dict in
            guard let self = self else { return }
            let info = Self.parse(dict)
            let artworkData = dict?[Key.artwork] as? Data
            var image: NSImage?
            if let data = artworkData, data != self.lastArtworkData {
                image = Self.decodeImage(data)
            }
            DispatchQueue.main.async {
                let previous = self.info
                if !self.didLogFirstResponse {
                    self.didLogFirstResponse = true
                    Log.media.info("first now playing response: \(info?.title ?? "nil")")
                }
                if previous != info {
                    self.info = info
                    // Drop the player details when there is no track.
                    if info == nil {
                        self.appPID = 0
                        self.appName = nil
                        self.appIcon = nil
                    }
                    Log.media.info("now playing: \(info?.title ?? "nil") app=\(self.appName ?? "-")")
                }
                self.updatePlayingState()
                if let data = artworkData {
                    if data != self.lastArtworkData {
                        self.lastArtworkData = data
                        self.artwork = image
                    }
                } else {
                    self.lastArtworkData = nil
                    self.artwork = nil
                }
                self.lastUpdate = Date()
            }
        }
    }

    /// The notification userInfo carries the player PID, display name and playback state.
    private func consume(userInfo: [AnyHashable: Any]?) {
        guard let userInfo else { return }
        let pidNumber = userInfo[Key.pidUserInfo] as? NSNumber
        let pid = pidNumber?.int32Value ?? 0
        let displayName = userInfo[Key.displayNameUserInfo] as? String
        let playing = (userInfo[Key.playingUserInfo] as? NSNumber)?.boolValue
        DispatchQueue.main.async {
            if pid > 0, pid != self.appPID {
                self.appPID = pid
                let app = NSRunningApplication(processIdentifier: pid)
                if displayName == nil { self.appName = app?.localizedName }
                self.appIcon = app?.icon
                let shownName = self.appName ?? "unknown"
                Log.media.info("player pid=\(pid) name=\(shownName)")
            }
            if let displayName, !displayName.isEmpty, displayName != self.appName {
                self.appName = displayName
            }
            if let playing, playing != self.isPlaying { self.isPlaying = playing }
        }
    }

    /// A playback rate above zero counts as playing.
    private func updatePlayingState() {
        let playing = (info?.playbackRate ?? 0) > 0
        if isPlaying != playing { isPlaying = playing }
    }

    private static func parse(_ dict: [String: Any]?) -> NowPlayingInfo? {
        guard let dict, let title = dict[Key.title] as? String, !title.isEmpty else { return nil }
        func num(_ k: String) -> Double? { (dict[k] as? NSNumber)?.doubleValue }
        return NowPlayingInfo(
            title: title,
            artist: dict[Key.artist] as? String ?? "",
            album: dict[Key.album] as? String ?? "",
            duration: num(Key.duration),
            elapsedTime: num(Key.elapsed),
            playbackRate: num(Key.rate) ?? 0,
            identifier: dict[Key.identifier] as? String
        )
    }

    private static func decodeImage(_ data: Data) -> NSImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    /// Current playback position in seconds; stays put while paused.
    var position: TimeInterval {
        let elapsed = info?.elapsedTime ?? 0
        let rate = isPlaying ? (info?.playbackRate == 0 ? 1 : (info?.playbackRate ?? 1)) : 0
        return max(0, elapsed + rate * lastUpdate.timeIntervalSinceNow)
    }

    var progress: Double {
        guard let d = info?.duration, d > 0 else { return 0 }
        return min(1, max(0, position / d))
    }

    // MARK: Control

    func send(_ command: MRCommand) {
        guard let send = sendFn else { return }
        Log.media.info("send command \(command.rawValue)")
        send(command.rawValue, nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.refresh() }
    }

    func openPlayer() {
        guard appPID > 0, let app = NSRunningApplication(processIdentifier: appPID) else { return }
        app.activate()
    }

    #if DEBUG
    func injectForPreview(info: NowPlayingInfo?, isPlaying: Bool, appName: String?) {
        self.info = info
        self.isPlaying = isPlaying
        self.appName = appName
        self.lastUpdate = Date()
    }
    #endif
}
