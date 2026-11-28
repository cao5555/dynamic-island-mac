import Foundation
import IOBluetooth
import ObjectiveC
import Combine

struct BTDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let battery: Int?
    let left: Int?
    let right: Int?
    let caseBattery: Int?

    var symbol: String {
        (left != nil && right != nil) ? "airpodspro" : "headphones"
    }

    var batteryText: String {
        if let l = left, let r = right {
            var s = "L \(l)  R \(r)"
            if let c = caseBattery { s += "  ·  \(c)" }
            return s
        }
        return battery.map { "\($0)%" } ?? ""
    }
}

/// Reads the battery level of connected Bluetooth devices (AirPods, Magic Mouse / Keyboard, ...).
/// The first IOBluetooth access shows the system Bluetooth permission prompt and blocks the calling
/// thread until it is answered, so every IOBluetooth call runs on a background queue, never on main.
final class BluetoothService: ObservableObject {
    @Published private(set) var devices: [BTDevice] = []
    @Published private(set) var lastConnected: BTDevice?
    @Published private(set) var lastConnectedAt: Date?

    private let queue = DispatchQueue(label: "dynamicisland.bluetooth", qos: .utility)
    private var pollTimer: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []
    private var didInitialPoll = false
    private var knownConnected: Set<String> = []

    func start() {
        guard observers.isEmpty else { return }
        for name in [Notification.Name("IOBluetoothDeviceConnected"), Notification.Name("IOBluetoothDeviceDisconnected")] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                // Battery levels only become readable a few seconds after connecting; refresh a few times.
                for delay in [0.5, 2.0, 5.0, 10.0] {
                    self?.queue.asyncAfter(deadline: .now() + delay) { self?.poll() }
                }
            })
        }
        // Delay the first access by a few seconds so the permission prompt does not block launch.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 10.0)
        timer.setEventHandler { [weak self] in self?.poll() }
        timer.resume()
        pollTimer = timer
    }

    /// Runs on the background queue.
    private func poll() {
        var result: [BTDevice] = []
        if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
            for d in paired {
                guard let name = d.name, d.isConnected(), let dev = Self.read(d, name: name) else { continue }
                result.append(dev)
            }
        }
        DispatchQueue.main.async { [weak self] in self?.apply(result) }
    }

    @MainActor
    private func apply(_ result: [BTDevice]) {
        if devices != result {
            Log.bluetooth.info("devices: \(result.map { "\($0.name) \($0.batteryText)" }.joined(separator: " | "))")
        }
        devices = result

        let connected = Set(result.map { $0.id })
        if didInitialPoll, let id = connected.subtracting(knownConnected).first,
           let dev = result.first(where: { $0.id == id }) {
            lastConnected = dev
            lastConnectedAt = Date()
        }
        didInitialPoll = true
        knownConnected = connected
    }

    private static func read(_ d: IOBluetoothDevice, name: String) -> BTDevice? {
        let single = percent(d, "batteryPercentSingle")
        let combined = percent(d, "batteryPercentCombined")
        let left = percent(d, "batteryPercentLeft")
        let right = percent(d, "batteryPercentRight")
        let c = percent(d, "batteryPercentCase")
        guard single != nil || combined != nil || left != nil || right != nil else { return nil }
        return BTDevice(id: d.addressString ?? name, name: name, battery: single ?? combined,
                        left: left, right: right, caseBattery: c)
    }

    /// The private methods return unsigned char (battery percentage 0-100). The type encoding is
    /// checked before the call so a signature change cannot crash the app.
    private static func percent(_ d: IOBluetoothDevice, _ selector: String) -> Int? {
        let sel = NSSelectorFromString(selector)
        guard d.responds(to: sel),
              let method = class_getInstanceMethod(type(of: d), sel),
              let enc = method_getTypeEncoding(method),
              String(cString: enc).hasPrefix("C"),
              let imp = d.method(for: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector) -> UInt8
        let fn = unsafeBitCast(imp, to: Fn.self)
        let v = Int(fn(d, sel))
        return (1...100).contains(v) ? v : nil
    }
}
