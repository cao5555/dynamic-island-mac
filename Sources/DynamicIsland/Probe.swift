#if DEBUG
import SwiftUI
import AppKit

/// Debug helper: `DynamicIsland --probe <prefix>` renders the island inside a real NSHostingView
/// hosted by an off-screen window (the same hosting path the live panel uses) and writes the pixels
/// to PNG files. ImageRenderer previews and the live window can lay out differently, so this mode
/// exists to reproduce live-only layout problems without taking a screenshot of the screen.
/// `DI_LAYOUT_DEBUG=1` additionally logs the size each view was laid out with.
@MainActor
enum ProbeRenderer {
    static func run(services: AppServices, outPath: String) {
        guard let screen = NSScreen.main else { return }
        let geometry = IslandGeometry.make(screen: screen, settings: services.settings)
        services.settings.expandedWidth = 640

        services.timers.cancelAllTimers()
        services.timers.dismissStopwatch()
        services.activities.dismissAll()
        services.media.injectForPreview(info: nil, isPlaying: false, appName: nil)
        services.timers.startTimer(seconds: 815, label: "Tea")

        let base = outPath.hasSuffix(".png") ? String(outPath.dropLast(4)) : outPath
        let model = IslandViewModel(services: services, geometry: geometry)

        capture(services: services, geometry: geometry, model: model, path: base + "-compact.png")
        model.expand()
        capture(services: services, geometry: geometry, model: model, path: base + "-expanded.png")
        model.collapse()
        capture(services: services, geometry: geometry, model: model, path: base + "-collapsed.png")

        print("probes written to \(base)-*.png")
    }

    private static func capture(services: AppServices, geometry: IslandGeometry,
                                model: IslandViewModel, path: String) {
        let size = geometry.windowSize
        let host = NSHostingView(rootView: IslandRootView(model: model, geometry: geometry)
            .islandEnvironment(services)
            .frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        window.ignoresMouseEvents = true
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        host.layoutSubtreeIfNeeded()

        // A bitmap of the top strip (where the island lives) keeps the PNG small.
        let strip = NSRect(x: 0, y: size.height - 60, width: size.width, height: 60)
        guard let rep = host.bitmapImageRepForCachingDisplay(in: strip) else { return }
        host.cacheDisplay(in: strip, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("wrote \(path) \(rep.pixelsWide)x\(rep.pixelsHigh)")
        }
        window.close()
    }
}
#endif
