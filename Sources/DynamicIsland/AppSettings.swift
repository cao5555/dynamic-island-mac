import Foundation
import Combine
import ServiceManagement
import AppKit

/// When the pill is visible.
enum VisibilityMode: String, CaseIterable, Identifiable {
    /// The pill is always fixed at the top of the desktop; a small pill is shown when idle.
    case always
    /// Hidden completely until an activity appears.
    case activeOnly

    var id: String { rawValue }

    var titleKey: String {
        self == .always ? "visibility.always" : "visibility.activeOnly"
    }

    var detailKey: String {
        self == .always ? "visibility.always.detail" : "visibility.activeOnly.detail"
    }
}

/// User preferences, all persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let d: UserDefaults

    @Published var visibility: VisibilityMode { didSet { d.set(visibility.rawValue, forKey: K.visibility) } }
    @Published var expandedWidth: Double { didSet { d.set(expandedWidth, forKey: K.expandedWidth) } }
    /// Gap between the top of the screen and the pill; 0 means automatic.
    @Published var topInset: Double { didSet { d.set(topInset, forKey: K.topInset) } }
    @Published var allDisplays: Bool { didSet { d.set(allDisplays, forKey: K.allDisplays) } }
    @Published var showInFullScreen: Bool { didSet { d.set(showInFullScreen, forKey: K.showInFullScreen) } }
    @Published var peekOnFinish: Bool { didSet { d.set(peekOnFinish, forKey: K.peekOnFinish) } }
    @Published var quickTimers: String { didSet { d.set(quickTimers, forKey: K.quickTimers) } }
    @Published var soundOnFinish: Bool { didSet { d.set(soundOnFinish, forKey: K.soundOnFinish) } }
    @Published var notifyOnFinish: Bool { didSet { d.set(notifyOnFinish, forKey: K.notifyOnFinish) } }
    @Published var launchAtLogin: Bool { didSet { applyLaunchAtLogin(launchAtLogin) } }
    @Published var language: AppLanguage {
        didSet {
            d.set(language.rawValue, forKey: K.language)
            L10n.language = language
        }
    }
    @Published var statusMessage: String?

    private enum K {
        static let visibility = "visibility"
        static let hideWhenIdle = "hideWhenIdle"
        static let expandedWidth = "expandedWidth"
        static let topInset = "topInset"
        static let allDisplays = "allDisplays"
        static let showInFullScreen = "showInFullScreen"
        static let peekOnFinish = "peekOnFinish"
        static let quickTimers = "quickTimers"
        static let soundOnFinish = "soundOnFinish"
        static let notifyOnFinish = "notifyOnFinish"
        static let language = "language"
    }

    private(set) var isLoaded = false

    init(defaults: UserDefaults = .standard) {
        d = defaults
        // "visibility" replaces the older boolean "hideWhenIdle"; migrate if needed.
        if let raw = defaults.string(forKey: K.visibility), let mode = VisibilityMode(rawValue: raw) {
            visibility = mode
        } else if defaults.object(forKey: K.hideWhenIdle) != nil {
            visibility = defaults.bool(forKey: K.hideWhenIdle) ? .activeOnly : .always
        } else {
            visibility = .always
        }
        expandedWidth = (defaults.object(forKey: K.expandedWidth) as? Double) ?? 640
        topInset = (defaults.object(forKey: K.topInset) as? Double) ?? 0
        allDisplays = (defaults.object(forKey: K.allDisplays) as? Bool) ?? true
        showInFullScreen = (defaults.object(forKey: K.showInFullScreen) as? Bool) ?? true
        peekOnFinish = (defaults.object(forKey: K.peekOnFinish) as? Bool) ?? true
        quickTimers = (defaults.object(forKey: K.quickTimers) as? String) ?? "1,3,5,10,15,30,60"
        soundOnFinish = (defaults.object(forKey: K.soundOnFinish) as? Bool) ?? true
        notifyOnFinish = defaults.bool(forKey: K.notifyOnFinish)
        let initialLanguage = AppLanguage(rawValue: defaults.string(forKey: K.language) ?? "") ?? .system
        L10n.language = initialLanguage
        language = initialLanguage
        launchAtLogin = SMAppService.mainApp.status == .enabled
        isLoaded = true
    }

    var quickTimerMinutes: [Double] {
        quickTimers
            .split(whereSeparator: { ",， ".contains($0) })
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0 > 0 && $0 <= 24 * 60 }
            .prefix(8)
            .map { $0 }
    }

    private func applyLaunchAtLogin(_ on: Bool) {
        guard isLoaded else { return }
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            statusMessage = nil
        } catch {
            statusMessage = L10n.t("settings.loginError", error.localizedDescription)
        }
    }
}
