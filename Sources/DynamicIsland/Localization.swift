import Foundation

/// User-selectable UI language.
enum AppLanguage: String, CaseIterable, Identifiable {
    /// Follow the macOS system language (Chinese for any zh locale, English otherwise).
    case system
    case zh
    case en

    var id: String { rawValue }

    var titleKey: String { "language.\(rawValue)" }
}

/// Runtime string lookup for Chinese and English.
///
/// A plain dictionary is used instead of String Catalogs because the language can be
/// switched while the app is running; SwiftUI resolves catalogs by system language only.
/// Every view that displays localized text observes `AppSettings`, so changing the
/// language republishes the settings object and re-renders the views.
enum L10n {
    private static let lock = NSLock()
    private static var storedLanguage: AppLanguage = .system

    /// Currently selected language; kept in sync with `AppSettings.language`.
    static var language: AppLanguage {
        get { lock.lock(); defer { lock.unlock() }; return storedLanguage }
        set { lock.lock(); storedLanguage = newValue; lock.unlock() }
    }

    /// The language actually in use once "system" has been resolved.
    static var effective: AppLanguage {
        if language != .system { return language }
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("zh") ? .zh : .en
    }

    static func t(_ key: String) -> String {
        guard let entry = table[key] else { return key }
        return effective == .zh ? entry.zh : entry.en
    }

