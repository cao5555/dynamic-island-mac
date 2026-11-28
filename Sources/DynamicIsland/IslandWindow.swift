import AppKit
import SwiftUI
import Combine

// MARK: - Geometry

struct IslandGeometry {
    let maxWidth: CGFloat
    let maxHeight: CGFloat
    /// Gap between the top edge of the screen and the pill. The pill floats below the edge
    /// instead of being attached to it.
    let topInset: CGFloat

    static let idle = CGSize(width: 126, height: 30)
    static let single = CGSize(width: 270, height: 36)
    static let double = CGSize(width: 400, height: 36)

    /// Default gap when the user has not chosen one.
    static let defaultTopInset: CGFloat = 6
    /// Corner radius of the expanded panel; the compact pill is always a full capsule.
    static let expandedCornerRadius: CGFloat = 26

    // Vertical metrics of the expanded panel: padding + bottom bar / now playing / activity row / divider / empty state
    static let baseHeight: CGFloat = 24 + 30
    static let nowPlayingHeight: CGFloat = 56 + 21
    static let rowHeight: CGFloat = 36
    static let rowSpacing: CGFloat = 4
    static let dividerHeight: CGFloat = 21
    static let emptyHeight: CGFloat = 78
    static let maxVisibleRows = 6

    static func make(screen: NSScreen, settings: AppSettings) -> IslandGeometry {
        IslandGeometry(maxWidth: min(900, max(360, screen.frame.width - 80)),
                       maxHeight: 332,
                       topInset: topInset(for: screen, settings: settings))
    }

    /// 0 means automatic: clear the notch on notched displays, otherwise hug the top edge.
    static func topInset(for screen: NSScreen, settings: AppSettings) -> CGFloat {
        if settings.topInset > 0 { return settings.topInset }
        let safe = screen.safeAreaInsets.top
        let menuBar = NSStatusBar.system.thickness
        return safe > menuBar + 1 ? safe + 4 : defaultTopInset
    }

    static func preview(width: CGFloat) -> IslandGeometry {
        IslandGeometry(maxWidth: width, maxHeight: 332, topInset: defaultTopInset)
    }

    /// Size of the transparent window that hosts the island (panel area plus the top gap).
    var windowSize: CGSize {
        CGSize(width: maxWidth, height: maxHeight + topInset)
    }

    /// Places activity rows under the height budget and returns the expanded size together with
    /// how many rows of each section are visible.
    /// The window hit-test area, the island size and the panel content all derive from this one
    /// function so that content is never clipped.
    func expandedLayout(settings: AppSettings, metrics: ExpandedMetrics) -> ExpandedLayout {
        func height(_ timers: Int, _ stopwatch: Bool, _ customs: Int) -> CGFloat {
            var h = Self.baseHeight
            if metrics.hasNowPlaying { h += Self.nowPlayingHeight }
            if timers > 0 {
                h += CGFloat(timers) * Self.rowHeight + CGFloat(max(0, timers - 1)) * Self.rowSpacing
                if stopwatch { h += Self.rowHeight + Self.rowSpacing }
                h += Self.dividerHeight
            } else if stopwatch {
                h += Self.rowHeight + Self.dividerHeight
            }
            if customs > 0 {
                h += CGFloat(customs) * Self.rowHeight + CGFloat(max(0, customs - 1)) * Self.rowSpacing + Self.dividerHeight
            }
            if timers == 0 && !stopwatch && customs == 0 && !metrics.hasNowPlaying { h += Self.emptyHeight }
            return h
        }

        var timers = 0, customs = 0
        var stopwatch = false
        var added = 0
        while added < Self.maxVisibleRows {
            let candidate: (Int, Bool, Int)
            if timers < metrics.timerCount {
                candidate = (timers + 1, stopwatch, customs)
            } else if !stopwatch && metrics.hasStopwatch {
                candidate = (timers, true, customs)
            } else if customs < metrics.customCount {
                candidate = (timers, stopwatch, customs + 1)
            } else {
                break
            }
            if height(candidate.0, candidate.1, candidate.2) > maxHeight { break }
            timers = candidate.0
            stopwatch = candidate.1
            customs = candidate.2
            added += 1
        }
        return ExpandedLayout(
            size: CGSize(width: min(settings.expandedWidth, maxWidth), height: height(timers, stopwatch, customs)),
            timerCount: timers, showStopwatch: stopwatch, customCount: customs
        )
    }

