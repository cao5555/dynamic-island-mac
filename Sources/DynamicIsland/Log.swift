import Foundation
import os

/// Unified logging: writes to the system log and to ~/Library/Logs/DynamicIsland.log.
struct CategoryLog {
    private let logger: Logger
    private let name: String

    init(category: String) {
        logger = Logger(subsystem: "com.cao5555.dynamicisland", category: category)
        name = category
    }

    func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        FileLog.append("[\(name)] \(message)")
    }
}

enum Log {
    static let app = CategoryLog(category: "app")
    static let island = CategoryLog(category: "island")
    static let media = CategoryLog(category: "media")
    static let bluetooth = CategoryLog(category: "bluetooth")
    static let audio = CategoryLog(category: "audio")
    static let timers = CategoryLog(category: "timers")
    static let url = CategoryLog(category: "url")
}

private enum FileLog {
    static let maxBytes = 512 * 1024
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DynamicIsland.log")
    }

    static func append(_ message: String) {
        let line = "\(formatter.string(from: Date())) \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        let fm = FileManager.default
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxBytes {
            try? fm.removeItem(at: url)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { handle.closeFile() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
