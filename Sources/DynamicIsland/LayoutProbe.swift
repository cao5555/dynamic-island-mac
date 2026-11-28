#if DEBUG
import SwiftUI

/// Logs the size a view was actually laid out with when the app is started with
/// `DI_LAYOUT_DEBUG=1`. Off-screen rendering does not reproduce every live layout problem, so this
/// hook reports sizes from the real panel instead.
struct LayoutSizeProbe: View {
    let tag: String

    private static let enabled = ProcessInfo.processInfo.environment["DI_LAYOUT_DEBUG"] == "1"
    private static var last: [String: CGSize] = [:]

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { report(geo.size) }
                .onChange(of: geo.size) { report($0) }
        }
    }

    private func report(_ size: CGSize) {
        guard Self.enabled else { return }
        if Self.last[tag] == size { return }
        Self.last[tag] = size
        Log.island.info("layout \(tag) = \(Int(size.width))x\(Int(size.height))")
    }
}
#endif