    /// Compact pill size. With `.activeOnly` the pill has no size when there is nothing to show.
    static func compactSize(count: Int, visibility: VisibilityMode) -> CGSize {
        switch count {
        case 0: return visibility == .activeOnly ? .zero : idle
        case 1: return single
        default: return double
        }
    }
}

/// How much content the expanded panel holds.
struct ExpandedMetrics: Equatable {
    let hasNowPlaying: Bool
    let timerCount: Int
    let hasStopwatch: Bool
    let customCount: Int

    static func current(media: MediaRemoteService, timers: TimerService, activities: ActivityStore,
                        audioActivity: AudioActivityService) -> ExpandedMetrics {
        // A player that the system knows about wins; otherwise an app that is only audible still
        // fills the row.
        ExpandedMetrics(hasNowPlaying: media.info != nil || audioActivity.activity != nil,
                        timerCount: timers.timers.count,
                        hasStopwatch: timers.stopwatch != nil,
                        customCount: activities.custom.count)
    }
}

/// Expanded size and visible row counts.
struct ExpandedLayout: Equatable {
    let size: CGSize
    let timerCount: Int
    let showStopwatch: Bool
    let customCount: Int
}

// MARK: - Compact content

struct CompactItem: Identifiable {
    enum Kind { case device, nowPlaying, timer(UUID), stopwatch, custom(String) }
    /// `.title`: big title with a small subtitle (songs). `.value`: small label with a big value (timers, battery).
    enum Style { case title, value }
    let id: String
    let kind: Kind
    let style: Style
    let title: String
    let subtitle: String
    var progress: Double? = nil
    var symbol: String = ""
    var tint: Color = .white
    var isActive = false
    var isAlert = false
    var artwork: NSImage? = nil
    /// Square icon of an app shown for players that report no artwork.
    var appIcon: NSImage? = nil
}

enum CompactItems {
    static func build(settings: AppSettings, media: MediaRemoteService, timers: TimerService,
                      activities: ActivityStore, bluetooth: BluetoothService,
                      audioActivity: AudioActivityService) -> [CompactItem] {
        var items: [CompactItem] = []

        if let c = bluetooth.lastConnected, let at = bluetooth.lastConnectedAt,
           Date().timeIntervalSince(at) < 8 {
            let live = bluetooth.devices.first { $0.id == c.id } ?? c
            items.append(CompactItem(
                id: "device", kind: .device, style: .value, title: live.name,
                subtitle: live.batteryText.isEmpty ? L10n.t("common.connected") : live.batteryText,
                symbol: live.symbol, tint: .green))
        }

        if let info = media.info {
            items.append(CompactItem(
                id: "nowplaying", kind: .nowPlaying, style: .title, title: info.title,
                subtitle: info.artist.isEmpty ? (media.appName ?? "") : info.artist,
                symbol: "music.note", tint: .pink, isActive: media.isPlaying, artwork: media.artwork))
        } else if let a = audioActivity.activity {
            // The player keeps its track to itself, so the app is all that can be shown.
            items.append(CompactItem(
                id: "external", kind: .nowPlaying, style: .title, title: a.appName,
                subtitle: L10n.t("media.external.compact"),
                symbol: "music.note", tint: .pink, isActive: true, appIcon: a.icon))
        }

        let now = timers.now
        for t in timers.timers {
            items.append(CompactItem(
                id: t.id.uuidString, kind: .timer(t.id), style: .value,
                title: t.label.isEmpty ? L10n.t("common.timer") : t.label,
                subtitle: TimeFormat.clock(t.timeLeft(at: now)),
                progress: t.progress(at: now), tint: t.isFinished ? .red : .orange, isAlert: t.isFinished))
        }
        if let sw = timers.stopwatch {
            items.append(CompactItem(
                id: "stopwatch", kind: .stopwatch, style: .value, title: L10n.t("common.stopwatch"),
                subtitle: TimeFormat.clock(sw.elapsed(at: now)),
                symbol: "stopwatch", tint: .yellow, isActive: sw.isRunning))
        }
        for a in activities.custom.reversed() {
            items.append(CompactItem(
                id: "custom-" + a.id, kind: .custom(a.id), style: .value, title: a.title, subtitle: a.message,
                progress: a.progress, symbol: a.symbol, tint: a.color))
        }
        return items
    }
}

