import Foundation
import AppKit
import Combine
import UserNotifications

/// Global service container shared by every island window and the settings window.
final class AppServices: ObservableObject {
    static let shared = AppServices()

    let settings = AppSettings.shared
    let media = MediaRemoteService()
    let timers = TimerService()
    let activities = ActivityStore()
    let bluetooth = BluetoothService()
    let audio = SystemAudioService()
    let audioActivity = AudioActivityService()

    /// Asks every island to expand briefly (seconds).
    let peek = PassthroughSubject<TimeInterval, Never>()
    /// Asks every island to collapse.
    let collapse = PassthroughSubject<Void, Never>()

    var openSettingsHandler: (() -> Void)?
    private var isStarted = false

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true
        timers.onFinish = { [weak self] t in self?.timerDidFinish(t) }
        media.start()
        timers.start()
        bluetooth.start()
        audio.start()
        audioActivity.start()
    }

    // MARK: Timer finished

    private func timerDidFinish(_ t: TimerItem) {
        if settings.soundOnFinish { playFinishSound() }
        if settings.notifyOnFinish {
            let title = t.label.isEmpty ? L10n.t("notify.timerFinished") : L10n.t("notify.timerNamedFinished", t.label)
            postNotification(title: title, body: L10n.t("notify.timeIsUp"))
        }
        if settings.peekOnFinish { peek.send(6) }
    }

    private func playFinishSound() {
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.55) {
                guard let base = NSSound(named: NSSound.Name("Glass")) else { return }
                (base.copy() as? NSSound)?.play()
            }
        }
    }

    func requestNotificationPermission(_ completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                if granted {
                    UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
                }
                completion(granted)
            }
        }
    }

    private func postNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: URL scheme (for Shortcuts and scripts)

    func handle(url: URL) {
        let type = (url.host ?? "").lowercased()
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func q(_ key: String) -> String? { items.first { $0.name == key }?.value }

        switch type {
        case "timer", "timers":
            if q("dismiss") == "1" || q("cancel") == "1" {
                timers.cancelAllTimers()
                return
            }
            let minutes = Double(q("minutes") ?? "") ?? 0
            let seconds = Double(q("seconds") ?? "") ?? 0
            let label = q("label") ?? ""
            timers.startTimer(seconds: minutes > 0 ? minutes * 60 : (seconds > 0 ? seconds : 300), label: label)
            peek.send(3)

        case "stopwatch":
            switch (q("action") ?? "toggle").lowercased() {
            case "start": timers.startStopwatch()
            case "stop", "pause": timers.stopStopwatch()
            case "reset", "dismiss": timers.dismissStopwatch()
            default:
                if let sw = timers.stopwatch { sw.isRunning ? timers.stopStopwatch() : timers.startStopwatch() } else { timers.startStopwatch() }
            }
            peek.send(2)

        case "activity":
            let title = q("title") ?? L10n.t("activity.defaultTitle")
            let id = q("id") ?? title
            if q("dismiss") == "1" {
                activities.dismiss(id: id)
                return
            }
            let progress = q("progress").flatMap { Double($0) }.map { min(1, max(0, $0)) }
            let symbolName = q("symbol") ?? "bolt.fill"
            let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) != nil ? symbolName : "bolt.fill"
            let activity = CustomActivity(
                id: id,
                title: title,
                message: q("message") ?? q("subtitle") ?? "",
                progress: progress,
                symbol: symbol,
                color: IslandColor.parse(q("color")) ?? .blue
            )
            activities.upsert(activity, duration: Double(q("duration") ?? "0") ?? 0)
            peek.send(2.5)

        case "nowplaying", "music":
            switch (q("action") ?? "toggle").lowercased() {
            case "play": media.send(.play)
            case "pause": media.send(.pause)
            case "next": media.send(.nextTrack)
            case "previous", "prev": media.send(.previousTrack)
            default: media.send(.togglePlayPause)
            }

        case "show":
            peek.send(Double(q("duration") ?? "30") ?? 30)

        case "hide":
            collapse.send()

        // visibility?mode=always | activeOnly (case-insensitive)
        case "visibility", "mode":
            if let raw = q("mode"),
               let mode = VisibilityMode.allCases.first(where: { $0.rawValue.lowercased() == raw.lowercased() }) {
                settings.visibility = mode
            }

        // language?lang=system | zh | en (case-insensitive)
        case "language", "lang":
            if let raw = q("lang"),
               let language = AppLanguage.allCases.first(where: { $0.rawValue.lowercased() == raw.lowercased() }) {
                settings.language = language
            }

        default:
            break
        }
    }
}

/// Shows notifications even while the app is in the foreground.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                               willPresent notification: UNNotification,
                               withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