    static func t(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    // MARK: - String table

    private static let table: [String: (zh: String, en: String)] = [
        // Common
        "common.connected": ("已连接", "Connected"),
        "common.timer": ("计时器", "Timer"),
        "common.stopwatch": ("秒表", "Stopwatch"),
        "common.ok": ("好", "OK"),
        "common.pause": ("暂停", "Pause"),
        "common.resume": ("继续", "Resume"),

        // Durations
        "time.hm": ("%ld小时%ld分", "%ldh %ldm"),
        "time.m": ("%ld分", "%ldm"),
        "time.ms": ("%ld分%ld秒", "%ldm %lds"),
        "time.s": ("%ld秒", "%lds"),

        // Visibility
        "visibility.always": ("固定在桌面上方", "Always on Desktop"),
        "visibility.activeOnly": ("仅有活动时显示", "Only When Active"),
        "visibility.always.detail": ("常驻在屏幕顶部，没有活动时显示一个小药丸。", "The pill stays at the top of the screen; a small pill is shown when nothing is happening."),
        "visibility.activeOnly.detail": ("没有活动时完全隐藏，出现活动时自动显示。", "Hidden entirely when there is nothing to show; appears as soon as an activity starts."),

        // Language
        "language.system": ("跟随系统", "System"),
        "language.zh": ("简体中文", "简体中文"),
        "language.en": ("English", "English"),

        // Island
        "island.empty": ("暂无实时活动\n可从下方快速开始计时或秒表，右键打开菜单",
                         "No Live Activities\nStart a timer or the stopwatch below; right-click for the menu"),
        "island.dismiss": ("知道了", "Done"),
        "island.addMinute": ("+1分", "+1 min"),
        "island.laps": ("秒表 · 已计次 %ld", "Stopwatch · %ld laps"),
        "island.lap": ("计次", "Lap"),

        // Context menu
        "menu.play": ("播放", "Play"),
        "menu.pause": ("暂停", "Pause"),
        "menu.next": ("下一首", "Next Track"),
        "menu.previous": ("上一首", "Previous Track"),
        "menu.startTimer": ("开始计时器", "Start Timer"),
        "menu.cancelAllTimers": ("取消全部计时器", "Cancel All Timers"),
        "menu.pauseStopwatch": ("暂停秒表", "Pause Stopwatch"),
        "menu.resumeStopwatch": ("继续秒表", "Resume Stopwatch"),
        "menu.closeStopwatch": ("关闭秒表", "Close Stopwatch"),
        "menu.startStopwatch": ("开始秒表", "Start Stopwatch"),
        "menu.clearActivities": ("清除全部实时活动", "Clear All Live Activities"),
        "menu.visibility": ("显示方式", "Show"),
        "menu.pin": ("固定灵动岛", "Keep Expanded"),
        "menu.unpin": ("取消固定灵动岛", "Stop Keeping Expanded"),
        "menu.settings": ("设置…", "Settings…"),
        "menu.language": ("语言", "Language"),
        "menu.launchAtLogin": ("登录时启动", "Open at Login"),
        "menu.quit": ("退出灵动岛", "Quit Dynamic Island"),

        // Notifications
        "notify.timerFinished": ("计时器已结束", "Timer Finished"),
        "notify.timerNamedFinished": ("计时器「%@」已结束", "Timer “%@” Finished"),
        "notify.timeIsUp": ("时间到", "Time's up"),
        "activity.defaultTitle": ("实时活动", "Live Activity"),

        // Media service status
        "media.unavailable.load": ("无法加载系统 MediaRemote 框架，媒体功能不可用。", "The system media framework could not be loaded. Media features are disabled."),
        "media.unavailable.api": ("当前系统的 MediaRemote 接口与预期不符，媒体功能不可用。", "The system media interface differs from what this app expects. Media features are disabled."),
        "media.unavailable.send": ("可以读取播放信息，但无法发送播放控制指令。", "Now Playing can be read, but playback control is not available."),
        "media.external.compact": ("正在播放", "Playing"),
        "media.external.detail": ("正在播放 · 未向系统上报曲目", "Playing · track info not reported"),
        "media.external.open": ("打开应用", "Open app"),

        // Settings
        "settings.appearance": ("外观", "Appearance"),
        "settings.visibility": ("显示方式", "Show"),
        "settings.expandedWidth": ("展开宽度", "Expanded width"),
        "settings.topInset": ("距屏幕顶部", "Distance from top"),
        "settings.topInset.auto": ("自动", "Auto"),
        "settings.behavior": ("行为", "Behavior"),
        "settings.allDisplays": ("在所有显示器上显示", "Show on all displays"),
        "settings.showInFullScreen": ("全屏应用中显示", "Show over full-screen apps"),
        "settings.peekOnFinish": ("计时结束时自动展开", "Expand when a timer finishes"),
        "settings.timers": ("计时器", "Timers"),
        "settings.quickTimers": ("快捷时长（分钟，用逗号分隔）", "Quick durations (minutes, comma-separated)"),
        "settings.soundOnFinish": ("结束时播放提示音", "Play a sound when finished"),
        "settings.notifyOnFinish": ("结束时发送系统通知", "Send a system notification when finished"),
        "settings.general": ("通用", "General"),
        "settings.language": ("语言", "Language"),
        "settings.launchAtLogin": ("登录时自动启动", "Open at login"),
        "settings.permissions": ("权限与状态", "Permissions & Status"),
        "status.media": ("媒体控制", "Media control"),
        "status.bluetooth": ("蓝牙设备", "Bluetooth devices"),
        "status.audio": ("系统音量", "System volume"),
        "status.audio.available": ("可用", "Available"),
        "status.audio.unavailable": ("当前输出设备不支持", "Not supported by the current output device"),
        "status.bluetooth.none": ("暂未读到带电量的已连接设备", "No connected devices with a readable battery"),
        "status.bluetooth.connected": ("已连接系统媒体服务", "Connected to the system media service"),
        "status.permissionHint": ("首次使用媒体控制或蓝牙时，系统可能弹出授权提示；若灵动岛里没有内容，请到「系统设置 › 隐私与安全性」中允许本 App 访问「媒体与 Apple Music」「蓝牙」。",
                                  "The first time media control or Bluetooth is used, macOS may ask for permission. If the island stays empty, allow this app to access “Media & Apple Music” and “Bluetooth” in System Settings › Privacy & Security."),
        "status.openPrivacy": ("打开系统设置的隐私与安全性…", "Open Privacy & Security Settings…"),
        "settings.scripts": ("脚本 / 快捷指令接口", "Script / Shortcuts URL Scheme"),
        "scripts.intro": ("在「终端」或「快捷指令」里用 open 命令把实时活动推进灵动岛：", "Use the open command in Terminal or Shortcuts to push Live Activities to the island:"),
        "scripts.copy": ("拷贝", "Copy"),
        "scripts.params": ("参数：title 标题 · message 副标题 · progress 0~1 · symbol SF Symbol 名 · color 颜色名或 #RRGGBB · duration 自动消失秒数",
                           "Parameters: title · message (subtitle) · progress 0–1 · symbol (SF Symbol name) · color (name or #RRGGBB) · duration (seconds before auto-dismiss)"),
        "settings.alertTitle": ("提示", "Notice"),
        "settings.notifyDenied": ("未获得通知权限，请在系统设置中允许本 App 发送通知。", "Notification permission was not granted. Allow this app to send notifications in System Settings."),
        "settings.loginError": ("无法更新登录项：%@\n请确认 App 位于「应用程序」文件夹中，然后重新打开 App 再试。",
                               "Could not update the login item: %@\nMake sure the app is in the Applications folder, then reopen it and try again."),

        // Script help rows
        "scripts.timer": ("计时器", "Timer"),
        "scripts.stopwatch": ("秒表", "Stopwatch"),
        "scripts.activity": ("实时活动", "Live Activity"),
        "scripts.progress": ("更新进度", "Update progress"),
        "scripts.dismiss": ("移除活动", "Dismiss"),
        "scripts.media": ("媒体控制", "Media control"),
        "scripts.toggle": ("展开 / 收起", "Show / hide"),
    ]
}