// MARK: - Per-screen interaction state

final class IslandViewModel: ObservableObject {
    @Published private(set) var isExpanded = false
    @Published private(set) var isPinned = false
    private(set) var mouseInside = false
    private(set) var compactSize: CGSize = IslandGeometry.idle
    private(set) var metrics = ExpandedMetrics(hasNowPlaying: false, timerCount: 0, hasStopwatch: false, customCount: 0)
    var onStateChange: (() -> Void)?

    let geometry: IslandGeometry
    private let services: AppServices
    private let settings: AppSettings
    private var cancellables = Set<AnyCancellable>()
    private var collapseWork: DispatchWorkItem?
    private var peekWork: DispatchWorkItem?

    var acceptsMouse: Bool { isExpanded || mouseInside }

    init(services: AppServices, geometry: IslandGeometry) {
        self.services = services
        self.geometry = geometry
        settings = services.settings

        let publishers: [ObservableObjectPublisher] = [
            services.media.objectWillChange, services.timers.objectWillChange,
            services.activities.objectWillChange, services.bluetooth.objectWillChange,
            services.settings.objectWillChange, services.audioActivity.objectWillChange,
        ]
        for publisher in publishers {
            publisher.sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshCompact() }
            }.store(in: &cancellables)
        }
        refreshCompact()
    }

    private func refreshCompact() {
        let items = CompactItems.build(settings: settings, media: services.media, timers: services.timers,
                                       activities: services.activities, bluetooth: services.bluetooth,
                                       audioActivity: services.audioActivity)
        let size = IslandGeometry.compactSize(count: min(items.count, 2), visibility: settings.visibility)
        let newMetrics = ExpandedMetrics.current(media: services.media, timers: services.timers,
                                                activities: services.activities,
                                                audioActivity: services.audioActivity)
        let changed = size != compactSize || newMetrics != metrics
        compactSize = size
        metrics = newMetrics
        if changed {
            if size == .zero, !isExpanded { mouseInside = false }
            onStateChange?()
        }
    }

    // MARK: Geometry

    func compactRect(in frame: NSRect) -> NSRect {
        guard compactSize.width > 0 else { return .zero }
        return NSRect(x: frame.midX - compactSize.width / 2,
                      y: frame.maxY - geometry.topInset - compactSize.height,
                      width: compactSize.width, height: compactSize.height)
    }

    func expandedRect(in frame: NSRect) -> NSRect {
        let s = geometry.expandedLayout(settings: settings, metrics: metrics).size
        return NSRect(x: frame.midX - s.width / 2,
                      y: frame.maxY - geometry.topInset - s.height,
                      width: s.width, height: s.height)
    }

    // MARK: Mouse

    func setMouseInside(_ inside: Bool) {
        if inside == mouseInside { return }
        mouseInside = inside
        if isExpanded {
            if inside {
                cancelCollapse()
            } else {
                scheduleCollapse(after: 0.25)
            }
        } else if inside {
            expand()
            return
        }
        onStateChange?()
    }

    // MARK: Expand / collapse / pin

    func expand() {
        guard !isExpanded else { return }
        cancelPeek()
        cancelCollapse()
        isExpanded = true
        Log.island.info("expand (hover)")
        onStateChange?()
    }

    func collapse() {
        cancelPeek()
        cancelCollapse()
        isPinned = false
        mouseInside = false
        guard isExpanded else {
            onStateChange?()
            return
        }
        isExpanded = false
        Log.island.info("collapse")
        onStateChange?()
    }

    func togglePin() {
        isPinned.toggle()
        Log.island.info("pinned=\(self.isPinned)")
        if isPinned {
            cancelPeek()
            cancelCollapse()
            if !isExpanded {
                isExpanded = true
                onStateChange?()
            }
        } else if !mouseInside {
            scheduleCollapse(after: 0.3)
        }
    }

    func requestPeek(seconds: TimeInterval) {
        guard !isExpanded else { return }
        isExpanded = true
        Log.island.info("expand (peek \(seconds)s)")
        onStateChange?()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.mouseInside, !self.isPinned else { return }
            self.isExpanded = false
            self.onStateChange?()
        }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func scheduleCollapse(after delay: TimeInterval) {
        cancelCollapse()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.mouseInside, !self.isPinned else { return }
            self.isExpanded = false
            self.onStateChange?()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelCollapse() { collapseWork?.cancel(); collapseWork = nil }
    private func cancelPeek() { peekWork?.cancel(); peekWork = nil }
}

