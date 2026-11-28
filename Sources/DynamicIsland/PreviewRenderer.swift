#if DEBUG
import SwiftUI
import AppKit

/// Debug helper: `DynamicIsland --preview <output dir>` renders the UI in every state and in both
/// languages off-screen to PNG files, then exits.
@MainActor
enum PreviewRenderer {
    static func run(services: AppServices, outPath: String) {
        let dir = URL(fileURLWithPath: outPath)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for language in [AppLanguage.zh, .en] {
            L10n.language = language
            let prefix = language.rawValue + "-"
            reset(services: services)
            renderStates(services: services, dir: dir, prefix: prefix)
        }

        for language in [AppLanguage.zh, .en] {
            L10n.language = language
            renderSettings(services: services, dir: dir, name: language.rawValue + "-settings")
        }
        print("previews written to \(dir.path)")
    }

    private static func reset(services: AppServices) {
        services.timers.cancelAllTimers()
        services.timers.dismissStopwatch()
        services.activities.dismissAll()
        services.media.injectForPreview(info: nil, isPlaying: false, appName: nil)
        services.audioActivity.injectForPreview(nil)
    }

    private static func renderStates(services: AppServices, dir: URL, prefix: String) {
        let zh = prefix.hasPrefix("zh")
        let geometry = IslandGeometry.preview(width: 640)
        services.settings.expandedWidth = 640
        let model = IslandViewModel(services: services, geometry: geometry)

        func shot(_ name: String) {
            Self.render(name: prefix + name, dir: dir, size: CGSize(width: 760, height: 380), scale: 2) {
                IslandRootView(model: model, geometry: geometry)
                    .islandEnvironment(services)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        func zoom(_ name: String) {
            // A short max height keeps the root view inside the small zoomed canvas.
            let small = IslandGeometry(maxWidth: 420, maxHeight: 44, topInset: IslandGeometry.defaultTopInset)
            Self.render(name: prefix + name, dir: dir, size: CGSize(width: 440, height: 56), scale: 4) {
                IslandRootView(model: model, geometry: small)
                    .islandEnvironment(services)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }

        shot("01-idle")
        zoom("z0-idle")

        services.media.injectForPreview(
            info: NowPlayingInfo(title: "Blinding Lights", artist: "The Weeknd", album: "After Hours",
                                 duration: 202, elapsedTime: 83, playbackRate: 1, identifier: "p"),
            isPlaying: true, appName: zh ? "音乐" : "Music")
        shot("02-compact-nowplaying")
        zoom("z1-compact-nowplaying")

        // A player that hides its track from the system: only the app itself can be shown.
        services.media.injectForPreview(info: nil, isPlaying: false, appName: nil)
        services.audioActivity.injectForPreview(sampleExternal(zh: zh))
        settle()
        shot("02b-compact-external")
        zoom("z1b-compact-external")
        model.expand()
        settle()
        shot("02c-expanded-external")
        model.collapse()
        services.audioActivity.injectForPreview(nil)
        settle()

        let song = NowPlayingInfo(title: "Blinding Lights", artist: "The Weeknd", album: "After Hours",
                                  duration: 202, elapsedTime: 83, playbackRate: 1, identifier: "p")
        services.timers.startTimer(seconds: 300, label: zh ? "泡面" : "Noodles")
        services.media.injectForPreview(info: nil, isPlaying: false, appName: nil)
        shot("03-compact-timer")
        zoom("z3-compact-timer")
        services.media.injectForPreview(info: song, isPlaying: true, appName: zh ? "音乐" : "Music")
        shot("03-compact-two")
        zoom("z2-compact-two")

        model.expand()
        shot("04-expanded")
        model.collapse()

        services.activities.upsert(
            CustomActivity(id: "dl", title: zh ? "正在下载" : "Downloading", message: "45%", progress: 0.45,
                           symbol: "arrow.down.circle.fill", color: .blue),
            duration: nil)
        services.activities.upsert(
            CustomActivity(id: "taxi", title: zh ? "打车" : "Taxi", message: zh ? "司机 3 分钟后到达" : "Driver arrives in 3 min",
                           progress: nil, symbol: "car.fill", color: .green),
            duration: nil)
        model.expand()
        shot("05-expanded-activities")
        model.collapse()

        reset(services: services)
        services.media.injectForPreview(
            info: NowPlayingInfo(title: "Blinding Lights", artist: "The Weeknd", album: "After Hours",
                                 duration: 202, elapsedTime: 83, playbackRate: 1, identifier: "p"),
            isPlaying: true, appName: zh ? "音乐" : "Music")
        let finished = TimerItem(label: zh ? "咖啡" : "Coffee", duration: 10)
        finished.endAt = nil
        finished.remaining = 0
        finished.isFinished = true
        services.timers.insertForPreview(finished)
        services.timers.startStopwatch()
        shot("06-compact-timer-busy")
        model.expand()
        shot("07-expanded-full")
        model.collapse()

        services.settings.expandedWidth = 440
        model.expand()
        shot("08-expanded-narrow")
        services.settings.expandedWidth = 640
    }

    /// Lets the published changes reach the view model before the next snapshot is taken.
    private static func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }

    /// Sample for the "player that reports nothing" state, using the real app icon when installed.
    private static func sampleExternal(zh: Bool) -> AudioActivity {
        let bundleID = "com.soda.music"
        var icon: NSImage?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            icon = NSWorkspace.shared.icon(forFile: url.path)
        }
        return AudioActivity(pid: 0, bundleID: bundleID,
                             appName: zh ? "汽水音乐" : "Soda Music",
                             appPID: 0, icon: icon)
    }

    /// AppKit-backed controls (toggles, pop-ups) do not render through ImageRenderer, so the
    /// settings window is hosted in an off-screen NSWindow and drawn with cacheDisplay.
    private static func renderSettings(services: AppServices, dir: URL, name: String) {
        let size = CGSize(width: 600, height: 760)
        let host = NSHostingView(rootView: SettingsView()
            .environmentObject(services.settings)
            .environmentObject(services.media)
            .environmentObject(services.bluetooth)
            .environmentObject(services.audio)
            .frame(width: size.width, height: size.height)
            .background(Color(red: 0.93, green: 0.94, blue: 0.97)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            print("render failed: \(name)")
            return
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent(name + ".png"))
        }
    }

    private static func render<V: View>(name: String, dir: URL, size: CGSize, scale: CGFloat = 2,
                                        @ViewBuilder content: () -> V) {
        let view = content()
            .frame(width: size.width, height: size.height)
            .background(Color(red: 0.93, green: 0.94, blue: 0.97))
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let cg = renderer.cgImage else {
            print("render failed: \(name)")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent(name + ".png"))
        }
    }
}
#endif
