import SwiftUI
import Combine

// MARK: - Colors

enum IslandColor {
    static func parse(_ raw: String?) -> Color? {
        guard var s = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 6, let v = UInt32(s, radix: 16) {
            return Color(red: Double((v >> 16) & 0xFF) / 255,
                         green: Double((v >> 8) & 0xFF) / 255,
                         blue: Double(v & 0xFF) / 255)
        }
        switch s {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "mint": return .mint
        case "teal": return .teal
        case "cyan": return .cyan
        case "blue": return .blue
        case "indigo": return .indigo
        case "purple": return .purple
        case "pink": return .pink
        case "brown": return .brown
        case "white": return .white
        case "gray", "grey": return .gray
        default: return nil
        }
    }
}

// MARK: - Time formatting

enum TimeFormat {
    /// 1:05 / 1:05:09
    static func clock(_ t: TimeInterval, allowHours: Bool = true) -> String {
        let s = max(0, Int(t.rounded(.down)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 && allowHours { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    /// 1h 5m / 5m / 45s, localized.
    static func short(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        if s >= 3600 { return L10n.t("time.hm", s / 3600, (s % 3600) / 60) }
        if s >= 60 {
            return s % 60 == 0 ? L10n.t("time.m", s / 60) : L10n.t("time.ms", s / 60, s % 60)
        }
        return L10n.t("time.s", s)
    }
}

// MARK: - Custom Live Activities (the macOS counterpart of third-party iOS Live Activities)

struct CustomActivity: Identifiable, Equatable {
    let id: String
    var title: String
    var message: String
    var progress: Double?
    var symbol: String
    var color: Color
}

final class ActivityStore: ObservableObject {
    @Published private(set) var custom: [CustomActivity] = []
    private var expiry: [String: Timer] = [:]

    func upsert(_ activity: CustomActivity, duration: TimeInterval?) {
        custom.removeAll { $0.id == activity.id }
        custom.append(activity)
        expiry[activity.id]?.invalidate()
        expiry[activity.id] = nil
        if let d = duration, d > 0 {
            let id = activity.id
            expiry[id] = Timer.scheduledTimer(withTimeInterval: d, repeats: false) { [weak self] _ in
                self?.dismiss(id: id)
            }
        }
    }

    func dismiss(id: String) {
        expiry[id]?.invalidate()
        expiry[id] = nil
        custom.removeAll { $0.id == id }
    }

    func dismissAll() {
        expiry.values.forEach { $0.invalidate() }
        expiry.removeAll()
        custom.removeAll()
    }
}

// MARK: - Timer / Stopwatch

final class TimerItem: ObservableObject, Identifiable {
    let id = UUID()
    let label: String
    let duration: TimeInterval
    let createdAt = Date()
    @Published var endAt: Date?
    @Published var remaining: TimeInterval
    @Published var isFinished = false

    init(label: String, duration: TimeInterval) {
        self.label = label
        self.duration = max(1, duration)
        self.endAt = Date().addingTimeInterval(self.duration)
        self.remaining = self.duration
    }

    var isPaused: Bool { endAt == nil }

    func timeLeft(at date: Date = Date()) -> TimeInterval {
        if isFinished { return 0 }
        if let e = endAt { return max(0, e.timeIntervalSince(date)) }
        return remaining
    }

    func progress(at date: Date = Date()) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - timeLeft(at: date) / duration))
    }
}

final class StopwatchItem: ObservableObject, Identifiable {
    let id = UUID()
    @Published private(set) var startedAt: Date?
    @Published private(set) var accumulated: TimeInterval = 0
    @Published private(set) var laps: [TimeInterval] = []

    var isRunning: Bool { startedAt != nil }

    func elapsed(at date: Date = Date()) -> TimeInterval {
        accumulated + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    func pause(at date: Date = Date()) {
        guard let s = startedAt else { return }
        accumulated += date.timeIntervalSince(s)
        startedAt = nil
    }

    func resume(at date: Date = Date()) {
        guard startedAt == nil else { return }
        startedAt = date
    }

    func lap(at date: Date = Date()) {
        guard isRunning else { return }
        laps.append(elapsed(at: date))
    }
}

final class TimerService: ObservableObject {
    @Published private(set) var timers: [TimerItem] = []
    @Published private(set) var stopwatch: StopwatchItem?
    @Published private(set) var now = Date()
    var onFinish: ((TimerItem) -> Void)?

    private var ticker: Timer?

    func start() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        now = Date()
        for t in timers where !t.isFinished && t.endAt != nil && t.timeLeft(at: now) <= 0 {
            t.endAt = nil
            t.remaining = 0
            t.isFinished = true
            Log.timers.info("timer finished '\(t.label)'")
            onFinish?(t)
        }
    }

    // MARK: Timers

    func startTimer(seconds: TimeInterval, label: String) {
        guard seconds > 0 else { return }
        Log.timers.info("start timer \(seconds)s '\(label)'")
        timers.insert(TimerItem(label: label.trimmingCharacters(in: .whitespaces), duration: seconds), at: 0)
    }

    func toggle(_ t: TimerItem) {
        guard !t.isFinished else { return }
        if t.isPaused {
            t.endAt = Date().addingTimeInterval(t.remaining)
        } else {
            t.remaining = t.timeLeft()
            t.endAt = nil
        }
    }

    func cancel(_ t: TimerItem) {
        timers.removeAll { $0.id == t.id }
    }

    func addMinute(_ t: TimerItem, minutes: Double = 1) {
        let extra = minutes * 60
        if let e = t.endAt {
            t.endAt = e.addingTimeInterval(extra)
        } else if t.isFinished {
            t.isFinished = false
            t.remaining = extra
        } else {
            t.remaining += extra
        }
    }

    func cancelAllTimers() {
        timers.removeAll()
    }

    #if DEBUG
    func insertForPreview(_ t: TimerItem) {
        timers.append(t)
    }
    #endif

    // MARK: Stopwatch

    func startStopwatch() {
        if stopwatch == nil { stopwatch = StopwatchItem() }
        stopwatch?.resume()
    }

    func stopStopwatch() {
        stopwatch?.pause()
    }

    func dismissStopwatch() {
        stopwatch = nil
    }
}