// MARK: - Window

final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for sender: NSEvent?) -> Bool { true }
}

/// A non-activating panel that stays above the menu bar at the top center of a screen.
/// It never takes keyboard focus.
final class IslandWindow: NSPanel {
    let ownerScreen: NSScreen
    let model: IslandViewModel
    private let services: AppServices
    private var pollTimer: Timer?

    init(screen: NSScreen, services: AppServices) {
        ownerScreen = screen
        self.services = services
        let geometry = IslandGeometry.make(screen: screen, settings: services.settings)
        model = IslandViewModel(services: services, geometry: geometry)
        let size = geometry.windowSize
        let rect = NSRect(x: screen.frame.midX - size.width / 2,
                          y: screen.frame.maxY - size.height,
                          width: size.width, height: size.height)
        super.init(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .transient]
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        ignoresMouseEvents = true
        // NOTE: the isFloatingPanel setter resets the level to 0, so the level must be set last.
        // Above the menu bar (24/25), below pop-up menus (101).
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        setFrame(rect, display: false)

        let root = IslandRootView(model: model, geometry: geometry).islandEnvironment(services)
        let host = IslandHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: rect.size)
        contentView = host

        model.onStateChange = { [weak self] in self?.updateMouseIgnoring() }
        Log.island.info("window on '\(screen.localizedName)' frame=\(NSStringFromRect(rect)) topInset=\(geometry.topInset)")

        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.pollMouse() }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// The pill must stay where it was placed, right below the top edge, and must not be pushed
    /// underneath the menu bar by the system.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show() {
        orderFrontRegardless()
        updateMouseIgnoring()
        Log.island.info("show: number=\(windowNumber) visible=\(isVisible) frame=\(NSStringFromRect(frame)) level=\(level.rawValue) ignoresMouse=\(ignoresMouseEvents) windows=\(NSApp.windows.count)")
    }

    func hide() { orderOut(nil) }

    /// Polls the mouse position: hovering expands, leaving collapses. While collapsed the window is
    /// completely transparent to the mouse.
    private func pollMouse() {
        let mouse = NSEvent.mouseLocation
        let f = frame
        var inside: Bool
        if model.isExpanded {
            let expanded = model.expandedRect(in: f)
            inside = expanded.contains(mouse) || model.compactRect(in: f).contains(mouse)
        } else {
            let r = model.compactRect(in: f)
            inside = !r.isEmpty && r.insetBy(dx: -4, dy: -6).contains(mouse)
        }
        model.setMouseInside(inside)
    }

    private func updateMouseIgnoring() {
        ignoresMouseEvents = !model.acceptsMouse
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = IslandMenu.build(services: services, model: model)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    deinit { pollTimer?.invalidate() }
}

