import SwiftUI
import AppKit

@main
struct DynamicIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(AppServices.shared.settings)
                .environmentObject(AppServices.shared.media)
                .environmentObject(AppServices.shared.bluetooth)
                .environmentObject(AppServices.shared.audio)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let services = AppServices.shared
    private var controller: IslandController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "--media-dump") {
            NSApp.setActivationPolicy(.accessory)
            let seconds = (i + 1 < CommandLine.arguments.count ? Double(CommandLine.arguments[i + 1]) : nil) ?? 30
            let out = (i + 2 < CommandLine.arguments.count) ? CommandLine.arguments[i + 2] : "/tmp/media-dump.log"
            MediaDump.run(seconds: seconds, outPath: out)
            exit(0)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--preview"), i + 1 < CommandLine.arguments.count {
            NSApp.setActivationPolicy(.accessory)
            PreviewRenderer.run(services: services, outPath: CommandLine.arguments[i + 1])
            exit(0)
        }
        #endif

        NSApp.setActivationPolicy(.accessory)
        launchTime = Date()
        Log.app.info("launched on \(ProcessInfo.processInfo.operatingSystemVersionString)")
        services.start()

        controller = IslandController(services: services)
        controller?.rebuild()

        services.openSettingsHandler = { [weak self] in self?.openSettings() }

        #if DEBUG
        // Expands the island shortly after launch so the panel layout can be measured live.
        if CommandLine.arguments.contains("--expand") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.services.peek.send(8) }
        }
        #endif

        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURL(event:replyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    private var lastURLArrival = Date.distantPast
    private var launchTime = Date()

    /// Reopening the app (for example by double-clicking it in Finder) shows the settings window,
    /// so there is always a way in even though the app has no Dock icon.
    /// `open` with a URL also triggers a reopen, so wait a moment and make sure it was not a URL event.
    /// Launching the app sends one catch-up reopen as well (observed about 3 s after launch), so
    /// reopens during the first seconds of the process are ignored.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let since = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.lastURLArrival < since else { return }
            guard Date().timeIntervalSince(self.launchTime) > Self.launchGracePeriod else { return }
            self.openSettings()
        }
        return false
    }

    private static let launchGracePeriod: TimeInterval = 6

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 14, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }

    @objc private func handleGetURL(event: NSAppleEventDescriptor, replyEvent: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: string) else { return }
        lastURLArrival = Date()
        Log.url.info("url \(url.absoluteString)")
        DispatchQueue.main.async { self.services.handle(url: url) }
    }
}