// MARK: - Multiple displays / full-screen handling

final class IslandController {
    private let services: AppServices
    private var windows: [IslandWindow] = []
    private var observers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()
    private var lastScreensSignature = ""
    private var lastAllDisplays = true
    private var lastTopInset: Double = 0

    init(services: AppServices) {
        self.services = services
        services.peek.sink { [weak self] seconds in
            self?.windows.forEach { $0.model.requestPeek(seconds: seconds) }
        }.store(in: &cancellables)

        services.collapse.sink { [weak self] in
            self?.windows.forEach { $0.model.collapse() }
        }.store(in: &cancellables)

        services.settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.settingsChanged() }
        }.store(in: &cancellables)

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screensMayHaveChanged() })

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.updateFullScreenVisibility() })
    }

    func rebuild() {
        windows.forEach { $0.close() }
        windows.removeAll()
        let screens = services.settings.allDisplays ? NSScreen.screens : [NSScreen.main].compactMap { $0 }
        for s in screens {
            let w = IslandWindow(screen: s, services: services)
            windows.append(w)
            w.show()
        }
        lastScreensSignature = Self.signature(NSScreen.screens)
        lastAllDisplays = services.settings.allDisplays
        lastTopInset = services.settings.topInset
        Log.island.info("rebuilt \(self.windows.count) island window(s)")
        updateFullScreenVisibility()
    }

    private func settingsChanged() {
        // Changing the display set or the top gap changes the window frames, so rebuild them.
        if services.settings.allDisplays != lastAllDisplays || services.settings.topInset != lastTopInset {
            rebuild()
        } else {
            updateFullScreenVisibility()
        }
    }

    private func screensMayHaveChanged() {
        if Self.signature(NSScreen.screens) != lastScreensSignature {
            rebuild()
        } else {
            updateFullScreenVisibility()
        }
    }

    private static func signature(_ screens: [NSScreen]) -> String {
        screens.map {
            "\($0.frame.origin.x),\($0.frame.origin.y),\($0.frame.width),\($0.frame.height),\($0.backingScaleFactor)"
        }.joined(separator: "|")
    }

    /// Hides the island on any screen where the frontmost app has a full-screen window.
    func updateFullScreenVisibility() {
        guard !windows.isEmpty else { return }
        let show = services.settings.showInFullScreen
        guard !show,
              let front = NSWorkspace.shared.frontmostApplication,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            windows.forEach { $0.show() }
            return
        }
        let pid = Int(front.processIdentifier)
        var fullScreens: [NSScreen] = []
        for w in list where (w[kCGWindowOwnerPID as String] as? Int) == pid && (w[kCGWindowLayer as String] as? Int) == 0 {
            guard let b = w[kCGWindowBounds as String] as? [String: Double],
                  let x = b["X"], let width = b["Width"], let height = b["Height"] else { continue }
            for s in NSScreen.screens where abs(width - s.frame.width) < 2 && abs(height - s.frame.height) < 2 && abs(x - s.frame.minX) < 2 {
                fullScreens.append(s)
            }
        }
        for w in windows {
            if fullScreens.contains(where: { $0.frame == w.ownerScreen.frame }) { w.hide() } else { w.show() }
        }
    }
}

// MARK: - Context menu

final class MenuActionTarget: NSObject {
    private let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }
}

/// Keeps the action targets alive as long as the menu lives.
final class MenuBag {
    var targets: [MenuActionTarget] = []
}

private var menuBagKey: UInt8 = 0

enum IslandMenu {
    static func build(services: AppServices, model: IslandViewModel?) -> NSMenu {
        let menu = NSMenu()
        let bag = MenuBag()

        func add(_ title: String, state: NSControl.StateValue = .off, action: (() -> Void)? = nil,
                 key: String = "", submenu: NSMenu? = nil) {
            let item = NSMenuItem(title: title, action: #selector(MenuActionTarget.run), keyEquivalent: key)
            if let action {
                let target = MenuActionTarget(action)
                bag.targets.append(target)
                item.target = target
            }
            item.state = state
            item.submenu = submenu
            menu.addItem(item)
        }

        func line() { menu.addItem(.separator()) }

        /// A checkable item whose title is a localization key, for use in submenus.
        func checkable(_ key: String, state: NSControl.StateValue, action: @escaping () -> Void) -> NSMenuItem {
            let item = NSMenuItem(title: L10n.t(key), action: #selector(MenuActionTarget.run), keyEquivalent: "")
            let target = MenuActionTarget(action)
            bag.targets.append(target)
            item.target = target
            item.state = state
            return item
        }

        if let info = services.media.info {
            add("\(info.title) — \(info.artist.isEmpty ? services.media.appName ?? "" : info.artist)")
            add(services.media.isPlaying ? L10n.t("menu.pause") : L10n.t("menu.play")) { services.media.send(.togglePlayPause) }
            add(L10n.t("menu.next")) { services.media.send(.nextTrack) }
            add(L10n.t("menu.previous")) { services.media.send(.previousTrack) }
            line()
        } else if let external = services.audioActivity.activity {
            add("\(L10n.t("media.external.compact")) — \(external.appName)")
            add("\(L10n.t("media.external.open"))") { services.audioActivity.openApp() }
            line()
        }

        let timerMenu = NSMenu()
        for m in services.settings.quickTimerMinutes {
            let item = NSMenuItem(title: TimeFormat.short(m * 60), action: #selector(MenuActionTarget.run), keyEquivalent: "")
            let target = MenuActionTarget { services.timers.startTimer(seconds: m * 60, label: "") }
            bag.targets.append(target)
            item.target = target
            timerMenu.addItem(item)
        }
        add(L10n.t("menu.startTimer"), submenu: timerMenu)
        if !services.timers.timers.isEmpty {
            add(L10n.t("menu.cancelAllTimers")) { services.timers.cancelAllTimers() }
        }
        if let sw = services.timers.stopwatch {
            add(sw.isRunning ? L10n.t("menu.pauseStopwatch") : L10n.t("menu.resumeStopwatch")) {
                if sw.isRunning { services.timers.stopStopwatch() } else { services.timers.startStopwatch() }
            }
            add(L10n.t("menu.closeStopwatch")) { services.timers.dismissStopwatch() }
        } else {
            add(L10n.t("menu.startStopwatch")) { services.timers.startStopwatch() }
        }
        if !services.activities.custom.isEmpty {
            add(L10n.t("menu.clearActivities")) { services.activities.dismissAll() }
        }
        line()

        if let model {
            add(model.isPinned ? L10n.t("menu.unpin") : L10n.t("menu.pin")) { model.togglePin() }
        }

        // Visibility: always fixed at the top of the desktop, or only while something is happening.
        let visibilityMenu = NSMenu()
        for mode in VisibilityMode.allCases {
            visibilityMenu.addItem(checkable(mode.titleKey, state: services.settings.visibility == mode ? .on : .off,
                                             action: { services.settings.visibility = mode }))
        }
        add(L10n.t("menu.visibility"), submenu: visibilityMenu)

        let languageMenu = NSMenu()
        for language in AppLanguage.allCases {
            languageMenu.addItem(checkable(language.titleKey, state: services.settings.language == language ? .on : .off,
                                           action: { services.settings.language = language }))
        }
        add(L10n.t("menu.language"), submenu: languageMenu)

        add(L10n.t("menu.settings")) { services.openSettingsHandler?() }
        add(L10n.t("menu.launchAtLogin"), state: services.settings.launchAtLogin ? .on : .off) {
            services.settings.launchAtLogin.toggle()
        }
        line()
        add(L10n.t("menu.quit"), action: { NSApp.terminate(nil) }, key: "q")

        objc_setAssociatedObject(menu, &menuBagKey, bag, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return menu
    }
}
